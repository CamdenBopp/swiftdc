import Foundation
import Testing
import Ccapstone
@testable import SwiftDecompilerCore

private let superLocalImages = [
    "libObjCSuperLocal.ARC.O0.dylib", "libObjCSuperLocal.ARC.O1.dylib", "libObjCSuperLocal.ARC.Os.dylib",
    "libObjCSuperLocal.MRC.O0.dylib", "libObjCSuperLocal.MRC.O1.dylib", "libObjCSuperLocal.MRC.Os.dylib",
]

private func superLocalBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "SISub")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

@Test(arguments: superLocalImages)
func aFoundationNSLogCallDoesNotBorrowTheHelpersUnusedRegistersIfPresent(image: String) async throws {
    guard let bodies = try await superLocalBodies(image) else { return }
    for body in try #require(bodies["-[SISub initKeeping:]"]) {
        #expect(body.contains("consume(self)"), "\(image):\n\(body)")
        #expect(!body.contains("consume(self, …)"), "\(image):\n\(body)")
    }
}

@Test func onlyTheFoundationNSLogImportHasOneSummaryRegisterInput() {
    let target: UInt64 = 0x2000
    let disassembler = Disassembler()
    let foundation = "/System/Library/Frameworks/Foundation.framework/Versions/C/Foundation"
    for (symbol, library, expected) in [
        ("_NSLog", foundation, Optional(1)),
        ("_NSLog", "@rpath/libOther.dylib", nil),
        ("_NotNSLog", foundation, nil),
    ] {
        let imported = Disassembler.ImportedFunctionReference(rawSymbol: symbol, libraryName: library)
        #expect(disassembler.summaryRegisterArity(ofCallTarget: target, names: [target: "NSLog"],
            cacheSymbols: nil, arcFunctions: [:], abiFunctions: [:], importedFunctions: [target: imported],
            isFunction: { _ in false }) == expected)
    }
    #expect(disassembler.summaryRegisterArity(ofCallTarget: target, names: [target: "NSLog"],
        cacheSymbols: nil, arcFunctions: [:], abiFunctions: [:], importedFunctions: [:],
        isFunction: { _ in true }) == nil)
    let anotherAddress = Disassembler.ImportedFunctionReference(rawSymbol: "_NSLog", libraryName: foundation)
    #expect(disassembler.summaryRegisterArity(ofCallTarget: target, names: [target: "NSLog"],
        cacheSymbols: nil, arcFunctions: [:], abiFunctions: [:], importedFunctions: [target + 4: anotherAddress],
        isFunction: { _ in false }) == nil)
}

@Test func foundationNSLogSummaryAgreesAcrossWholeImageAndSelectedStreaming() async throws {
    let path = "Fixtures/Sample/libObjCSuperLocal.MRC.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler(preset: .simplified)
    let method = try #require(await disassembler.disassemble(path: path, functionFilter: "initKeeping:")
        .first { $0.displayName == "-[SISub initKeeping:]" })
    let streaming = await disassembler.disassembleStreamingRender(machO: machO, render: { $0.renderStructured() })
    #expect(streaming.contains { $0.contains("-[SISub initKeeping:]") && $0.contains("consume(self)") })
    let selected = await disassembler.analyzeEachFunction(at: [method.startAddress], in: machO) {
        $0.renderStructured()
    }
    #expect(selected[method.startAddress]?.contains("consume(self)") == true)
}

@Test(arguments: superLocalImages)
func aBoundSuperHeaderKeepsUnaliasedFrameFactsIfPresent(image: String) async throws {
    guard let bodies = try await superLocalBodies(image) else { return }
    let controls = ["initDescribing", "initReturningOther:", "initDelegating", "initOverwritten:", "initReplacedByCall",
                    "initEscaping:", "initKeeping:", "initAliased", "initMaybe:"]
    for selector in controls {
        for body in try #require(bodies["-[SISub \(selector)]"]) {
            #expect(!body.contains("self = [super"), "false adoption in \(image) \(selector):\n\(body)")
        }
    }
    if image.contains(".O0.") {
        for body in try #require(bodies["-[SISub initDescribing]"]) {
            #expect(body.contains("return self"), "header address erased self in \(image):\n\(body)")
        }
        for body in try #require(bodies["-[SISub initWithN:]"]) {
            #expect(body.contains("= arg0"), "header address erased the scalar argument in \(image):\n\(body)")
        }
    }
}

@Test(arguments: ["libObjCSuperLocal.MRC.O0.dylib", "libObjCSuperLocal.MRC.O1.dylib",
                  "libObjCSuperLocal.MRC.Os.dylib"])
func aReloadOfTheSuperResultReplacesFormerSelfSlotIfPresent(image: String) async throws {
    guard let bodies = try await superLocalBodies(image) else { return }
    for selector in ["initWithX:", "initWithN:", "initViaLocal:"] {
        for body in try #require(bodies["-[SISub \(selector)]"]) {
            #expect(body.contains("self = [super init"), "\(image) \(selector):\n\(body)")
            #expect(body.contains("self->_x = arg0"), "\(image) \(selector):\n\(body)")
            #expect(body.contains("return self"), "\(image) \(selector):\n\(body)")
        }
    }
    for body in try #require(bodies["-[SISub initWithObj:]"]) {
        #expect(body.contains("self = [super init]"), "\(image):\n\(body)")
        #expect(body.contains("return self"), "\(image):\n\(body)")
    }
}

@Test(arguments: ["libObjCSuperLocal.ARC.O0.dylib", "libObjCSuperLocal.ARC.O1.dylib",
                  "libObjCSuperLocal.ARC.Os.dylib"])
func aBoundStrongStoreAdoptsOnlyProvenSuperResultIfPresent(image: String) async throws {
    guard let bodies = try await superLocalBodies(image) else { return }
    for body in try #require(bodies["-[SISub initWithN:]"]) {
        #expect(body.contains("self = [super init]"), "\(image):\n\(body)")
        #expect(body.contains("self->_x = arg0"), "\(image):\n\(body)")
        #expect(body.contains("return self"), "\(image):\n\(body)")
    }
    for body in try #require(bodies["-[SISub initWithObj:]"]) {
        #expect(body.contains("self = [super init]"), "\(image):\n\(body)")
        #expect(body.contains("return self"), "\(image):\n\(body)")
    }
    for selector in ["initOverwritten:", "initReplacedByCall", "initEscaping:", "initKeeping:"] {
        for body in try #require(bodies["-[SISub \(selector)]"]) {
            #expect(!body.contains("self = [super"), "false adoption in \(image) \(selector):\n\(body)")
        }
    }
    if image.contains(".O0.") {
        for selector in ["initWithX:", "initViaLocal:"] {
            for body in try #require(bodies["-[SISub \(selector)]"]) {
                #expect(!body.contains("self = [super"), "unproven stack argument in \(image) \(selector):\n\(body)")
            }
        }
    }
}

@Test func onlyABoundStrongStoreToOneSuperResultFieldCanProveAdoption() {
    var facts = Instruction.Facts()
    facts.namedABIContract = true
    func call(_ name: String, _ facts: Instruction.Facts) -> Instruction {
        Instruction(address: 0x1000, text: "bl 0x2000", controlFlow: .call,
                    branchTarget: 0x2000, callee: .kept(name), facts: facts)
    }
    var site = CallSite()
    site.arguments = [.binary(.add, .callResult(0x3000), .immediate(16)), .argument(0)]
    let candidate = Disassembler.boundStrongFieldOfSuperResult(call("objc_storeStrong", facts), site: site)
    #expect(candidate?.producer == 0x3000 && candidate?.offset == 16)
    var unbound = facts
    unbound.namedABIContract = false
    #expect(Disassembler.boundStrongFieldOfSuperResult(call("objc_storeStrong", unbound), site: site) == nil)
    #expect(Disassembler.boundStrongFieldOfSuperResult(call("other_store", facts), site: site) == nil)
    site.arguments = [.binary(.add, .callResult(0x3000), .immediate(16))]
    #expect(Disassembler.boundStrongFieldOfSuperResult(call("objc_storeStrong", facts), site: site)?.producer == 0x3000)
    site.arguments = []
    #expect(Disassembler.boundStrongFieldOfSuperResult(call("objc_storeStrong", facts), site: site) == nil)
    site.arguments = [.binary(.add, .argument(0), .immediate(16)), .argument(1)]
    #expect(Disassembler.boundStrongFieldOfSuperResult(call("objc_storeStrong", facts), site: site) == nil)
}

@Test func aStrongFieldNeedsAnOwnIvarAndAForwardedResultIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCSuperLocal.ARC.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let image = try BinaryLoader.load(path: path)
    let original = try Data(contentsOf: URL(fileURLWithPath: path))
    for (label, address, expected, replacement) in [
        ("outside-ivar", UInt64(0xd98), [UInt8(0x00), 0x41, 0x00, 0x91],
         [UInt8(0x00), 0x81, 0x00, 0x91]), // add x0, x8, #0x20: beyond SISub's ivars
        ("return-other", UInt64(0xddc), [UInt8(0xe0), 0x0f, 0x40, 0xf9],
         [UInt8(0xe0), 0x03, 0x1f, 0xaa]), // mov x0, xzr instead of returning the super result
    ] {
        let offset = Int(try #require(image.fileOffset(of: address)))
        try #require(Array(original[offset..<(offset + 4)]) == expected, "\(label) fixture changed")
        var data = original
        data.replaceSubrange(offset..<(offset + 4), with: replacement)
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiftdc-strong-ivar-\(label)-\(UUID().uuidString).dylib")
        try data.write(to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .simplified).disassemble(path: copy.path,
                                                                     functionFilter: "initWithObj:")
        }
        for body in [functions.map { $0.renderStructured() }.joined(separator: "\n"),
                     functions.map { $0.renderPseudo() }.joined(separator: "\n")] {
            #expect(!body.contains("self = [super init]"), "\(label):\n\(body)")
        }
    }
}

@Test func anUnboundSuperSpellingStillEscapesItsHeader() throws {
    // x2 is saved directly above a frame objc_super header. An opaque
    // same-name call may retain the header address and later write x2's slot.
    // The bound runtime entry reads only the header's two words.
    let words: [UInt32] = [
        0xd10103ff, 0xf90013e2, 0xa90123e0, 0x910043e0,
        0x94000000, 0xf94013e0, 0x910103ff, 0xd65f03c0,
    ]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    for bound in [false, true] {
        let instructions = decoded.map { item -> Instruction in
            var facts = Instruction.Facts()
            if item.address == 0x1010 { facts.namedABIContract = bound }
            return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                               branchTarget: item.branchTarget, detail: item.detail,
                               callee: .kept(item.address == 0x1010 ? "objc_msgSendSuper2" : nil), facts: facts)
        }
        let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                           startAddress: 0x1000, instructions: instructions, source: .symbol)
        let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
        if bound {
            #expect(trace.exitValues[0x101c] == .argument(0), "bound runtime preserves adjacent scalar")
        } else {
            #expect(trace.exitValues[0x101c] != .argument(0), "unbound same-name call may escape header")
        }
    }
}

@Test func aBoundSuperHeaderDoesNotBorrowAnotherFrameArgument() throws {
    // x0 is the private header; x2 independently passes the address of a
    // scalar local. The called IMP may keep and overwrite that other address.
    let words: [UInt32] = [
        0xd10143ff, 0xf9001be2, 0xa90123e0, 0x9100c3e2, 0x910043e0,
        0x94000000, 0xf9401be0, 0x910143ff, 0xd65f03c0,
    ]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map { item -> Instruction in
        var facts = Instruction.Facts()
        if item.address == 0x1014 { facts.namedABIContract = true }
        return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                           branchTarget: item.branchTarget, detail: item.detail,
                           callee: .kept(item.address == 0x1014 ? "objc_msgSendSuper2" : nil), facts: facts)
    }
    let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .symbol)
    let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
    #expect(trace.exitValues[0x1020] != .argument(0), "x2's independent frame address can escape")
}

/// The reload on its own, as -O0 lowers `self = [super init]; return self`:
/// the receiver is spilled at sp+16 and sp+24, the result is stored over
/// sp+16 and reloaded. Only a single-register load that delivered the
/// result is evidence.
@Test func onlyAReloadThatDeliveredTheResultIsReplacementEvidence() throws {
    let words: [UInt32] = [
        0xd10083ff, 0xf9000be0, 0xf9000fe0,              // sub sp; str x0,[sp,#16]; str x0,[sp,#24]
        0xf0000008, 0xf9403108, 0xa90023e0,              // ldr class at 0x4060; stp x0,x8,[sp]
        0xf0000028, 0xf940a501, 0x910003e0,              // ldr selector at 0x8148; mov x0,sp
        0x94000040, 0xf9000be0, 0xd503201f,              // bl; str x0,[sp,#16]; nop
        0xf9400be0, 0x910083ff, 0xd65f03c0,              // ldr x0,[sp,#16]; add sp; ret
    ]
    let cases: [(label: String, changes: [(Int, UInt32)], adoption: Bool)] = [
        ("complete", [], true),
        // ldp x8,x9,[sp,#16]: x8 is the result and x9 the kept receiver.
        ("a pair load reads the kept receiver too", [(11, 0xa94127e8)], false),
        // ldr x8,[sp,#16] before the result is stored there.
        ("a reload before the store", [(10, 0xf9400be8), (11, 0xf9000be0)], false),
        // ldr x8,[sp,#24]: the other spill still holds the receiver.
        ("a reload of the other spill", [(11, 0xf9400fe8)], false),
    ]
    // The same body with a bound objc_storeStrong(&slot, result) before
    // the reload: the word it releases is the result when the result was
    // stored there first, and the receiver when it was not.
    let strongWords: [UInt32] = Array(words[0 ..< 10]) + [
        0xf9000be0, 0xaa0003e1, 0x910043e0, 0x94000040,  // str x0,[sp,#16]; mov x1,x0; add x0,sp,#16; bl
        0xf9400be0, 0x910083ff, 0xd65f03c0,              // ldr x0,[sp,#16]; add sp; ret
    ]
    let strongCases: [(label: String, changes: [(Int, UInt32)], adoption: Bool)] = [
        ("a strong store over the result", [], true),
        ("a strong store that releases the receiver", [(10, 0xd503201f)], false),
    ]
    let engine = try #require(CapstoneEngine())
    for (control, source) in cases.map({ ($0, words) }) + strongCases.map({ ($0, strongWords) }) {
        var body = source
        for (index, word) in control.changes { body[index] = word }
        let bytes = body.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
        let decoded = engine.disassemble(Data(bytes), address: 0x1000)
        try #require(decoded.count == body.count)
        let call: UInt64 = 0x1000 + 9 * 4
        let instructions = decoded.map { item in
            var facts = Instruction.Facts()
            let strong = item.controlFlow == .call && item.address != call
            facts.namedABIContract = item.address == call || strong
            return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                branchTarget: item.branchTarget, detail: item.detail,
                callee: .kept(item.address == call ? "objc_msgSendSuper2" : strong ? "objc_storeStrong" : nil),
                facts: facts)
        }
        let function = DisassembledFunction(symbol: "-[Probe init]", demangledName: nil, startAddress: 0x1000,
            instructions: instructions, source: .symbol)
        var tracer = ValueTracer()
        tracer.objcInitializerSelectors = [0x8148: "init"]
        tracer.provesObjCSuperInitializer = { selector, searchClass in
            selector == 0x8148 && searchClass == .loaded(0x4060)
        }
        let cfg = FunctionCFG(function)
        let trace = tracer.analyze(function, entry: .objectiveCInitializer(argumentCount: 0), cfg: cfg)
        #expect(trace.callSites[call]?.isObjCSuperInitCandidate == true, Comment(rawValue: control.label))
        #expect(Disassembler.forwardsObjCSuperResultAsSelf(at: call, in: function, cfg: cfg, analysis: trace)
            == control.adoption, Comment(rawValue: control.label))
    }
}

@Test func aSameNamedUnboundStrongStoreIsOpaque() throws {
    // An in-image call with the runtime helper's spelling has no imported
    // ABI contract. It may retain x0's frame address and rewrite the slot.
    let words: [UInt32] = [
        0xd100c3ff, 0xf9000be2, 0x910043e0, 0xaa1f03e1,
        0x94000000, 0xf9400be0, 0x9100c3ff, 0xd65f03c0,
    ]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                    branchTarget: item.branchTarget, detail: item.detail,
                    callee: .kept(item.address == 0x1010 ? "objc_storeStrong" : nil))
    }
    let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .symbol)
    let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
    #expect(trace.exitValues[0x101c] != .immediate(0), "unbound same-name call may rewrite its slot")
}

/// A bound strong store writes its value at the slot, unless an address
/// that escaped earlier reaches the slot: the release it ends with can run
/// a `dealloc` that writes through that address.
@Test func aStrongStoreKeepsItsValueOnlyInAnUnreachedSlot() throws {
    // sub sp; add x0,sp,#16; bl opaque; add x0,sp,#16; mov x1,xzr;
    // bl objc_storeStrong; ldr x0,[sp,#16]; add sp; ret
    let words: [UInt32] = [
        0xd100c3ff, 0x910043e0, 0x94000040, 0x910043e0, 0xaa1f03e1,
        0x94000040, 0xf9400be0, 0x9100c3ff, 0xd65f03c0,
    ]
    let engine = try #require(CapstoneEngine())
    for escaped in [true, false] {
        var body = words
        if !escaped { body[2] = 0xd503201f }
        let data = Data(body.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let decoded = engine.disassemble(data, address: 0x1000)
        try #require(decoded.count == body.count)
        let instructions = decoded.map { item in
            var facts = Instruction.Facts()
            facts.namedABIContract = item.address == 0x1014
            return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                               branchTarget: item.branchTarget, detail: item.detail,
                               callee: .kept(item.address == 0x1014 ? "objc_storeStrong" : nil), facts: facts)
        }
        let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                           startAddress: 0x1000, instructions: instructions, source: .symbol)
        let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
        #expect((trace.exitValues[0x1020] == .immediate(0)) == !escaped, "escaped: \(escaped)")
    }
}
