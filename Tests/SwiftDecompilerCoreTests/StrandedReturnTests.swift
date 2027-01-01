import Foundation
import Testing
@testable import SwiftDecompilerCore

private func structured(_ words: [UInt32], symbol: String, demangled: String? = nil, jump: String? = nil, flat: Bool = false) throws -> String {
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    let function = DisassembledFunction(symbol: symbol, demangledName: demangled, startAddress: 0x1000,
        instructions: decoded.map {
            // What enrichment records for a `br` through a register.
            var facts = Instruction.Facts()
            if $0.controlFlow == .branch, $0.branchTarget == nil { facts.indirectJumpTarget = jump }
            return Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                               branchTarget: $0.branchTarget, detail: $0.detail, facts: facts)
        }, source: .symbol)
    return flat ? function.renderPseudo() : function.renderStructured()
}

/// A computed goto's exit is reached only through `br x8`, a jump to a
/// place not proven, so no edge enters its block. `cgRun` printed its
/// handlers and the jump and no return at all (comparison corpus, switch
/// csw -O0 `interp`, scored wrong on 2026-12-30). Nothing traced the block
/// either: x0 at its `ret` is not known, and at -O1 it is the running
/// total.
@Test func aReturnOnlyAnUnprovenJumpReachesIsPrintedIfPresent() async throws {
    for level in ["O0", "O1"] {
        let path = "Fixtures/Sample/libComputedGoto.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let run = try #require(functions.first { $0.symbol == "_cgRun" }).renderStructured()
        #expect(run.contains("indirect_jump(?)"), Comment(rawValue: run))
        #expect(run.contains("    return // x0 = ?\n"), Comment(rawValue: run))
        #expect(!run.contains("    return\n"), Comment(rawValue: run))
        // The trap no edge enters is not printed: only returns are.
        #expect(!run.contains("trap()"), Comment(rawValue: run))
    }
    // -O1: the exit is one `ret`, under its own label, once.
    let path = "Fixtures/Sample/libComputedGoto.O1.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let run = try #require(functions.first { $0.symbol == "_cgRun" }).renderStructured()
    #expect(run.hasSuffix(":\n    return // x0 = ?\n}") && run.components(separatedBy: "return").count == 2, Comment(rawValue: run))
    // A return its branch reaches, beside such a jump, prints where it is
    // reached and nowhere else, and x0 there is the argument untouched.
    let hook = try #require(functions.first { $0.symbol == "_cgHook" }).renderStructured()
    #expect(hook.contains("indirect_jump(?)"), Comment(rawValue: hook))
    #expect(hook.components(separatedBy: "return").count == 2, Comment(rawValue: hook))
    #expect(hook.contains("        return\n") && !hook.contains("loc_"), Comment(rawValue: hook))
}

/// With no jump to a place not proven, a return no edge enters is dead
/// code: `b done; ret; done: ret`.
@Test func aReturnNothingReachesStaysUnprintedWithoutAnUnprovenJump() throws {
    let text = try structured([0x14000002, 0xd65f03c0, 0xd65f03c0], symbol: "_dead")
    #expect(!text.contains("loc_1004"), Comment(rawValue: text))
    #expect(text.components(separatedBy: "return").count == 2, Comment(rawValue: text))
}

/// A detached block's `ret` in a function whose signature returns `()`
/// returns nothing, traced or not: `b done; bl ext; ret; done: ret`.
@Test func anUnreachedReturnOfAVoidSwiftFunctionStaysBare() throws {
    let words: [UInt32] = [0x14000003, 0x94000400, 0xd65f03c0, 0xd65f03c0]
    let swift = try structured(words, symbol: "$s1M1fyyF", demangled: "M.f() -> ()")
    #expect(!swift.contains("x0 = ?"), Comment(rawValue: swift))
    #expect(swift.contains("loc_1004"), Comment(rawValue: swift))
}

/// A jump through a register whose target is proven (a tail call through
/// a pointer argument) reaches nothing in this function: `br x2; ret`.
/// With the target not proven the same `ret` is printed.
@Test func aProvenJumpStrandsNoReturn() throws {
    let words: [UInt32] = [0xd61f0040, 0xd65f03c0]
    let proven = try structured(words, symbol: "_tail", jump: "arg0")
    #expect(proven.contains("indirect_jump(arg0)") && !proven.contains("loc_1004"), Comment(rawValue: proven))
    let unproven = try structured(words, symbol: "_tail", jump: "?")
    #expect(unproven.contains("loc_1004:\n    return // x0 = ?"), Comment(rawValue: unproven))
}

/// A stranded return with a statement of its own is a detached block the
/// sweep already printed: `br x8; bl ext; ret`. It prints once.
@Test func aStrandedReturnWithAStatementPrintsOnce() throws {
    let text = try structured([0xd61f0100, 0x94000400, 0xd65f03c0], symbol: "_run", jump: "?")
    #expect(text.components(separatedBy: "loc_1004:").count == 2, Comment(rawValue: text))
    #expect(text.components(separatedBy: "return").count == 2, Comment(rawValue: text))
}

/// A value witness has no signature in its name, and its slot says what
/// it returns. `storeEnumTagSinglePayload` returns nothing: its returns
/// stay bare in the blocks an unrecovered jump table leaves unreached.
/// `getEnumTagSinglePayload` returns the tag, and there x0 is not known.
@Test func anUnreachedReturnFollowsTheWitnesssSlotIfPresent() async throws {
    func returns(_ file: String, _ prefix: String) async throws -> [String]? {
        let path = "Fixtures/Sample/\(file)"
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        // The one whose jump table was not recovered.
        let text = try #require(functions.lazy.filter { $0.displayName.hasPrefix(prefix) }
            .map { $0.renderStructured() }.first { $0.contains("indirect_jump(?)") })
        return text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("return") }
    }
    if let store = try await returns("libCFA.Osize.dylib", "storeEnumTagSinglePayload value witness for CFA.Shade") {
        #expect(!store.isEmpty && store.allSatisfy { $0 == "return" }, "\(store)")
    }
    if let merged = try await returns("libEnumStore.Osize.dylib", "merged storeEnumTagSinglePayload value witness for ") {
        #expect(!merged.isEmpty && merged.allSatisfy { $0 == "return" }, "\(merged)")
    }
    if let tag = try await returns("libEnumFam.Osize.dylib", "getEnumTagSinglePayload value witness for ") {
        #expect(tag.contains("return // x0 = ?"), "\(tag)")
    }
}

/// The flat view has no line for a bare `return`, so a computed goto's
/// body ended at its last `indirect_jump(?)` and read as a function with
/// no exit, where the structured view printed `return // x0 = ?`
/// (setbeforejump.s `_sbj_run`, computedgoto.c `cgRun`).
@Test func theFlatViewPrintsAReturnOnlyAnUnprovenJumpReachesIfPresent() async throws {
    for (file, symbol) in [("libSetBeforeJump.dylib", "_sbj_run"), ("libComputedGoto.O0.dylib", "_cgRun"),
                           ("libComputedGoto.O1.dylib", "_cgRun")] {
        let path = "Fixtures/Sample/\(file)"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let run = try #require(functions.first { $0.symbol == symbol }).renderPseudo()
        // One `ret`, printed once.
        #expect(run.components(separatedBy: "    return // x0 = ?\n").count == 2, Comment(rawValue: run))
    }
}

/// The flat view says it only where the structured view does: not for
/// dead code (`b done; ret; done: ret`), not where the jump is proven
/// (`br x2; ret`), and not in a function that returns `()`.
@Test func theFlatViewPrintsNoReturnTheStructuredViewDoesNot() throws {
    let dead = try structured([0x14000002, 0xd65f03c0, 0xd65f03c0], symbol: "_dead", flat: true)
    #expect(!dead.contains("return"), Comment(rawValue: dead))
    let words: [UInt32] = [0xd61f0040, 0xd65f03c0]
    let proven = try structured(words, symbol: "_tail", jump: "arg0", flat: true)
    #expect(!proven.contains("return"), Comment(rawValue: proven))
    let unproven = try structured(words, symbol: "_tail", jump: "?", flat: true)
    #expect(unproven.hasSuffix("indirect_jump(?)\n    return // x0 = ?\n}"), Comment(rawValue: unproven))
    let void = try structured(words, symbol: "$s1M1fyyF", demangled: "M.f() -> ()", jump: "?", flat: true)
    #expect(!void.contains("return"), Comment(rawValue: void))
}
