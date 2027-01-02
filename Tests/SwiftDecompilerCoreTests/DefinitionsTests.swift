import Foundation
import Testing
@testable import SwiftDecompilerCore

private typealias Location = Definitions.Location

private func body(_ words: [UInt32]) throws -> DisassembledFunction {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                    branchTarget: item.branchTarget, detail: item.detail, callee: .kept(nil))
    }
    return DisassembledFunction(symbol: "_f", demangledName: nil, startAddress: 0x1000,
                                instructions: instructions, source: .address)
}

private func table(_ words: [UInt32], callDefinitions: (Int) -> UInt64? = { _ in nil }) throws -> Definitions {
    let function = try body(words)
    return Definitions(function, cfg: FunctionCFG(function), callDefinitions: callDefinitions)
}

private func x(_ number: Int) -> Location { Location(index: number) }

private let ret: UInt32 = 0xd65f03c0

/// `cbz x0, L; mov x8, #1; b M; L: mov x8, #2; M: mov x0, x8; ret`
@Test func aRegisterWrittenOnBothArmsJoinsWhereTheyMeet() throws {
    let definitions = try table([0xb4000060, 0xd2800028, 0x14000002, 0xd2800048, 0xaa0803e0, ret])
    let merge = try #require(definitions.cfg.block(startingAt: 0x1010))
    #expect(definitions.reaching(x(8), before: 4) == .join(merge))
    #expect(definitions.inputs(ofJoinAt: merge, x(8)) == [.write(1), .write(3)])
    // Each arm reads its own write, and the entry's x8 before it.
    #expect(definitions.reaching(x(8), before: 2) == .write(1))
    #expect(definitions.reaching(x(8), before: 1) == .entry)
    #expect(definitions.reaching(x(8), after: 1) == .write(1))
    // x0 is written by neither arm: no join, the entry's value.
    #expect(definitions.reaching(x(0), before: 4) == .entry)
    #expect(definitions.inputs(ofJoinAt: merge, x(0)).isEmpty)
    // `mov x0, x8` copies: the returned x0 is the joined x8.
    #expect(definitions.reaching(x(0), before: 5) == .write(4))
    let root = definitions.root(x(0), .write(4))
    #expect(root.location == x(8) && root.definition == .join(merge))
    // Past the end, and a block index that is none.
    #expect(definitions.reaching(x(0), before: 6) == nil)
    #expect(definitions.inputs(ofJoinAt: 99, x(8)).isEmpty)
}

/// `mov x8, #0; H: add x8, x8, x1; subs x0, x0, #1; b.ne H; mov x0, x8; ret`
@Test func aLoopHeaderJoinsTheEntryWithTheBackEdge() throws {
    let definitions = try table([0xd2800008, 0x8b010108, 0xf1000400, 0x54ffffc1, 0xaa0803e0, ret])
    let header = try #require(definitions.cfg.block(startingAt: 0x1004))
    #expect(definitions.reaching(x(8), before: 1) == .join(header))
    #expect(definitions.inputs(ofJoinAt: header, x(8)) == [.write(0), .write(1)])
    #expect(definitions.reaching(x(0), before: 2) == .join(header))
    #expect(definitions.inputs(ofJoinAt: header, x(0)) == [.entry, .write(2)])
    // x1 is never written: the entry's, with no join at the header.
    #expect(definitions.reaching(x(1), before: 1) == .entry)
    // The branch reads the flags `subs` set.
    #expect(definitions.reaching(.flags, before: 3) == .write(2))
    #expect(definitions.reaching(.flags, before: 2) == .join(header))
    // After the loop, x8 is the body's write.
    #expect(definitions.reaching(x(8), before: 4) == .write(1))
}

/// `H: add x8, x8, x1; subs x0, x0, #1; b.ne H; ret`: the entry block is
/// the loop header, and its join's first input is the entry's own value.
@Test func aJoinAtTheEntryBlockStartsWithTheEntryValue() throws {
    let definitions = try table([0x8b010108, 0xf1000400, 0x54ffffc1, ret])
    #expect(definitions.reaching(x(8), before: 0) == .join(0))
    #expect(definitions.inputs(ofJoinAt: 0, x(8)) == [.entry, .write(0)])
    #expect(definitions.reaching(x(1), before: 0) == .entry)
}

/// `mov x19, x0; bl f; mov x1, x19; add x0, x0, x1; ret`
@Test func aCallDefinesWhatItsCalleeMayChange() throws {
    let words: [UInt32] = [0xaa0003f3, 0x94000100, 0xaa1303e1, 0x8b010000, ret]
    let definitions = try table(words)
    #expect(definitions.reaching(x(0), before: 3) == .call(1))
    #expect(definitions.reaching(x(8), before: 3) == .call(1))
    #expect(definitions.reaching(x(18), before: 3) == .call(1))
    #expect(definitions.reaching(x(30), before: 3) == .call(1))
    #expect(definitions.reaching(.flags, before: 3) == .call(1))
    #expect(definitions.reaching(try #require(Location.vector(0)), before: 3) == .call(1))
    #expect(definitions.reaching(try #require(Location.vector(8)), before: 3) == .call(1))
    // A callee-saved register is kept, and the copy chain reaches the entry's x0.
    #expect(definitions.reaching(x(19), before: 2) == .write(0))
    #expect(definitions.reaching(x(20), before: 3) == .entry)
    let root = definitions.root(x(1), .write(2))
    #expect(root.location == x(0) && root.definition == .entry)
    // A callee known not to keep x19 defines it too.
    let clobbering = try table(words) { $0 == 1 ? Definitions.defaultCallDefinitions | x(19).mask : nil }
    #expect(clobbering.reaching(x(19), before: 2) == .call(1))
    #expect(clobbering.root(x(1), .write(2)).definition == .call(1))
    // The stack probe keeps the argument registers and x8.
    let probing = try table(words) { $0 == 1 ? Definitions.stackProbeDefinitions : nil }
    #expect(probing.reaching(x(0), before: 3) == .entry)
    #expect(probing.reaching(x(8), before: 3) == .entry)
    #expect(probing.reaching(x(10), before: 3) == .entry)
    for number in [9, 16, 17, 30] { #expect(probing.reaching(x(number), before: 3) == .call(1)) }
    #expect(probing.reaching(.flags, before: 3) == .call(1))
    // A call that returns its argument still defines x0, and the root
    // is the x0 it was given.
    let handing = Definitions(try body(words), cfg: FunctionCFG(try body(words)), returnsFirstArgument: { $0 == 1 })
    #expect(handing.reaching(x(0), before: 3) == .call(1))
    let handed = handing.root(x(0), .call(1))
    #expect(handed.location == x(0) && handed.definition == .entry)
    // Only x0 is handed through, and only by such a call.
    #expect(handing.root(x(1), .call(1)).definition == .call(1))
    #expect(definitions.root(x(0), .call(1)).definition == .call(1))
}

/// `ldp x8, x9, [x0]; ldr x10, [x0], #8; str x8, [x0]; cmp x0, x1;
/// mov w11, w9; ret; mov x0, #1; ret`
@Test func whatEachKindOfInstructionDefines() throws {
    let definitions = try table([0xa9402408, 0xf840840a, 0xf9000008, 0xeb01001f, 0x2a0903eb, ret, 0xd2800020, ret])
    // A pair load writes both registers and not its base.
    #expect(definitions.reaching(x(8), before: 1) == .write(0))
    #expect(definitions.reaching(x(9), before: 1) == .write(0))
    #expect(definitions.reaching(x(0), before: 1) == .entry)
    // A post-indexed load writes its base too.
    #expect(definitions.reaching(x(10), before: 2) == .write(1))
    #expect(definitions.reaching(x(0), before: 2) == .write(1))
    // A store writes no register; a compare writes only the flags.
    #expect(definitions.reaching(x(8), before: 5) == .write(0))
    #expect(definitions.reaching(x(0), before: 5) == .write(1))
    #expect(definitions.reaching(x(1), before: 5) == .entry)
    #expect(definitions.reaching(.flags, before: 3) == .entry)
    #expect(definitions.reaching(.flags, before: 5) == .write(3))
    // A 32-bit move is a write, not a whole copy.
    #expect(definitions.reaching(x(11), before: 5) == .write(4))
    #expect(definitions.root(x(11), .write(4)).definition == .write(4))
    // The code after the first `ret` is never reached.
    #expect(!definitions.isReachable(6))
    #expect(definitions.reaching(x(0), before: 7) == nil)
    #expect(definitions.reaching(x(0), after: 6) == nil)
    // sp and the zero register are no locations.
    #expect(Location(PhysReg(kind: .stackPointer, number: 31, widthBits: 64)) == nil)
    #expect(Location(PhysReg(kind: .zero, number: 31, widthBits: 64)) == nil)
    #expect(Location.general(31) == nil && Location.vector(32) == nil)
    #expect(x(3).description == "x3" && Location.vector(2)?.description == "v2" && Location.flags.description == "nzcv")
}

/// `cas x0, x1, [x2]; casp x0, x1, x2, x3, [x4]; swp x1, x2, [x0];
/// ldadd x1, x2, [x0]; ldxp x5, x6, [x2]; stxr w7, x1, [x2];
/// ldpsw x8, x9, [x0], #8; ret`: the registers each one loads into.
@Test func atomicAndPairInstructionsDefineWhatTheyLoad() throws {
    let definitions = try table([0xc8a07c41, 0x48207c82, 0xf8218002, 0xf8210002, 0xc87f1845, 0xc8077c41, 0x68c12408, ret])
    #expect(definitions.reaching(x(0), after: 0) == .write(0))
    #expect(definitions.reaching(x(0), after: 1) == .write(1))
    #expect(definitions.reaching(x(1), after: 1) == .write(1))
    #expect(definitions.reaching(x(2), after: 2) == .write(2))
    #expect(definitions.reaching(x(2), after: 3) == .write(3))
    #expect(definitions.reaching(x(5), after: 4) == .write(4))
    #expect(definitions.reaching(x(6), after: 4) == .write(4))
    #expect(definitions.reaching(x(7), after: 5) == .write(5))
    #expect(definitions.reaching(x(8), after: 6) == .write(6))
    #expect(definitions.reaching(x(9), after: 6) == .write(6))
    #expect(definitions.reaching(x(0), after: 6) == .write(6))
    // A register none of them names is untouched. (An address register
    // may count as written: `casp`'s x4 does. That errs the safe way.)
    #expect(definitions.reaching(x(10), before: 7) == .entry)
}

/// `mov v0.d[0], x1; ret`: one lane of v0 is written, which is no copy
/// of x1 into the whole register.
@Test func aLaneMoveIsNoWholeCopy() throws {
    let definitions = try table([0x4e081c20, ret])
    let v0 = try #require(Location.vector(0))
    #expect(definitions.reaching(v0, before: 1) == .write(0))
    let root = definitions.root(v0, .write(0))
    #expect(root.location == v0 && root.definition == .write(0))
}

/// A call returns its argument only by the ARC runtime's contract: the
/// name alone is not it, and another runtime call has no such contract.
@Test func onlyAnARCIdentityCallReturnsItsArgument() throws {
    let call = try #require(try body([0x94000100, ret]).instructions.first)
    func named(_ callee: String, contract: Bool) -> Instruction {
        var facts = call.facts
        facts.arcIdentityContract = contract
        return Instruction(address: call.address, text: call.text, annotation: "→ \(callee)", controlFlow: call.controlFlow,
                           branchTarget: call.branchTarget, detail: call.detail, callee: .kept(callee), facts: facts)
    }
    #expect(Definitions.returnsItsArgument(named("objc_retain", contract: true)))
    #expect(!Definitions.returnsItsArgument(named("objc_retain", contract: false)))
    #expect(!Definitions.returnsItsArgument(named("objc_release", contract: true)))
    #expect(!Definitions.returnsItsArgument(call))
}

/// An instruction with no decoded detail may write anything.
@Test func anUndecodedInstructionDefinesEverything() throws {
    let decoded = try body([0xd2800028, 0xd503201f, ret])
    let blind = decoded.instructions.enumerated().map { index, insn in
        index == 1 ? Instruction(address: insn.address, text: insn.text, controlFlow: insn.controlFlow,
                                 branchTarget: insn.branchTarget, detail: nil, callee: .kept(nil)) : insn
    }
    let function = DisassembledFunction(symbol: "_f", demangledName: nil, startAddress: 0x1000,
                                        instructions: blind, source: .address)
    let definitions = Definitions(function, cfg: FunctionCFG(function))
    #expect(definitions.reaching(x(8), before: 1) == .write(0))
    #expect(definitions.reaching(x(8), before: 2) == .write(1))
    #expect(definitions.reaching(x(25), before: 2) == .write(1))
    #expect(definitions.reaching(.flags, before: 2) == .write(1))
}

/// Reaching definitions the textbook way: per location, the set of
/// writes (or the entry, -1) that may reach each block's start.
private struct BruteReaching {
    let atStart: [[Set<Int>]]
    let defined: [UInt64]

    init(_ function: DisassembledFunction, cfg: FunctionCFG) {
        let defined: [UInt64] = function.instructions.map { insn in
            if insn.controlFlow == .call { return Definitions.defaultCallDefinitions }
            return insn.detail.map(Definitions.writes) ?? ~0
        }
        var atStart = [[Set<Int>]](repeating: [Set<Int>](repeating: [], count: Location.count), count: cfg.blocks.count)
        guard !cfg.blocks.isEmpty else { self.atStart = atStart; self.defined = defined; return }
        atStart[0] = [Set<Int>](repeating: [-1], count: Location.count)
        var work = [0]
        while let block = work.popLast() {
            var state = atStart[block]
            for index in cfg.blocks[block].range {
                for location in 0..<Location.count where defined[index] & (1 << UInt64(location)) != 0 {
                    state[location] = [index]
                }
            }
            for successor in Set(cfg.blocks[block].successorIDs) {
                var changed = false
                for location in 0..<Location.count where !state[location].isSubset(of: atStart[successor][location]) {
                    atStart[successor][location].formUnion(state[location])
                    changed = true
                }
                if changed { work.append(successor) }
            }
        }
        self.atStart = atStart
        self.defined = defined
    }

    func reaching(_ location: Int, before index: Int, in cfg: FunctionCFG) -> Set<Int> {
        let block = cfg.blockOfInstruction[index]
        var cursor = index - 1
        while cursor >= cfg.blocks[block].range.lowerBound {
            if defined[cursor] & (1 << UInt64(location)) != 0 { return [cursor] }
            cursor -= 1
        }
        return atStart[block][location]
    }
}

/// The writes a definition stands for, joins opened.
private func leaves(_ definition: Definitions.Definition, _ location: Location, in definitions: Definitions) -> Set<Int> {
    var result = Set<Int>(), seen = Set<Int>(), work = [definition]
    while let next = work.popLast() {
        switch next {
        case .entry: result.insert(-1)
        case .write(let index), .call(let index): result.insert(index)
        case .join(let block):
            if seen.insert(block).inserted { work.append(contentsOf: definitions.inputs(ofJoinAt: block, location)) }
        }
    }
    return result
}

/// Every instruction of every function of a twentieth of the fixtures:
/// the table's answer, with its joins opened, is the textbook reaching
/// set; one definition where the set has one member and a join where it
/// has more. (2026-12-14: 13,811 functions,
/// 5,391,616 queries, 13,677 answered by a join, none of them a join of one
/// definition.)
@Test func definitionsAgreeWithReachingDefinitionsOnTheFixturesIfPresent() async throws {
    let directory = "Fixtures/Sample"
    let images = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
        .filter { $0.hasSuffix(".dylib") }.sorted()
    guard !images.isEmpty else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "no fixtures")
        return
    }
    let step = ProcessInfo.processInfo.environment["SWIFTDC_DEFINITIONS_ALL"] == nil ? 20 : 1
    var functions = 0, skipped = 0, queries = 0, joined = 0, singleJoins = 0, copies = 0
    // One image in twenty, chosen by its name and not by its place in the
    // list: a fixture added to the directory moved every later image into
    // or out of a sample taken by position, and the counts below fell
    // under their floors on two commits that only added a fixture.
    func sampled(_ name: String) -> Bool {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in name.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return hash % UInt64(step) == 0
    }
    for image in images where sampled(image) {
        let all = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: "\(directory)/\(image)")
        }
        for function in all {
            let cfg = FunctionCFG(function)
            guard cfg.blocks.count <= 120, function.instructions.count <= 2_000 else { skipped += 1; continue }
            let definitions = Definitions(function, cfg: cfg)
            let brute = BruteReaching(function, cfg: cfg)
            functions += 1
            for index in function.instructions.indices where definitions.isReachable(index) {
                for location in 0..<Location.count {
                    let place = Location(index: location)
                    guard let definition = definitions.reaching(place, before: index) else {
                        Issue.record("\(image) \(function.symbol) +\(index) \(place): reached, no definition")
                        return
                    }
                    let expected = brute.reaching(location, before: index, in: cfg)
                    let got = leaves(definition, place, in: definitions)
                    queries += 1
                    if case .join = definition {
                        joined += 1
                        if expected.count == 1 { singleJoins += 1 }
                    } else if expected.count != 1 {
                        Issue.record("\(image) \(function.symbol) +\(index) \(place): \(definition) for \(expected.sorted())")
                        return
                    }
                    guard got == expected else {
                        Issue.record("\(image) \(function.symbol) +\(index) \(place): \(got.sorted()) not \(expected.sorted())")
                        return
                    }
                }
                if case .write(let writer)? = definitions.reaching(Location(index: 0), before: index),
                   definitions.root(Location(index: 0), .write(writer)).definition != .write(writer) { copies += 1 }
            }
        }
    }
    print("definitions: functions \(functions), skipped \(skipped), queries \(queries), joined \(joined), single-input joins \(singleJoins), copies \(copies)")
    #expect(functions > 1_000, "functions \(functions), skipped \(skipped)")
    #expect(joined > 10_000 && copies > 1_000, "joined \(joined), copies \(copies)")
    #expect(singleJoins == 0, "a join of one definition: \(singleJoins)")
    #expect(skipped * 20 < functions, "skipped \(skipped)")
}
