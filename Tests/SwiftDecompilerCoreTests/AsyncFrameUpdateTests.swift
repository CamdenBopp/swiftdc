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
    // Neither operand is the slot written: ldr x8, [x22, #0x10]; ldr x9, [x22, #0x18].
    #expect(try update([0xf9400ac8, 0xf9400ec9, addBoth, storeTotal]) == nil)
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

/// A constant stored to a frame slot that a funclet of the chain updates
/// is that variable's first value: asyncsum.swift's `var t = 0` is `str
/// xzr, [x22, #0x40]` in one funclet, and `t += v` updates the slot in
/// another. A constant stored to any other slot may be a spill.
@Test func aConstantStoredToAnUpdatedSlotIsItsInitialValue() throws {
    let engine = try #require(CapstoneEngine())
    func initialization(_ word: UInt32, values: [AbstractValue] = [.immediate(0)],
                        updated: Set<Int64> = [0x40]) throws -> String? {
        let data = Data((0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) })
        let decoded = try #require(engine.disassemble(data, address: 0x1000).first)
        let insn = Instruction(address: decoded.address, text: decoded.text, controlFlow: decoded.controlFlow,
                               branchTarget: decoded.branchTarget, detail: decoded.detail)
        return Disassembler.asyncFrameInitialization(insn, values: values, updatedSlots: updated)
    }
    let storeZero: UInt32 = 0xf90022df   // str xzr, [x22, #0x40]
    #expect(try initialization(storeZero) == "mem64[x22 + 0x40] = 0")
    // str x8, [x22, #0x40], x8 proven 5.
    #expect(try initialization(0xf90022c8, values: [.immediate(5)]) == "mem64[x22 + 0x40] = 5")
    // No funclet updates the slot.
    #expect(try initialization(storeZero, updated: [0x48]) == nil)
    #expect(try initialization(storeZero, updated: []) == nil)
    // A value that is not a constant.
    #expect(try initialization(0xf90022c8, values: [.argument(0)]) == nil)
    // A 32-bit store: str wzr, [x22, #0x40].
    #expect(try initialization(0xb90042df) == nil)
    // Another base register: str xzr, [x21, #0x40].
    #expect(try initialization(0xf90022bf) == nil)
}
