import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A tail call ends a function with whatever its callee leaves in x0.
/// tailresult.c's `tr_pick` is `return tr_ext(9)` on every path, with no
/// signature in the image: `tr_ext(…)` then a bare `return` read as
/// returning nothing.

private func lines(_ path: String, _ name: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name || $0.displayName.hasPrefix(name + "(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test func aTailCallOfAnUndeclaredCalleeDoesNotReturnNothingIfPresent() async throws {
    guard let pick = try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_pick") else { return }
    let calls = pick.indices.filter { pick[$0] == "tr_ext(…)" }
    #expect(calls.count == 2, "\(pick)")
    for call in calls { #expect(pick[call + 1] == ControlFlowStructure.tailCallReturn, "\(pick)") }
    #expect(!pick.contains("return"), "\(pick)")
    #expect(ControlFlowStructure.tailCallReturn == "return // x0 = ?")
    // A tail call of a declared callee keeps the plain return: `free`
    // returns nothing.
    let drop = try #require(try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_drop"))
    let free = try #require(drop.firstIndex { $0.hasPrefix("free(") }, "\(drop)")
    #expect(drop[free + 1] == "return", "\(drop)")
    // An ordinary `ret` after a call keeps what x0 holds.
    let note = try #require(try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_note"))
    #expect(note.contains("return // x0 = 7"), "\(note)")
}

/// A function whose signature returns `()` returns nothing, whatever its
/// callee leaves in x0.
@Test func aTailCallInAFunctionWithASignatureKeepsItsReturnIfPresent() async throws {
    guard let relay = try await lines("Fixtures/Sample/libTailResultSwift.O.dylib", "TailResultSwift.relayNothing") else { return }
    for callee in ["tr_void(…)", "tr_other(…)"] {
        let call = try #require(relay.firstIndex(of: callee), "\(relay)")
        #expect(relay[call + 1] == "return", "\(relay)")
    }
    #expect(!relay.contains(ControlFlowStructure.tailCallReturn), "\(relay)")
}

/// A tail call the view hides has no line for the exit to follow:
/// `destroy value witness for LocalTypes.Holder` ends one path in a
/// hidden runtime helper.
@Test func aHiddenTailCallKeepsItsReturnIfPresent() async throws {
    guard let destroy = try await lines("Fixtures/Sample/libLocalTypes.dylib", "destroy value witness for LocalTypes.Holder") else { return }
    #expect(destroy.contains("return") && !destroy.contains(ControlFlowStructure.tailCallReturn), "\(destroy)")
}

/// `tr_length` is `return strlen(p)` on one path: the header declares a
/// result, so the exit does not return nothing.
@Test func aTailCallOfADeclaredValueDoesNotReturnNothingIfPresent() async throws {
    guard let length = try await lines("Fixtures/Sample/libTailResult.dylib", "_tr_length") else { return }
    let call = try #require(length.firstIndex { $0.hasPrefix("strlen(") }, "\(length)")
    #expect(length[call + 1] == ControlFlowStructure.tailCallReturn, "\(length)")
}

@Test func aTailCallMayReturnAValueUnlessSomethingSaysNot() {
    // Declared nowhere.
    #expect(ControlFlowStructure.resultMayBeAValue("tr_ext"))
    #expect(ControlFlowStructure.resultMayBeAValue("__swift_getEnumTagSinglePayload"))
    // An SDK prototype with a result, and one without.
    for name in ["strlen", "malloc", "getpid", "open", "fopen", "memcpy"] {
        #expect(ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
    for name in ["free", "abort", "exit", "qsort", "bzero"] {
        #expect(!ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
    // A known arity with no SDK prototype is a contract of its own, as
    // are a runtime entry point, an outlined helper, an unnamed function
    // and a Swift function.
    for name in ["__chkstk_darwin", "__stack_chk_fail", "swift_release", "swift_retain", "objc_release",
                 "OUTLINED_FUNCTION_3", "sub_1000", "M.f() -> ()"] {
        #expect(!ControlFlowStructure.resultMayBeAValue(name), "\(name)")
    }
}
