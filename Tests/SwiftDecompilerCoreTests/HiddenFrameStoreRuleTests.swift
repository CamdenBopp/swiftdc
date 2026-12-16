import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A store to the function's own frame has no statement. The audit says
/// why for each one, so a store hidden for no good reason can be counted:
/// the `buf[63] = 0` between `strncpy` and `strlen` was hidden as a spill.
/// Nothing here changes what is rendered.
@Test func aHiddenFrameStoreIsExplainedByOneRule() {
    typealias Store = (address: UInt64, slot: Int64, bytes: Int, savesEntryRegister: Bool)
    func rule(_ store: Store, passed: Set<Int64> = [], loads: [(slot: Int64, bytes: Int)] = [])
        -> Disassembler.HiddenFrameStoreRule? {
        Disassembler.hiddenFrameStoreRules(stores: [store], passed: passed, loads: loads)[store.address]
    }
    // A save stays a save whatever else is true of its slot.
    #expect(rule((0x10, -16, 16, true), passed: [-32], loads: [(-16, 16)]) == .entrySave)
    // Loaded back, whole or in part, at either end.
    #expect(rule((0x10, -16, 8, false), loads: [(-16, 8)]) == .reloaded)
    #expect(rule((0x10, -16, 8, false), loads: [(-12, 4)]) == .reloaded)
    #expect(rule((0x10, -16, 8, false), loads: [(-20, 8)]) == .reloaded)
    // A load that only touches the store's edge reads none of it.
    #expect(rule((0x10, -16, 8, false), loads: [(-24, 8)]) == .unread)
    #expect(rule((0x10, -16, 8, false), loads: [(-8, 8)]) == .unread)
    // Reloaded wins over a passed address: the function reads it itself.
    #expect(rule((0x10, -16, 8, false), passed: [-32], loads: [(-16, 8)]) == .reloaded)
    // Starting at a passed address: the first bytes of what the callee
    // was given, whatever else was passed.
    #expect(rule((0x10, -16, 1, false), passed: [-16]) == .atPassedAddress)
    #expect(rule((0x10, -16, 16, false), passed: [-80, -16]) == .atPassedAddress)
    // Above one, and never below every one. A store that only covers a
    // passed address starts below it.
    #expect(rule((0x10, -16, 1, false), passed: [-80]) == .abovePassedAddress)
    #expect(rule((0x10, -15, 1, false), passed: [-16]) == .abovePassedAddress)
    #expect(rule((0x10, -24, 16, false), passed: [-16]) == .unread)
    #expect(rule((0x10, -16, 1, false), passed: [-8]) == .unread)
    #expect(rule((0x10, -16, 1, false)) == .unread)
}

/// The prologue's save is of a register nothing has written yet. A value
/// the function put in x19 itself is the program's.
@Test func onlyAnUnwrittenCallerRegisterIsASave() {
    let firstWrites = ["x19": 4, "v8": 2]
    #expect(Disassembler.savesAnEntryRegister(["x29", "x30"], at: 1, firstWrites: firstWrites))
    #expect(Disassembler.savesAnEntryRegister(["x19"], at: 3, firstWrites: firstWrites))
    #expect(Disassembler.savesAnEntryRegister(["x19"], at: 4, firstWrites: firstWrites))
    #expect(!Disassembler.savesAnEntryRegister(["x19"], at: 5, firstWrites: firstWrites))
    #expect(Disassembler.savesAnEntryRegister(["d8"], at: 1, firstWrites: firstWrites))
    #expect(!Disassembler.savesAnEntryRegister(["d8"], at: 3, firstWrites: firstWrites))
    // Registers a callee may clobber are never saves, nor is a constant.
    #expect(!Disassembler.savesAnEntryRegister(["x0", "x8", "x18", "d7", "d16", nil, "0"], at: 0, firstWrites: [:]))
    // One saved register of a pair makes the pair a save.
    #expect(Disassembler.savesAnEntryRegister(["x0", "x20"], at: 0, firstWrites: [:]))
}

@Test func frameStoresAreLabelledWithTheirRuleIfPresent() async throws {
    let path = "Fixtures/Sample/libEscapedStore.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let recorder = ProbeRecorder(filter: ProbeFilter(events: [ProbeEvent.memoryWrite.id]))
    let functions = try await withStableDependencies {
        try await Probe.recording(recorder) { try await Disassembler(preset: .default).disassemble(path: path) }
    }
    var rules: [UInt64: String] = [:]
    for record in recorder.records {
        guard let address = record.address,
              case .label("frame")? = record.fields.first(where: { $0.key == "level" })?.value,
              case .label(let rule)? = record.fields.first(where: { $0.key == "rule" })?.value
        else { continue }
        rules[address] = rule
    }
    /// The rules of the stores in one function, in address order, each
    /// with its mnemonic.
    func stores(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.symbol == "_\(name)" })
        return function.instructions.compactMap { insn in
            rules[insn.address].map { "\(insn.text.prefix { $0 != "\t" && $0 != " " }) \($0)" }
        }
    }
    #expect(try stores("terminate") == ["stp entry-save", "strb above-passed-address"])
    // A store at a passed address is shown, so it is no hidden store.
    #expect(try stores("build") == ["stp entry-save"])
    #expect(try stores("scratch") == ["str reloaded"])
    // A function with no call and no result takes the leaf path.
    #expect(try stores("idle").sorted() == ["str reloaded", "str unread"])
    #expect(try stores("fail_with") == ["stp entry-save", "strb above-passed-address"])
    let relay = try stores("relay")
    #expect(!relay.isEmpty && relay.allSatisfy { $0.hasSuffix("entry-save") }, Comment(rawValue: "\(relay)"))
}

/// `struct Pair pair = { x, 7 }; return consume(&pair)`: the two words
/// are stored at the address `consume` is given and never loaded back
/// here. They are what the callee reads, and the render showed
/// `consume(…)` alone. A store that starts at a passed address is in the
/// object whatever its size, so it is shown. `buf[63] = 0` starts above
/// the address `strlen` is given: whether the buffer reaches it needs
/// the buffer's extent, and it stays hidden.
@Test func aStoreAtAPassedFrameAddressIsShownIfPresent() async throws {
    let path = "Fixtures/Sample/libEscapedStore.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.symbol == "_\(name)" }).renderStructured()
    }
    let build = try render("build")
    #expect(build.contains("    mem64[local_20] = arg0; mem64[local_20 + 0x8] = 7\n    consume("), Comment(rawValue: build))
    let relay = try render("relay")
    #expect(relay.contains("    mem64[local_30] = x0; mem64[local_30 + 0x8] = arg0\n    consume("), Comment(rawValue: relay))
    for name in ["terminate", "fail_with", "scratch", "idle"] {
        let text = try render(name)
        #expect(!text.contains("mem"), Comment(rawValue: text))
    }
}

/// The tracer records each load from the frame with the bytes it reads:
/// a pair load reads both words, a `w` load four bytes.
@Test func aFrameLoadIsRecordedWithItsWidth() throws {
    // sub sp, sp, #0x20; stp x0, x1, [sp, #0x10]; str x2, [sp, #8];
    // ldp x3, x4, [sp, #0x10]; ldr w5, [sp, #8]; add sp, sp, #0x20; ret
    let words: [UInt32] = [0xd10083ff, 0xa90107e0, 0xf90007e2, 0xa94113e3, 0xb9400be5, 0x910083ff, 0xd65f03c0]
    let function = try frameLoadFunction(words)
    let analysis = ValueTracer().analyze(function, entry: .swiftFunction(scalarArguments: [:]))
    let pair = try #require(analysis.frameLoads.first { $0.address == 0x100c })
    let word = try #require(analysis.frameLoads.first { $0.address == 0x1010 })
    #expect(pair.bytes == 16)
    #expect(word.bytes == 4)
    // The pair starts eight bytes above the word.
    #expect(pair.slot == word.slot + 8)
    #expect(Set(analysis.frameLoads.map(\.address)) == [0x100c, 0x1010])
    // Both stores are loaded back, the pair through its second word too.
    let rules = Disassembler.hiddenFrameStoreRules(
        stores: [(0x1004, pair.slot + 8, 8, false), (0x1008, word.slot + 4, 4, false)],
        passed: [], loads: analysis.frameLoads.map { ($0.slot, $0.bytes) })
    #expect(rules[0x1004] == .reloaded)
    #expect(rules[0x1008] == .unread)
}

/// The two words a proven `super` send is given are explained by the
/// send, `[super sel]`: `stp x0, x8, [sp]` then `mov x0, sp` printed
/// `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` beside it.
/// Nothing past the pair is covered, and a pair no send proves is not.
@Test func aProvenSuperSendsPairIsExplainedByItsSend() {
    typealias Store = (address: UInt64, slot: Int64, bytes: Int, savesEntryRegister: Bool)
    func rule(_ store: Store, pairs: Set<Int64>, loads: [(slot: Int64, bytes: Int)] = [])
        -> Disassembler.HiddenFrameStoreRule? {
        Disassembler.hiddenFrameStoreRules(stores: [store], passed: [-32], loads: loads, superPairs: pairs)[store.address]
    }
    // Both words at once, and each alone.
    #expect(rule((0x10, -32, 16, false), pairs: [-32]) == .objcSuperPair)
    #expect(rule((0x10, -32, 8, false), pairs: [-32]) == .objcSuperPair)
    #expect(rule((0x10, -24, 8, false), pairs: [-32]) == .objcSuperPair)
    // The same stores with no proven send are what a callee was given.
    #expect(rule((0x10, -32, 16, false), pairs: []) == .atPassedAddress)
    #expect(rule((0x10, -24, 8, false), pairs: []) == .abovePassedAddress)
    // Past the pair's end, or reaching past it, or below it.
    #expect(rule((0x10, -16, 8, false), pairs: [-32]) == .abovePassedAddress)
    #expect(rule((0x10, -24, 16, false), pairs: [-32]) == .abovePassedAddress)
    #expect(rule((0x10, -40, 8, false), pairs: [-32]) == .unread)
    // A pair the function loads back is still its own local.
    #expect(rule((0x10, -32, 16, false), pairs: [-32], loads: [(-24, 8)]) == .reloaded)
    // A slot as far from the pair as two can be is not in it.
    #expect(rule((0x10, Int64.max - 8, 8, false), pairs: [Int64.min]) == .abovePassedAddress)
}

/// A pair store is both its words: loading the second alone reads it.
@Test func aPairStoreIsReloadedThroughEitherWord() throws {
    // sub sp, sp, #0x20; stp x0, x1, [sp]; ldr x2, [sp, #8];
    // add sp, sp, #0x20; ret
    let function = try frameLoadFunction([0xd10083ff, 0xa90007e0, 0xf94007e2, 0x910083ff, 0xd65f03c0])
    let analysis = ValueTracer().analyze(function, entry: .swiftFunction(scalarArguments: [:]))
    let rules = Disassembler.hiddenFrameStoreRules(in: function, analysis: analysis, sites: analysis.callSites)
    #expect(rules == [0x1004: .reloaded])
}

private func frameLoadFunction(_ words: [UInt32]) throws -> DisassembledFunction {
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    return DisassembledFunction(symbol: "_frameLoads", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }, source: .symbol)
}

/// A shown frame store names its slot as the call given that address
/// does. `stp x0, x1, [sp, #0x10]` then `add x1, sp, #0x10` in
/// `genTwo`: the store read `mem64[local_50 + 0x10]` and the argument
/// `local_40`, one address under two names.
@Test func aShownFrameStoreNamesItsSlotLikeTheCallIfPresent() async throws {
    let path = "Fixtures/Sample/libGenExUse.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let genTwo = try #require(functions.first { $0.symbol == "_$s8GenExUse6genTwoyS2i_S2itF" }).renderStructured()
    #expect(genTwo.contains("    mem64[local_40] = x0; mem64[local_40 + 0x8] = x1\n    mem8[local_41] = (arg2 & 255)\n"),
            Comment(rawValue: genTwo))
    #expect(genTwo.contains("gTwo<A, B>(arg0, local_40, local_41)"), Comment(rawValue: genTwo))
}

/// The interpolation fold reads a run of appends. -Onone stores each
/// operand to the slot its append is given, and that store is now a
/// statement inside the run: it neither ends the run nor disappears.
@Test func aFrameStoreInsideAnInterpolationRunIsKeptAheadOfTheString() {
    let builder = "Swift.DefaultStringInterpolation.init(literalCapacity:interpolationCount:)(3, 2)"
    func literal(_ text: String) -> String {
        "Swift.DefaultStringInterpolation.appendLiteral(Swift.String.init(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)(\"\(text)\", \(text.count), 1))"
    }
    func value(_ slot: String) -> String { "Swift.DefaultStringInterpolation.appendInterpolation<A>(\(slot))" }
    let close = "return Swift.String.init(stringInterpolation:)(?)"
    // Two stores together, one of them a pair, then one alone.
    #expect(DisassembledFunction.foldSwiftIdioms([
        builder, literal("a="), "mem64[local_40] = arg0", "mem64[local_50] = x0; mem64[local_50 + 0x8] = x1",
        value("local_40"), literal(" b="), "mem8[local_41] = 7", value("local_41"), close,
    ]) == ["mem64[local_40] = arg0", "mem64[local_50] = x0; mem64[local_50 + 0x8] = x1", "mem8[local_41] = 7",
           #"return "a=\(local_40) b=\(local_41)""#])
    // A store after the last append is outside the run.
    #expect(DisassembledFunction.foldSwiftIdioms([builder, literal("a="), value("local_40"), "mem64[local_48] = 1", close])
        == [#""a=\(local_40)""#, "mem64[local_48] = 1", close])
    // A store through a pointer is no part of the lowering: it ends it.
    let through = [builder, literal("a="), "mem64[arg0] = 1", value("local_40"), close]
    #expect(DisassembledFunction.foldSwiftIdioms(through).contains("mem64[arg0] = 1"))
    #expect(!DisassembledFunction.foldSwiftIdioms(through).contains { $0.hasPrefix("return \"") })
    // A run folds only from its start. A first piece that is no literal
    // leaves the run unfolded, and the append after a kept store does not
    // start one: the tail read as the whole string.
    let unparsed = [builder, "Swift.DefaultStringInterpolation.appendLiteral(?)", "mem64[local_40] = arg0",
                    value("local_40"), literal(" done"), close]
    #expect(DisassembledFunction.foldSwiftIdioms(unparsed) == unparsed)
}

@Test func onlyStoresToTheFrameAreFrameStoreStatements() {
    for statement in ["mem64[local_40] = arg0", "mem8[local_41] = (arg2 & 255)", "mem128[local_70] = ?",
                      "mem64[local_50] = x0; mem64[local_50 + 0x8] = x1"] {
        #expect(DisassembledFunction.isFrameStoreStatement(statement), "\(statement)")
    }
    for statement in ["", "mem64[arg0] = 1", "mem64[x0 + 0x10] = arg1", "mem[local_40] = 1", "memcpy(local_40, arg0, 8)",
                      "mem64[local_40]", "let r0 = mem64[local_40] = 1", "mem64[local_40] = 1; consume(local_40)",
                      "mem64[local_40] = 1; mem64[arg0] = 2", "memx[local_40] = 1"] {
        #expect(!DisassembledFunction.isFrameStoreStatement(statement), "\(statement)")
    }
}
