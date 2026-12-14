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
    // The outlined `exit(2)` is a body of the image that never returns.
    #expect(callees == ["_exit", "abort", "noreturn_three.cold.1"], "\(callees)")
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

/// c-noreturn-falls-through, part 2: a function of the image whose body
/// never returns. clang outlines `puts(…); abort()` into `.cold.N` and
/// lays the two `bl`s side by side, so `noreturn_cold` rendered
/// `noreturn_cold.cold.2()` running into `loc_…: noreturn_cold.cold.1()`.
private func expectColdCallsEnd(_ functions: [DisassembledFunction], _ entry: String) throws {
    let lines = try structuredLines(functions, "_noreturn_cold")
    for call in ["noreturn_cold.cold.1()", "noreturn_cold.cold.2()"] {
        let at = try #require(lines.firstIndex(of: call), "\(entry): \(lines)")
        #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(entry): \(lines)")
    }
    #expect(!lines.contains { $0.hasPrefix("goto ") || $0.hasPrefix("loc_") }, "\(entry): \(lines)")
}

@Test func nothingFollowsACallToABodyThatNeverReturnsIfPresent() async throws {
    let path = "Fixtures/Sample/libCNoReturn.dylib"
    guard let whole = try await cNoReturnFunctions("libCNoReturn") else { return }
    try expectColdCallsEnd(whole, "whole image")
    // The three prepasses each compute the proof: the array path above,
    // a filtered run, and the streamed one.
    let filtered = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "noreturn_cold")
    }
    try expectColdCallsEnd(filtered, "filtered")
    let streamed = try await withStableDependencies {
        try await Disassembler().disassembleStreaming(machO: try BinaryLoader.load(path: path), transform: { $0 })
    }
    try expectColdCallsEnd(streamed, "streamed")
    // The proof runs through two levels: the outline of an outline's
    // caller. `noreturn_three.cold.1` is `exit(2)`.
    let three = try structuredLines(whole, "_noreturn_three")
    let outlined = try #require(three.firstIndex(of: "noreturn_three.cold.1()"), "\(three)")
    #expect(three[outlined + 1] == ControlFlowStructure.noFallThrough, "\(three)")
}

/// The outlines of the library whose `abort` returns come back, so a call
/// to one keeps its edge.
@Test func aBodyEndingInALibrarysOwnAbortReturnsIfPresent() async throws {
    guard let functions = try await cNoReturnFunctions("libCNoReturnShadow") else { return }
    let lines = try structuredLines(functions, "_noreturn_cold")
    let at = try #require(lines.firstIndex { $0.hasPrefix("noreturn_cold.cold.2(") }, "\(lines)")
    #expect(lines[at + 1].hasPrefix("loc_"), "\(lines)")
}

/// Two bodies that only branch to each other prove nothing about either
/// (cnoreturnbody.s), and a call the compiler's own trap follows already
/// ends at the trap.
@Test func aCycleAndATrappedCallKeepTheirShapeIfPresent() async throws {
    guard let functions = try await cNoReturnFunctions("libCNoReturn") else { return }
    for name in ["_noreturn_spin", "_noreturn_trapped"] {
        let function = try #require(functions.first { $0.displayName == name })
        #expect(!function.instructions.contains { $0.facts.neverReturns }, "\(name)")
    }
    let spin = try structuredLines(functions, "_noreturn_spin")
    #expect(!spin.contains(ControlFlowStructure.noFallThrough), "\(spin)")
    let trapped = try structuredLines(functions, "_noreturn_trapped")
    let die = try #require(trapped.firstIndex(of: "noreturn_die()"), "\(trapped)")
    #expect(trapped[die + 1] == "trap()", "\(trapped)")
}

/// What `terminalTargets` reads from a body: nil when it may return.
@Test func terminalTargetsOfABody() throws {
    func targets(_ words: [UInt32]) throws -> [UInt64]? {
        let engine = try #require(CapstoneEngine())
        let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let decoded = engine.disassemble(data, address: 0x1000)
        try #require(decoded.count == words.count)
        return CalleeRegisterSummary.terminalTargets(of: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        })
    }
    let nop: UInt32 = 0xd503201f, ret: UInt32 = 0xd65f03c0, brk: UInt32 = 0xd4200020
    let blPlus0x100: UInt32 = 0x94000040, bPlus0x100: UInt32 = 0x14000040, brX8: UInt32 = 0xd61f0100
    let cbzPlus0x200: UInt32 = 0xb4001000, blrX8: UInt32 = 0xd63f0100, bSelf: UInt32 = 0x14000000
    // Ends on a call: the call's target.
    #expect(try targets([nop, blPlus0x100]) == [0x1104])
    // A call in the middle is taken to come back; the tail branch leaves.
    #expect(try targets([blPlus0x100, bPlus0x100]) == [0x1104])
    // A conditional branch out of the body is a way out too.
    #expect(try targets([cbzPlus0x200, blPlus0x100]) == [0x1200, 0x1104])
    // Only a trap, or only a loop: no way out at all.
    #expect(try targets([nop, brk]) == [])
    #expect(try targets([bSelf]) == [])
    // A return, an indirect branch, an indirect last call, or an end that
    // runs on: it may return.
    #expect(try targets([blPlus0x100, ret]) == nil)
    #expect(try targets([ret, blPlus0x100]) == nil)
    // The frame's save of x30 is no use of it; storing it anywhere else,
    // or copying it, may hand the caller's resume address away.
    let saveFrame: UInt32 = 0xa9bf7bfd, strLRToX28: UInt32 = 0xf900239e, movX3LR: UInt32 = 0xaa1e03e3
    #expect(try targets([saveFrame, blPlus0x100]) == [0x1104])
    #expect(try targets([strLRToX28, blPlus0x100]) == nil)
    #expect(try targets([movX3LR, blPlus0x100]) == nil)
    #expect(try targets([brX8, blPlus0x100]) == nil)
    #expect(try targets([nop, blrX8]) == nil)
    #expect(try targets([blPlus0x100, nop]) == nil)
    #expect(try targets([]) == nil)
}

/// The proof of a body waits on a later body's (`noreturn_chain`), and
/// the prepass behind `analyzeEachFunction` computes it too.
@Test func theProofClosesOverLaterBodiesIfPresent() async throws {
    let path = "Fixtures/Sample/libCNoReturn.dylib"
    guard let functions = try await cNoReturnFunctions("libCNoReturn") else { return }
    let lines = try structuredLines(functions, "_noreturn_chain")
    let at = try #require(lines.firstIndex(of: "noreturn_chain_a()"), "\(lines)")
    #expect(lines[at + 1] == ControlFlowStructure.noFallThrough, "\(lines)")
    let each = try await withStableDependencies {
        await Disassembler().analyzeEachFunction(
            at: Set(functions.map(\.startAddress)), in: try BinaryLoader.load(path: path), transform: { $0 })
    }
    try expectColdCallsEnd(Array(each.values), "analyzeEachFunction")
}

/// The summary's rebuilds keep how a body leaves.
@Test func summaryRebuildsKeepTerminalTargets() throws {
    let engine = try #require(CapstoneEngine())
    func body(_ words: [UInt32], at start: UInt64) -> DisassembledFunction {
        let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        return DisassembledFunction(
            symbol: "sub_\(String(start, radix: 16))", demangledName: nil, startAddress: start,
            instructions: engine.disassemble(data, address: start).map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                            branchTarget: $0.branchTarget, detail: $0.detail)
            }, source: .address)
    }
    let isFunction = { (address: UInt64) in [UInt64(0x1000), 0x2000].contains(address) }
    // 0x1000: nop; bl 0x2000.  0x2000: add x1, x0, #9; bl 0x2104.
    let caller = try #require(CalleeRegisterSummary.of(body([0xd503201f, 0x940003ff], at: 0x1000), isFunction: isFunction))
    let callee = try #require(CalleeRegisterSummary.of(body([0x91002401, 0x94000040], at: 0x2000), isFunction: isFunction))
    #expect(caller.terminalTargets == [0x2000] && callee.terminalTargets == [0x2104])
    #expect(caller.claimingNothing().terminalTargets == [0x2000])
    var summaries: [UInt64: CalleeRegisterSummary] = [0x1000: caller, 0x2000: callee]
    CalleeRegisterSummary.closeOverReads(&summaries)
    // The caller's reads were rebuilt from the callee's.
    #expect(summaries[0x1000]?.argumentReads != caller.argumentReads)
    #expect(summaries[0x1000]?.terminalTargets == [0x2000])
    CalleeRegisterSummary.closeOverCalls(&summaries, recompute: { _, _, _, _ in nil })
    #expect(summaries[0x1000] != caller.claimingNothing())
    #expect(summaries[0x1000]?.terminalTargets == [0x2000] && summaries[0x2000]?.terminalTargets == [0x2104])
}

/// Every name is one the SDK declares `__dead2`, and the unwinding
/// entries, which continue at a landing pad, are not among them.
@Test func theCNoReturnSetLeavesUnwindingEntriesOut() {
    for name in ["objc_exception_throw", "objc_exception_rethrow", "__cxa_throw", "__cxa_rethrow", "_Unwind_Resume"] {
        #expect(!SDKCNeverReturns.names.contains(name))
    }
    #expect(SDKCNeverReturns.names.isSuperset(of: ["abort", "exit", "_exit", "__assert_rtn", "__stack_chk_fail"]))
}
