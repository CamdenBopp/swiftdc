import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test func preindexedBlockHeaderKeepsExactAsyncContextOffset() throws {
    // The block header store itself advances x3 from x22 to x22+0x50.
    // A subsequent x0=x3 is the exact block address handed to a send.
    let words: [UInt32] = [0xaa1603e3, 0xf8050c68, 0xaa0303e0, 0xd65f03c0]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let function = DisassembledFunction(symbol: "blockHeader", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .address)
    let analysis = ValueTracer().analyze(function, entry: .asyncFunclet(base: nil,
        seededRegisters: ["x22": .asyncContext]))
    #expect(analysis.exitValues[0x100c] == .binary(.add, .asyncContext, .immediate(0x50)))
}

@Test func preindexedResultBufferKeepsAsyncReturnIfPresent() async throws {
    // AwaitResults.stringResult stores into x20=[x22+0x10]!, then calls a
    // dynamic getter before returning through the context's ResumeParent.
    // Treating x20 as an outgoing block argument made that return disappear.
    let path = "Fixtures/Sample/libAwaitResults.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "stringResult")
    }
    let view = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(view.contains("return ?"), "\(view)")
    #expect(!view.contains("indirect_jump(?)"), "\(view)")
}

/// `str x8, [x3, #-0x10]!` moves the copy below the context: no block
/// header is there, and the register is left unknown.
@Test func aPreindexedStoreBelowTheContextNamesNoAddress() throws {
    let words: [UInt32] = [0xaa1603e3, 0xf81f0c68, 0xaa0303e0, 0xd65f03c0]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    try #require(decoded[1].text.contains("#-0x10]!"), "\(decoded[1].text)")
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let function = DisassembledFunction(symbol: "below", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .address)
    let analysis = ValueTracer().analyze(function, entry: .asyncFunclet(base: nil,
        seededRegisters: ["x22": .asyncContext]))
    let exit = analysis.exitValues[0x100c]
    #expect(exit == nil || exit == .unknown, "\(String(describing: exit))")
}

private func completionFixture(_ level: String, filter: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libObjCAsyncCompletion.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: filter)
    }
    return [functions.map { $0.renderStructured() }.joined(separator: "\n"),
            functions.map { $0.renderPseudo() }.joined(separator: "\n")]
}

@Test(arguments: ["Onone", "O", "Osize"])
func importedCompletionBlockRoleIfPresent(level: String) async throws {
    guard let views = try await completionFixture(level, filter: "await") else { return }
    for view in views {
        if level == "O" {
            for selector in ["nameWithCompletionHandler:", "loadWithCompletionHandler:",
                             "fetch:5 completion:", "earlyWithCompletionHandler:"] {
                #expect(view.contains("\(selector)block(invoke: @objc completion handler block implementation"),
                        "\(level) \(selector):\n\(view)")
            }
        } else if level == "Onone" {
            for selector in ["nameWithCompletionHandler:", "loadWithCompletionHandler:"] {
                #expect(view.contains("\(selector)block(invoke: @objc completion handler block implementation"),
                        "\(level) \(selector):\n\(view)")
            }
        }
    }
}

@Test func aProvenCompletionSendIsAnAwaitIfPresent() async throws {
    guard let views = try await completionFixture("O", filter: "await") else { return }
    for view in views {
        for selector in ["nameWithCompletionHandler:", "loadWithCompletionHandler:",
                         "fetch:5 completion:", "earlyWithCompletionHandler:"] {
            #expect(view.contains("await [? \(selector)"), "\(selector):\n\(view)")
        }
    }
    for level in ["Onone", "Osize"] {
        guard let declined = try await completionFixture(level, filter: "await") else { continue }
        for view in declined {
            #expect(!view.contains("await [? "), "unproven \(level) send:\n\(view)")
        }
    }
    for function in ["ordinaryCallback", "storedHandler", "handBridge", "notABlock", "notABlockScalar"] {
        guard let controls = try await completionFixture("O", filter: function) else { continue }
        for view in controls {
            #expect(!view.contains("await ["), "false await in \(function):\n\(view)")
            #expect(!view.contains("block(invoke: @objc completion handler"),
                    "false completion role in \(function):\n\(view)")
        }
    }
}

@Test func completionAwaitNeedsOneMatchingInitAndSend() {
    let own = AsyncFuncletIndex.ContextAddress(identity: 0x1000, offset: 0)
    let other = AsyncFuncletIndex.ContextAddress(identity: 0x2000, offset: 0)
    let one: [UInt64: (context: AsyncFuncletIndex.ContextAddress, resume: UInt64)] =
        [0x3000: (own, 0x4000)]
    let two: [UInt64: (context: AsyncFuncletIndex.ContextAddress, resume: UInt64)] =
        [0x3000: (own, 0x4000), 0x3004: (own, 0x4004)]
    let site = AsyncFuncletIndex.awaitedCompletionSite
    #expect(site("swift_continuation_await", one, own, 1) == 0x3000)
    #expect(site("_swift_continuation_await", one, own, 1) == 0x3000)
    #expect(site("objc_msgSend", one, own, 1) == nil)
    #expect(site("swift_continuation_await", [:], own, 1) == nil)
    #expect(site("swift_continuation_await", two, own, 1) == nil)
    #expect(site("swift_continuation_await", one, other, 1) == nil)
    #expect(site("swift_continuation_await", one, nil, 1) == nil)
    #expect(site("swift_continuation_await", one, own, 0) == nil)
    #expect(site("swift_continuation_await", one, own, 2) == nil)
    #expect(AsyncFuncletIndex.completionResume(
        capturedInit: 0x3000, awaitedSite: 0x3000, continuationInits: one) == 0x4000)
    #expect(AsyncFuncletIndex.completionResume(
        capturedInit: 0x3004, awaitedSite: 0x3000, continuationInits: one) == nil)
    #expect(AsyncFuncletIndex.completionResume(
        capturedInit: nil, awaitedSite: 0x3000, continuationInits: one) == nil)
    #expect(AsyncFuncletIndex.completionResume(
        capturedInit: 0x3000, awaitedSite: nil, continuationInits: one) == nil)
}

@Test func completionRoleRequiresABoundMessageSendIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCAsyncCompletion.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path)
    }
    let resume = try #require(functions.first { function in
        function.instructions.contains {
            DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$fetch:completion:") == true
        }
    })
    let bodies = Dictionary(functions.map { ($0.startAddress, $0.instructions) },
                            uniquingKeysWith: { first, _ in first })
    var names = Dictionary(functions.map { ($0.startAddress, $0.displayName) },
                           uniquingKeysWith: { first, _ in first })
    for function in functions {
        for instruction in function.instructions {
            if let target = instruction.branchTarget,
               let name = DisassembledFunction.calleeName(of: instruction) {
                names[target] = name
            }
        }
    }
    let sends = resume.instructions.filter {
        DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$fetch:completion:") == true
    }
    let send = try #require(sends.first)
    let target = try #require(send.branchTarget)
    for bound in [false, true] {
        let index = AsyncFuncletIndex.build(
            hints: .init(entries: [resume.startAddress], awaitReturns: [], continuations: []),
            functionStarts: Set(bodies.keys), instructions: { bodies[$0] ?? [] },
            nameOf: { names[$0] },
            isBoundObjCMessageSend: { address, name in bound && address == target && name == "objc_msgSend$fetch:completion:" })
        #expect((index.completionSends[send.address] != nil) == bound, "bound=\(bound)")
    }
}

/// Every fixture send is pinned by level so a placement guard cannot pass
/// merely because a different send in the same function still looks right.
@Test(arguments: ["Onone", "O", "Osize"])
func aCompletionBlockIsNamedOnlyInItsProvenSlotIfPresent(level: String) async throws {
    guard let views = try await completionFixture(level, filter: "") else { return }
    let block = "block(invoke: @objc completion handler block implementation"
    let named: [String: [String]] = [
        "Onone": ["nameWithCompletionHandler:\(block)", "loadWithCompletionHandler:\(block)"],
        "O": ["nameWithCompletionHandler:\(block)", "loadWithCompletionHandler:\(block)",
              "fetch:5 completion:\(block)", "earlyWithCompletionHandler:\(block)"],
        "Osize": [],
    ]
    let declined: [String: [String]] = [
        "Onone": ["fetch:? completion:?]", "earlyWithCompletionHandler:? timeout:?]",
                  "run:? completionHandler:?]", "scale:? completion:?]"],
        "O": ["run:? completionHandler:?]", "scale:? completion:?]"],
        "Osize": ["nameWithCompletionHandler:?]", "loadWithCompletionHandler:?]", "fetch:5 completion:?]",
                  "earlyWithCompletionHandler:? timeout:3]", "run:? completionHandler:?]", "scale:? completion:?]"],
    ]
    for view in views {
        for line in try #require(named[level]) + (try #require(declined[level])) {
            #expect(view.components(separatedBy: line).count == 2, "\(level) \(line):\n\(view)")
        }
        #expect(view.components(separatedBy: block).count - 1 == named[level]?.count, "\(level):\n\(view)")
        if level == "O" { #expect(view.contains(" with result type Swift.Int) timeout:3]"), "\(view)") }
        for control in ["each:4 callback:", "keepWithCompletionHandler:", "each:1 callback:",
                        "registerCompletionHandler:arg1]", "noteWithCompletionHandler:7]"] {
            let lines = view.split(separator: "\n").filter { $0.contains("[") && $0.contains(control) }
            #expect(!lines.isEmpty && lines.allSatisfy { !$0.contains("block(invoke:") }, "\(level) \(control):\n\(view)")
        }
    }
}

@Test func twoBlockRegistersAtOneSendHaveNoUniqueCompletionRoleIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCAsyncCompletion.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path)
    }
    let resume = try #require(functions.first { function in
        function.instructions.contains {
            DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
        }
    })
    let send = try #require(resume.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
    })
    let target = try #require(send.branchTarget)
    let copyAddress = send.address - 4
    // One send receives the same block in two GP argument registers.
    // Neither register alone proves the block's source slot.
    let word: UInt32 = 0xaa0203e3 // mov x3, x2
    let bytes = Data((0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) })
    let engine = try #require(CapstoneEngine())
    let copy = try #require(engine.disassemble(bytes, address: copyAddress).first)
    let replacement = Instruction(address: copy.address, text: copy.text,
        controlFlow: copy.controlFlow, branchTarget: copy.branchTarget, detail: copy.detail)
    let changed = resume.instructions.map { $0.address == copyAddress ? replacement : $0 }
    try #require(changed.contains { $0.address == copyAddress && $0.text.contains("x3, x2") })
    var bodies = Dictionary(functions.map { ($0.startAddress, $0.instructions) },
                            uniquingKeysWith: { first, _ in first })
    bodies[resume.startAddress] = changed
    var names = Dictionary(functions.map { ($0.startAddress, $0.displayName) },
                           uniquingKeysWith: { first, _ in first })
    for function in functions {
        for instruction in function.instructions {
            if let address = instruction.branchTarget,
               let name = DisassembledFunction.calleeName(of: instruction) { names[address] = name }
        }
    }
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [resume.startAddress], awaitReturns: [], continuations: []),
        functionStarts: Set(bodies.keys), instructions: { bodies[$0] ?? [] },
        nameOf: { names[$0] },
        isBoundObjCMessageSend: { address, name in
            address == target && name == "objc_msgSend$nameWithCompletionHandler:"
        })
    #expect(index.completionSends[send.address] == nil,
            "Two block-bearing registers at one send must not select a completion slot")
}

@Test func joinedCompletionSendHasNoUniquePathRoleIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCAsyncCompletion.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path)
    }
    let resume = try #require(functions.first { function in
        function.instructions.contains {
            DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
        }
    })
    let send = try #require(resume.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
    })
    let target = try #require(send.branchTarget)
    let deadAddress = try #require(resume.instructions.last?.address).advanced(by: 4)
    let displacement = Int64(send.address) - Int64(deadAddress)
    try #require(displacement % 4 == 0)
    let word = UInt32(0x14000000) | (UInt32(truncatingIfNeeded: displacement / 4) & 0x03ffffff)
    let bytes = Data((0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) })
    let engine = try #require(CapstoneEngine())
    let decoded = try #require(engine.disassemble(bytes, address: deadAddress).first)
    try #require(decoded.branchTarget == send.address)
    let extra = Instruction(address: decoded.address, text: decoded.text,
        controlFlow: decoded.controlFlow, branchTarget: decoded.branchTarget, detail: decoded.detail)
    var bodies = Dictionary(functions.map { ($0.startAddress, $0.instructions) },
                            uniquingKeysWith: { first, _ in first })
    bodies[resume.startAddress] = resume.instructions + [extra]
    var names = Dictionary(functions.map { ($0.startAddress, $0.displayName) },
                           uniquingKeysWith: { first, _ in first })
    for function in functions {
        for instruction in function.instructions {
            if let address = instruction.branchTarget,
               let name = DisassembledFunction.calleeName(of: instruction) { names[address] = name }
        }
    }
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [resume.startAddress], awaitReturns: [], continuations: []),
        functionStarts: Set(bodies.keys), instructions: { bodies[$0] ?? [] },
        nameOf: { names[$0] },
        isBoundObjCMessageSend: { address, name in
            address == target && name == "objc_msgSend$nameWithCompletionHandler:"
        })
    #expect(index.completionSends[send.address] == nil,
            "A join with another incoming path does not prove one block at the send")
}

@Test func completionBlockInAllocatedContextIsNotTheFuncletsOwnIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCAsyncCompletion.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path)
    }
    let resume = try #require(functions.first { function in
        function.instructions.contains {
            DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
        }
    })
    let send = try #require(resume.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.hasPrefix("objc_msgSend$nameWithCompletionHandler:") == true
    })
    let target = try #require(send.branchTarget)
    let start = resume.startAddress - 8
    let allocator: UInt64 = 0x3000
    let branch = UInt32(0x94000000) | (UInt32(truncatingIfNeeded: (Int64(allocator) - Int64(start)) / 4) & 0x03ffffff)
    let words: [UInt32] = [branch, 0xaa0003f6] // bl swift_task_alloc; mov x22, x0
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(bytes, address: start)
    try #require(decoded.count == 2 && decoded[0].branchTarget == allocator)
    let prefix = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    var bodies = Dictionary(functions.map { ($0.startAddress, $0.instructions) },
                            uniquingKeysWith: { first, _ in first })
    bodies[start] = prefix + resume.instructions
    var names = Dictionary(functions.map { ($0.startAddress, $0.displayName) },
                           uniquingKeysWith: { first, _ in first })
    for function in functions {
        for instruction in function.instructions {
            if let address = instruction.branchTarget,
               let name = DisassembledFunction.calleeName(of: instruction) { names[address] = name }
        }
    }
    names[allocator] = "swift_task_alloc"
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [start], awaitReturns: [], continuations: []),
        functionStarts: Set(bodies.keys), instructions: { bodies[$0] ?? [] },
        nameOf: { names[$0] },
        isBoundObjCMessageSend: { address, name in
            address == target && name == "objc_msgSend$nameWithCompletionHandler:"
        })
    #expect(index.completionSends[send.address] == nil,
            "A block in a separately allocated async context is not this funclet's block")
}

@Test func completionBlockSourceSlotsRequireOneABIPlacement() {
    let block = AbstractValue.binary(.add, .asyncContext, .immediate(0x50))
    let two = AsyncFuncletIndex.CompletionSend(site: 0x1000, register: 2,
        blockOffset: 0x50, thunk: 0x2000, resume: nil)
    let three = AsyncFuncletIndex.CompletionSend(site: 0x1000, register: 3,
        blockOffset: 0x50, thunk: 0x2000, resume: nil)
    let raw: [AbstractValue] = [.unknown, .unknown, block, block]
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: two,
        raw: raw, selector: "take:") == [.unknown, .unknown, .unknown])
    // With the same block in two registers, the one-argument fallback may
    // only name x2 if the index itself selected x2.
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: three,
        raw: raw, selector: "take:") == nil)
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: two,
        raw: raw, selector: "take:other:") == nil)
    #expect(Disassembler.completionBlockFallbackArguments(existing: [.unknown], completion: two,
        raw: raw, selector: "take:") == nil)
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: two,
        raw: [.unknown, .unknown], selector: "take:") == nil)
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: two,
        raw: [.unknown, .unknown, .unknown], selector: "take:") == nil)
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: two,
        raw: raw, selector: nil) == nil)
    let negative = AsyncFuncletIndex.CompletionSend(site: 0x1000, register: 2,
        blockOffset: -1, thunk: 0x2000, resume: nil)
    let wrapped = AbstractValue.binary(.add, .asyncContext, .immediate(UInt64.max))
    #expect(Disassembler.completionBlockFallbackArguments(existing: nil, completion: negative,
        raw: [.unknown, .unknown, wrapped], selector: "take:") == nil)

    let known: [AbstractValue] = [.unknown, .unknown, .immediate(5)]
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: raw,
        clamped: known, renderedCount: 3, selector: "fetch:completion:") == .append)
    // The index's x3 and the tracer's x3 must name the same block. A stale
    // index record cannot assign a block to the selector's final formal.
    let changed: [AbstractValue] = [.unknown, .unknown, .immediate(5), .unknown]
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: changed,
        clamped: known, renderedCount: 3, selector: "fetch:completion:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: raw,
        clamped: known, renderedCount: 3, selector: "fetch:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: known, renderedCount: 3, selector: "fetch:completion:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: raw,
        clamped: known, renderedCount: 2, selector: "fetch:completion:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: [.unknown, .unknown],
        clamped: known, renderedCount: 3, selector: "fetch:completion:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: three, raw: raw,
        clamped: known, renderedCount: 3, selector: nil) == nil)
    #expect(Disassembler.completionBlockPlacement(completion: negative,
        raw: [.unknown, .unknown, wrapped], clamped: [.unknown, .unknown, .unknown],
        renderedCount: 3, selector: "take:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: [.unknown, .unknown, block], renderedCount: 3, selector: "take:") == .replace(2))
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: [.unknown, .unknown, .unknown], renderedCount: 3, selector: "take:") == .replace(2))
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: [.unknown, .unknown, .unknown, .unknown], renderedCount: 4,
        selector: "take:other:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: [.unknown, .unknown, .unknown], renderedCount: 3,
        selector: "take:other:") == nil)
    #expect(Disassembler.completionBlockPlacement(completion: two, raw: raw,
        clamped: [.unknown, .unknown, block, block], renderedCount: 4,
        selector: "take:other:") == nil)
    let command = AsyncFuncletIndex.CompletionSend(site: 0x1000, register: 1,
        blockOffset: 0x50, thunk: 0x2000, resume: nil)
    #expect(Disassembler.completionBlockPlacement(completion: command,
        raw: [.unknown, block], clamped: [.unknown], renderedCount: 1,
        selector: "plain") == nil)
    let fifth = AsyncFuncletIndex.CompletionSend(site: 0x1000, register: 4,
        blockOffset: 0x50, thunk: 0x2000, resume: nil)
    #expect(Disassembler.completionBlockPlacement(completion: fifth,
        raw: [.unknown, .unknown, block, block, block],
        clamped: [.unknown, .unknown, block, block], renderedCount: 4,
        selector: "take:other:third:") == nil)
}
