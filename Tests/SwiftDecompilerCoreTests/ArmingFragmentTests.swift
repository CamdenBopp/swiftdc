import Foundation
import Testing
@testable import SwiftDecompilerCore

/// At -Osize the outliner can move a caller's `mov x21, #0` into a
/// fragment with the tail call it arms: `OUTLINED_FUNCTION_3` in
/// libCallError.size is `mov x19, x0; mov x21, #0; b providerOne`. A
/// fragment that touched x21 was never inlined, so the tracer saw a call
/// to a body that writes x21 and held nothing for the register after it.

private func decoded(_ word: UInt32) throws -> Instruction {
    let engine = try #require(CapstoneEngine())
    let data = Data((0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) })
    let item = try #require(engine.disassemble(data, address: 0x1000).first)
    return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                       branchTarget: item.branchTarget, detail: item.detail)
}

/// Only a zeroing move of x21 arms it. A copy, a load, a zeroing of
/// another register and a non-zero constant do not.
@Test func onlyAZeroingMoveArmsTheErrorRegister() throws {
    #expect(OutlinedFragment.armsErrorRegister(try decoded(0xd2800015)))    // mov x21, #0
    #expect(OutlinedFragment.armsErrorRegister(try decoded(0xaa1f03f5)))    // mov x21, xzr
    #expect(!OutlinedFragment.armsErrorRegister(try decoded(0xaa0003f5)))   // mov x21, x0
    #expect(!OutlinedFragment.armsErrorRegister(try decoded(0xf94003f5)))   // ldr x21, [sp]
    #expect(!OutlinedFragment.armsErrorRegister(try decoded(0xd2800014)))   // mov x20, #0
    #expect(!OutlinedFragment.armsErrorRegister(try decoded(0xd2800035)))   // mov x21, #1
    #expect(!OutlinedFragment.armsErrorRegister(try decoded(0xf10002bf)))   // cmp x21, #0
}

/// `both` calls two throwing providers and catches each. The first call
/// is reached through the arming fragment: it reads as the call it is,
/// and its catch names that call's error.
@Test func aCallArmedInAnOutlinedFragmentIsCheckedByProofIfPresent() async throws {
    let path = "Fixtures/Sample/libCallError.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let both = try #require(functions.first { $0.displayName.hasPrefix("CallError.both(") })
    let lines = both.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(lines.contains("CallErrorKit.providerOne(arg0)"), "\(lines)")
    #expect(lines.contains("if (error1 != nil) {") && lines.contains("if (error2 != nil) {"), "\(lines)")
    #expect(!lines.contains { $0.contains("x21") }, "\(lines)")
}
