import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint E12-b. The compiler puts no trap after a call to a function
/// declared never to return, so the block laid out next is another
/// branch's. Read as the call's continuation, `terminalcall.s` rendered
/// `swift_errorInMain(arg0); goto loc_…` into `terminal_mark(2); return`,
/// and a result of 7 for the aborting path. A call proved to be one of
/// the runtime's no-return entry points (`SwiftRuntimeSignatures
/// .neverReturns`, bound to the runtime) has no successor now.
private func terminalCallFunctions(_ library: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(library).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler().disassemble(path: path) }
}

private func body(_ functions: [DisassembledFunction], _ name: String, structured: Bool = true) throws -> [String] {
    let function = try #require(functions.first { $0.displayName == name })
    let text = structured ? function.renderStructured() : function.renderPseudo()
    return text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

@Test func nothingFollowsARuntimeCallThatNeverReturnsIfPresent() async throws {
    guard let functions = try await terminalCallFunctions("libTerminalCall") else { return }
    // A direct call, and one through the pointer its import slot holds.
    for (name, call) in [("_terminal_direct", "swift_errorInMain(arg0)"),
                         ("_terminal_through_slot", "swift_deletedMethodError()")] {
        let lines = try body(functions, name)
        let at = try #require(lines.firstIndex(of: call), "\(lines)")
        #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(lines)")
        #expect(!lines.contains { $0.hasPrefix("goto ") || $0.hasPrefix("loc_") }, "\(lines)")
        // The other two paths keep their own statements.
        #expect(lines.filter { $0 == "terminal_mark(2)" }.count == 1, "\(lines)")
        #expect(lines.filter { $0 == "terminal_mark(1)" }.count == 1, "\(lines)")
        let call = try #require(functions.first { $0.displayName == name }?.instructions.first { $0.facts.neverReturns })
        #expect(call.controlFlow == .call)
    }
    // The block after the call sets x0 to 7: not the aborting path's exit.
    let value = try body(functions, "_terminal_value")
    #expect(value == [
        "_terminal_value {", "if (arg0 == 5) {", "return // x0 = 7", "} else {", "if (arg0 != 0) {",
        "swift_errorInMain(arg0)", ControlFlowStructure.noFallThrough,
        "} else {", "return // x0 = 1", "}", "}", "}",
    ])
}

/// The graph itself: the call ends its block and has no edge out, where
/// the straight-line code after it would otherwise be the same block.
@Test func aCallThatNeverReturnsEndsItsBlockIfPresent() async throws {
    guard let functions = try await terminalCallFunctions("libTerminalCall") else { return }
    let straight = try #require(functions.first { $0.displayName == "_terminal_straight" })
    let cfg = FunctionCFG(straight)
    let call = try #require(straight.instructions.firstIndex { $0.facts.neverReturns })
    let block = cfg.blocks[cfg.blockOfInstruction[call]]
    #expect(block.range.upperBound == call + 1)
    #expect(block.successorIDs.isEmpty)
    #expect(cfg.blocks.count == 2)
    #expect(cfg.blocks[cfg.blockOfInstruction[call + 1]].predecessorIDs.isEmpty)
    // Both views say so where the listing would read on.
    for structured in [true, false] {
        let lines = try body(functions, "_terminal_straight", structured: structured)
        let at = try #require(lines.firstIndex(of: "swift_errorInMain(?)"), "\(lines)")
        #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(lines)")
    }
    // A trap after the call is the block's end, as it was.
    let trapped = try #require(functions.first { $0.displayName == "_terminal_trapped" })
    #expect(FunctionCFG(trapped).blocks.count == 1)
    for structured in [true, false] {
        #expect(try body(functions, "_terminal_trapped", structured: structured)
                == ["_terminal_trapped {", "swift_errorInMain(?)", "trap()", "}"])
    }
    // The flat view lists the next block after the call.
    let flat = try body(functions, "_terminal_through_slot", structured: false)
    #expect(flat == [
        "_terminal_through_slot {", "terminal_mark(1)", "return // x0 = 1",
        "swift_deletedMethodError()", ControlFlowStructure.noFallThrough,
        "terminal_mark(2)", "return // x0 = 2", "}",
    ])
}

/// What proves nothing: a runtime entry that returns nothing and returns,
/// a call through a register nothing names, and the no-return names bound
/// to a library whose functions return (`terminalcallkit.c`).
@Test func aCallThatMayReturnKeepsItsContinuationIfPresent() async throws {
    guard let functions = try await terminalCallFunctions("libTerminalCall") else { return }
    for (name, call) in [("_terminal_returning", "swift_deallocObject(arg0, 16, 7)"),
                         ("_terminal_unknown", "/* unresolved call")] {
        let lines = try body(functions, name)
        let at = try #require(lines.firstIndex { $0.hasPrefix(call) }, "\(lines)")
        #expect(lines[at + 1].hasPrefix("goto loc_"), "\(lines)")
        #expect(!lines.contains(ControlFlowStructure.noFallThrough), "\(lines)")
        #expect(try #require(functions.first { $0.displayName == name }).instructions.allSatisfy { !$0.facts.neverReturns })
    }
    guard let shadow = try await terminalCallFunctions("libTerminalCallShadow") else { return }
    for (name, callee) in [("_terminal_direct", "swift_errorInMain"), ("_terminal_through_slot", "swift_deletedMethodError"),
                           ("_terminal_value", "swift_errorInMain")] {
        let lines = try body(shadow, name)
        let at = try #require(lines.firstIndex { $0.hasPrefix("\(callee)(") }, "\(lines)")
        #expect(lines[at + 1].hasPrefix("goto loc_"), "\(lines)")
        #expect(!lines.contains(ControlFlowStructure.noFallThrough), "\(lines)")
        let flat = try body(shadow, name, structured: false)
        #expect(!flat.contains(ControlFlowStructure.noFallThrough), "\(flat)")
    }
    let straight = try #require(shadow.first { $0.displayName == "_terminal_straight" })
    #expect(FunctionCFG(straight).blocks.count == 1)
    #expect(try body(shadow, "_terminal_straight") == [
        "_terminal_straight {", "swift_errorInMain(…)", "terminal_mark(2)", "return // x0 = 2", "}",
    ])
}
