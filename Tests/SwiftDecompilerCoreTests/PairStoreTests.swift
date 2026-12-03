import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A pair store writes two words at once, from values read before it.
/// Printed as two assignments in order, a second value that names the
/// first target read the new contents. pairswap.swift's `swapF` (`let t =
/// x.a; x.a = x.b; x.b = t`) is `ldr x20, [x19, #0x10]; ldr x8, [x19,
/// #0x18]; stp x8, x20, [x19, #0x10]`, and read `arg0.a = arg0.b; arg0.b
/// = arg0.a`: no swap.

@Test func aPairStoreThatReadsItsFirstTargetIsOneAssignment() {
    #expect(Disassembler.joinedAssignments([("arg0.a", "arg0.b"), ("arg0.b", "arg0.a")])
        == "(arg0.a, arg0.b) = (arg0.b, arg0.a)")
    #expect(Disassembler.joinedAssignments([("mem64[x19 + 0x10]", "x8"), ("mem64[x19 + 0x18]", "(mem64[x19 + 0x10] + 1)")])
        == "(mem64[x19 + 0x10], mem64[x19 + 0x18]) = (x8, (mem64[x19 + 0x10] + 1))")
}

@Test func anIndependentPairStoreStaysTwoAssignments() {
    #expect(Disassembler.joinedAssignments([("arg0.a", "arg1"), ("arg0.b", "(arg1 + 1)")])
        == "arg0.a = arg1; arg0.b = (arg1 + 1)")
    // The first value names the second target: in order, that reads the
    // old contents, as the store does.
    #expect(Disassembler.joinedAssignments([("arg0.a", "arg0.b"), ("arg0.b", "0")]) == "arg0.a = arg0.b; arg0.b = 0")
    #expect(Disassembler.joinedAssignments([("arg0.a", "0")]) == "arg0.a = 0")
}

@Test func aSwapThroughOnePairStoreReadsAsASwapIfPresent() async throws {
    let path = "Fixtures/Sample/libPairSwap.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ prefix: String) throws -> [String] {
        try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix)").renderStructured()
            .components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try body("PairSwap.swapF(") == ["(arg0.a, arg0.b) = (arg0.b, arg0.a)"])
    #expect(try body("PairSwap.setBoth(") == ["arg0.a = arg1", "arg0.b = (arg1 + 1)"])
}
