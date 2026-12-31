import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An async function keeps a variable that lives across an await in its
/// frame, at an offset from x22. Every store through x22 was classed as a
/// spill and hidden, the one that updates such a variable included.
/// asyncsum.swift's `for await v in s { t += v }` is, after each resume,
/// `ldr x8, [x22, #0x40]; ldr x9, [x22, #0x10]; adds x8, x8, x9; b.vs …;
/// str x8, [x22, #0x40]`, and the funclet read as a loop that awaits and
/// adds nothing.

private let loadTotal: UInt32 = 0xf94022c8     // ldr x8, [x22, #0x40]
private let loadValue: UInt32 = 0xf9400ac9     // ldr x9, [x22, #0x10]
private let addBoth: UInt32 = 0xab090108       // adds x8, x8, x9
private let trapOnOverflow: UInt32 = 0x54000046 // b.vs +8
private let storeTotal: UInt32 = 0xf90022c8    // str x8, [x22, #0x40]
private let call: UInt32 = 0x940003ff          // bl

private func update(_ words: [UInt32], entered: Set<UInt64> = []) throws -> String? {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    return Disassembler.asyncFrameUpdate(storeAt: instructions.count - 1, in: instructions, branchTargets: entered)
}

@Test func aStoreThatUpdatesItsOwnSlotIsAnAssignment() throws {
    let total = "mem64[x22 + 0x40]"
    #expect(try update([loadTotal, loadValue, addBoth, trapOnOverflow, storeTotal])
        == "\(total) = (\(total) + mem64[x22 + 0x10])")
    // add x8, x8, #1
    #expect(try update([loadTotal, 0x91000508, storeTotal]) == "\(total) = (\(total) + 1)")
    // subs x8, x9, x8: the operands keep their order.
    #expect(try update([loadTotal, loadValue, 0xeb080128, storeTotal]) == "\(total) = (mem64[x22 + 0x10] - \(total))")
    // The other operand is a register nothing here loaded: add x8, x8, x1.
    #expect(try update([loadTotal, 0x8b010108, storeTotal]) == "\(total) = (\(total) + x1)")
}

/// The slot written need not be one of the operands. `closure #1 in
/// groupSum` of the comparison corpus (actors, act1_O) keeps its total in
/// x21 and stores each sum to the frame: `ldur x8, [x22, #0x48]; adds x8,
/// x21, x8; b.vs …; str x8, [x22, #0x90]`. Its view announced the add
/// (`// traps on overflow: (x21 + x8)`) and showed no store.
@Test func aComputedValueStoredToAnotherSlotIsAnAssignment() throws {
    #expect(try update([0xf84482c8, 0xab0802a8, 0x540002c6, 0xf9004ac8])
        == "mem64[x22 + 0x90] = (x21 + mem64[x22 + 0x48])")
    // ldr x8, [x22, #0x10]; ldr x9, [x22, #0x18]; adds x8, x8, x9; str x8, [x22, #0x40].
    #expect(try update([0xf9400ac8, 0xf9400ec9, addBoth, storeTotal])
        == "mem64[x22 + 0x40] = (mem64[x22 + 0x10] + mem64[x22 + 0x18])")
}

/// A register operand is named as the operation read it, so it must hold
/// that value where the statement is printed.
@Test func aRegisterOperandRewrittenBeforeTheStoreIsNotNamed() throws {
    // ldur x8, [x22, #0x48]; adds x8, x21, x8; mov x21, x0; str x8, [x22, #0x90].
    #expect(try update([0xf84482c8, 0xab0802a8, 0xaa0003f5, 0xf9004ac8]) == nil)
    // add x8, x8, #1; str x8, [x22, #0x40]: x8 at the store is the sum.
    #expect(try update([0x91000508, storeTotal]) == nil)
    // add x8, x1, x8 with x8 an argument: the same.
    #expect(try update([0x8b080028, storeTotal]) == nil)
}

@Test func aSpillOrAnUnprovenStoreToTheFrameStaysHidden() throws {
    // mov x8, x0; str x8, [x22, #0x40]: a spill.
    #expect(try update([0xaa0003e8, storeTotal]) == nil)
    // str x0, [x22, #0x40]: a spill of an argument.
    #expect(try update([0xf90022c0]) == nil)
    // A call between the load of the slot and the add.
    #expect(try update([loadTotal, call, loadValue, addBoth, storeTotal]) == nil)
    // Another store between them: str x9, [x22, #0x10].
    #expect(try update([loadTotal, 0xf9000ac9, addBoth, storeTotal]) == nil)
    // Another branch enters at the add.
    #expect(try update([loadTotal, loadValue, addBoth, storeTotal], entered: [0x1008]) == nil)
    // Another branch enters at the store.
    #expect(try update([loadTotal, loadValue, addBoth, storeTotal], entered: [0x100c]) == nil)
    // The address of a slot kept in another: add x8, x22, #0x90; str x8, [x22, #0x38].
    #expect(try update([0x910242c8, 0xf9001ec8]) == nil)
    // The same code through x21: ldr x8, [x21, #0x40]; …; str x8, [x21, #0x40].
    #expect(try update([0xf94022a8, loadValue, addBoth, 0xf90022a8]) == nil)
    // An unconditional branch between the loads: b +4.
    #expect(try update([loadTotal, 0x14000001, loadValue, addBoth, storeTotal]) == nil)
    // A shifted operand: add x8, x8, x9, lsl #3.
    #expect(try update([loadTotal, loadValue, 0x8b090d08, storeTotal]) == nil)
}

@Test func aRunningTotalInTheAsyncFrameIsShownIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncSum.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let sum = functions.filter { $0.displayName.contains("AsyncSum.sumStream(") }
    let lines = sum.flatMap { $0.renderStructured().components(separatedBy: "\n") }.map { $0.trimmingCharacters(in: .whitespaces) }
    // `var t = 0` in the first resume funclet, then `t += v` in the third.
    #expect(lines.filter { $0.hasPrefix("mem64[x22") } == [
        "mem64[x22 + 0x40] = 0",
        "mem64[x22 + 0x40] = (mem64[x22 + 0x40] + mem64[x22 + 0x10])",
    ], "\(lines)")
    // `keep` only spills its argument across the await.
    let keep = functions.filter { $0.displayName.contains("AsyncSum.keep(") }
    try #require(!keep.isEmpty)
    #expect(keep.allSatisfy { !$0.renderStructured().contains("mem64[x22") })
}

/// x22 is the async context only where the tracer proves it. `x22_total`
/// in x22update.s is the same instructions in a synchronous function,
/// with an argument in x22: the store goes through that argument.
@Test func theSameStoreThroughAnOrdinaryX22IsNoFrameUpdateIfPresent() async throws {
    let path = "Fixtures/Sample/libX22Update.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let total = try #require(functions.first { $0.symbol == "_x22_total" }).renderStructured()
    #expect(total.contains("mem64[arg0 + 0x40] = ") && !total.contains("mem64[x22"), "\(total)")
}

/// A constant stored to a frame slot is the code's own write, never a
/// spill: asyncsum.swift's `var t = 0` is `str xzr, [x22, #0x40]`.
@Test func aConstantStoredToAFrameSlotIsShown() throws {
    let engine = try #require(CapstoneEngine())
    func initialization(_ word: UInt32, values: [AbstractValue] = [.immediate(0)]) throws -> String? {
        let data = Data((0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) })
        let decoded = try #require(engine.disassemble(data, address: 0x1000).first)
        let insn = Instruction(address: decoded.address, text: decoded.text, controlFlow: decoded.controlFlow,
                               branchTarget: decoded.branchTarget, detail: decoded.detail)
        return Disassembler.asyncFrameInitialization(insn, values: values)
    }
    let storeZero: UInt32 = 0xf90022df   // str xzr, [x22, #0x40]
    #expect(try initialization(storeZero) == "mem64[x22 + 0x40] = 0")
    // str x8, [x22, #0x40], x8 proven 5.
    #expect(try initialization(0xf90022c8, values: [.immediate(5)]) == "mem64[x22 + 0x40] = 5")
    // A value that is not a constant.
    #expect(try initialization(0xf90022c8, values: [.argument(0)]) == nil)
    // A 32-bit store: str wzr, [x22, #0x40].
    #expect(try initialization(0xb90042df) == nil)
    // Another base register: str xzr, [x21, #0x40].
    #expect(try initialization(0xf90022bf) == nil)
}

/// At -Osize the await goes through outlined fragments and the chain is
/// not recovered past the first resume, so the funclet that updates the
/// total is not in the chain that holds `var t = 0`. The store is shown
/// all the same.
@Test func theInitialValueIsShownWhereTheChainIsNotRecoveredIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncSum.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.filter { $0.displayName.contains("sumStream") }.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("    mem64[x22 + 0x40] = 0"), "\(text)")
}

/// -Onone zeroes a variable's slot and stores the value over it at once:
/// `str xzr, [x22, #0x18]; str x0, [x22, #0x18]`. The second store is a
/// spill and is not printed, so the zero is not printed either.
@Test func aConstantTheNextStoreReplacesIsNotWhatTheSlotHolds() throws {
    let engine = try #require(CapstoneEngine())
    func overwritten(_ words: [UInt32], entered: Set<UInt64> = []) throws -> Bool {
        let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let instructions = engine.disassemble(data, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
        try #require(instructions.count == words.count)
        return Disassembler.asyncFrameStoreIsOverwritten(storeAt: 0, in: instructions, branchTargets: entered)
    }
    let zero: UInt32 = 0xf9000edf        // str xzr, [x22, #0x18]
    let again: UInt32 = 0xf9000ec0       // str x0, [x22, #0x18]
    #expect(try overwritten([zero, again]))
    // Other slots of the frame are read and written in between:
    // add x8, x22, #0x18; ldr x9, [x22, #0x20]; str x0, [x22, #0x20].
    #expect(try overwritten([zero, 0x910062c8, 0xf94012c9, 0xf90012c0, again]))
    // A store of another width to the frame: strb wzr, [x22, #0x28].
    #expect(try overwritten([zero, 0x3900a2df, again]))
    // A narrow load of the slot: ldrb w9, [x22, #0x18].
    #expect(try !overwritten([zero, 0x394062c9, again]))
    #expect(try !overwritten([zero]))
    // The slot is read first: ldr x9, [x22, #0x18].
    #expect(try !overwritten([zero, 0xf9400ec9, again]))
    // Part of it is read first: ldur x9, [x22, #0x1c].
    #expect(try !overwritten([zero, 0xf841c2c9, again]))
    // A call in between may read it.
    #expect(try !overwritten([zero, 0x94000010, again]))
    // Something else enters at the second store.
    #expect(try !overwritten([zero, again], entered: [0x1004]))
    // A store through another register may be read back: str x0, [x8].
    #expect(try !overwritten([zero, 0xf9000100, again]))
    // x22 is another frame below `mov x22, x8` and `ldr x22, [x22, #0x10]`.
    #expect(try !overwritten([zero, 0xaa0803f6, again]))
    #expect(try !overwritten([zero, 0xf9400ad6, again]))
}

/// awaitedpair.swift at -Onone: `second` zeroes the slot of its argument's
/// copy and stores the argument over it. No line says the slot is zero.
@Test func aZeroedSlotTheArgumentReplacesIsNotShownIfPresent() async throws {
    let path = "Fixtures/Sample/libAwaitedPair.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let second = functions.filter { $0.displayName.contains("AwaitedPair.second(") }.map { $0.renderStructured() }
    try #require(!second.isEmpty)
    #expect(!second.joined(separator: "\n").contains("mem64[x22"))
}
