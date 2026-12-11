import Testing
import Foundation
@testable import SwiftDecompilerCore

/// c-noreturn-falls-through. clang puts no trap after a call to a C
/// function declared never to return, so the block laid out next is
/// another branch's. `noreturn_three` (cnoreturn.c, -O2) rendered
/// `_exit(3)` running into `loc_…: noreturn_three.cold.1()` and on into
/// `abort()`: three exits read as one path. A call proved to be the
/// system's own function of an `SDKCNeverReturns` name has no successor.
private func cNoReturnFunctions(_ library: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(library).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler().disassemble(path: path) }
}

private func structuredLines(_ functions: [DisassembledFunction], _ name: String) throws -> [String] {
    let function = try #require(functions.first { $0.displayName == name })
    return function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

@Test func nothingFollowsASystemCCallThatNeverReturnsIfPresent() async throws {
    guard let functions = try await cNoReturnFunctions("libCNoReturn") else { return }
    let lines = try structuredLines(functions, "_noreturn_three")
    // `_exit(3)` ends its arm: the outlined `exit(2)` laid out after it is
    // the x == 4 arm's.
    let at = try #require(lines.firstIndex(of: "_exit(3)"), "\(lines)")
    #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(lines)")
    #expect(lines.filter { $0 == "abort()" }.count == 1, "\(lines)")
    // Each of the three imports carries the fact, on a `bl`.
    for name in ["_noreturn_three", "_noreturn_direct", "_noreturn_direct.cold.1"] {
        let function = try #require(functions.first { $0.displayName == name })
        let proven = function.instructions.filter { $0.facts.neverReturns }
        #expect(!proven.isEmpty, "\(name)")
        #expect(proven.allSatisfy { $0.controlFlow == .call }, "\(name)")
    }
    let three = try #require(functions.first { $0.displayName == "_noreturn_three" })
    let callees = Set(three.instructions.filter { $0.facts.neverReturns }.compactMap(DisassembledFunction.calleeName(of:)))
    #expect(callees == ["_exit", "abort"], "\(callees)")
    // A call that returns keeps its edge.
    #expect(three.instructions.contains { DisassembledFunction.calleeName(of: $0) == "noreturn_g" && !$0.facts.neverReturns })
}

/// A call through the pointer its import slot holds (cnoreturnslot.s):
/// the x == 0 path's `noreturn_g` is not the abort's continuation.
@Test func nothingFollowsASystemCCallThroughItsSlotIfPresent() async throws {
    guard let functions = try await cNoReturnFunctions("libCNoReturn") else { return }
    let lines = try structuredLines(functions, "_noreturn_slot")
    let at = try #require(lines.firstIndex(of: "abort()"), "\(lines)")
    #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(lines)")
    #expect(lines.filter { $0.hasPrefix("noreturn_g(") }.count == 1, "\(lines)")
    let function = try #require(functions.first { $0.displayName == "_noreturn_slot" })
    let call = try #require(function.instructions.first { $0.facts.neverReturns })
    #expect(call.text.hasPrefix("blr"))
    // Against the library whose abort returns, the call falls through.
    guard let shadow = try await cNoReturnFunctions("libCNoReturnShadow") else { return }
    let kept = try structuredLines(shadow, "_noreturn_slot")
    let abort = try #require(kept.firstIndex { $0.hasPrefix("abort(") }, "\(kept)")
    #expect(kept[abort + 1] != ControlFlowStructure.noFallThrough, "\(kept)")
}

/// The same object linked against a library whose `abort`, `exit` and
/// `_exit` return: the spelling proves nothing, and every call keeps its
/// fall-through edge.
@Test func aLibrarysOwnAbortKeepsItsFallThroughIfPresent() async throws {
    guard let functions = try await cNoReturnFunctions("libCNoReturnShadow") else { return }
    for function in functions {
        #expect(!function.instructions.contains { $0.facts.neverReturns }, "\(function.displayName)")
    }
    let lines = try structuredLines(functions, "_noreturn_three")
    let at = try #require(lines.firstIndex { $0.hasPrefix("_exit(") }, "\(lines)")
    #expect(lines[at + 1].hasPrefix("loc_"), "\(lines)")
}

/// Every name is one the SDK declares `__dead2`, and the unwinding
/// entries, which continue at a landing pad, are not among them.
@Test func theCNoReturnSetLeavesUnwindingEntriesOut() {
    for name in ["objc_exception_throw", "objc_exception_rethrow", "__cxa_throw", "__cxa_rethrow", "_Unwind_Resume"] {
        #expect(!SDKCNeverReturns.names.contains(name))
    }
    #expect(SDKCNeverReturns.names.isSuperset(of: ["abort", "exit", "_exit", "__assert_rtn", "__stack_chk_fail"]))
}
