import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A store whose value or base is a call's result that no `let` binds is
/// printed with the register that holds it. Beside a call statement, x0
/// reads as that call's result. -Onone reloads an earlier result from its
/// spill after another call:
///
///     bl swift_coroFrameAlloc … bl swift_unownedRetainStrong
///     ldr x0, [sp, #0x10]; str x8, [x0, #0x18]
///
/// rendered `swift_unownedRetainStrong(self.back)` then
/// `mem64[x0 + 0x18] = x8`: the frame, named as the retain's result.
@Test func aResultRegisterIsNotNamedBesideAnotherCallIfPresent() async throws {
    let path = "Fixtures/Sample/libF6Classes.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "F6.Owner.back.modify")
    }
    let text = try #require(functions.first { $0.displayName.hasPrefix("F6.Owner.back.modify") }).renderStructured()
    // The frame is bound now (a store goes through it), so the store
    // names it: it printed `mem64[? + 0x18] = x8` while it had no name.
    #expect(text.contains("    let r0 = swift_coroFrameAlloc(40, 0xb54b)\n"), Comment(rawValue: text))
    #expect(text.contains("    swift_unownedRetainStrong(self.back)\n    mem64[r0 + 0x18] = x8\n"), Comment(rawValue: text))
    #expect(!text.contains("mem64[x0 + 0x18]"), Comment(rawValue: text))
}

/// Directly under the call that produced it, the register is that call's
/// result and keeps its name: `swift_allocObject(…)` then
/// `mem64[x0 + 0x10] = arg1`.
@Test func aResultRegisterKeepsItsNameUnderItsOwnCallIfPresent() async throws {
    let path = "Fixtures/Sample/libF6Classes.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "F6.make(")
    }
    let text = try #require(functions.first { $0.displayName.hasPrefix("F6.make(") }).renderStructured()
    #expect(text.contains("swift_allocObject(type metadata accessor for F6.Leaf(), 44, 7)\n"), Comment(rawValue: text))
    #expect(text.contains("mem64[x0 + 0x10] = arg1"), Comment(rawValue: text))
    #expect(!text.contains("mem64[? +"), Comment(rawValue: text))
    // A register no call returns in names no call: x20, a copy of the
    // bound result, is never declined whatever call is above it.
    let widths = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "F6.widthsWrite(")
    }
    let write = try #require(widths.first { $0.displayName.hasPrefix("F6.widthsWrite(") }).renderStructured()
    #expect(write.contains("    mem8[r0 + 0x10] = "), Comment(rawValue: write))
}

/// The nearest call above an instruction in its block.
@Test func theNearestCallStopsAtTheBlock() throws {
    // bl; bl; ldr x0, [sp, #0x10]; str x8, [x0, #0x18]
    let words: [UInt32] = [0x9400_0010, 0x9400_0010, 0xF940_0BE0, 0xF900_0C08]
    let data = words.withUnsafeBufferPointer { Data(buffer: $0) }
    let engine = try #require(CapstoneEngine())
    let instructions = engine.disassemble(data, address: 0x1000).map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                    branchTarget: item.branchTarget, detail: item.detail, callee: .kept(nil))
    }
    #expect(instructions.count == 4 && instructions[0].controlFlow == .call && instructions[1].controlFlow == .call)
    func nearest(_ blocks: Set<UInt64> = [], before index: Int = 3) -> UInt64? {
        Disassembler.nearestCall(before: index, in: instructions, blockStarts: blocks)
    }
    #expect(nearest() == 0x1004)
    #expect(nearest(before: 1) == 0x1000)
    #expect(nearest(before: 0) == nil)
    // A block that starts at the store or at the load hides what is
    // above it; one that starts at the call holds it.
    #expect(nearest([0x100c]) == nil)
    #expect(nearest([0x1008]) == nil)
    #expect(nearest([0x1004]) == 0x1004)
    // A branch between the call and the store ends the search even where
    // no block start is recorded: bl; b; ldr; str.
    let branched = engine.disassemble(Data([0x9400_0010, 0x1400_0001, 0xF940_0BE0, 0xF900_0C08].flatMap { (word: UInt32) in
        (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) }
    }), address: 0x1000).map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                    branchTarget: item.branchTarget, detail: item.detail, callee: .kept(nil))
    }
    #expect(branched.count == 4)
    #expect(Disassembler.nearestCall(before: 3, in: branched, blockStarts: []) == nil)
    // Only x0 to x7 and v0 to v7 name a call's result.
    for name in ["x0", "w7", "d0", "q7", "s3"] { #expect(Disassembler.isResultRegister(name)) }
    for name in ["x8", "x19", "d8", "sp", "xzr", ""] { #expect(!Disassembler.isResultRegister(name)) }
}
