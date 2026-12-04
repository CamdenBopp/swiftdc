import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function signature specialization that only re-owns its result
/// (`<Return = Owned To Guaranteed>`, mangled `Tf4n_g`) takes its
/// original's parameters in the same registers. It was read as one whose
/// layout is unknown: reownresult.swift's `keep(_ f: () -> Int) -> () ->
/// Int { f }` has a clone that is a lone `ret`, and a call to it, laid out
/// from that body, took nothing (`keep()`); `getNext(_ a: Node) -> Node?
/// { a.next }` has a clone that was seeded with no `a`, and its `ldr x0,
/// [x19, #0x18]` read `return ?`.

@Test func aResultOwnershipChangeKeepsThePrintedLayout() {
    #expect(Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Return = Owned To Guaranteed> of M.keep(() -> Swift.Int) -> () -> Swift.Int"))
    #expect(Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Return = Guaranteed To Owned> of M.f(Swift.Int) -> M.C"))
    #expect(Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Arg[0] = Owned To Guaranteed, Return = Owned To Guaranteed> of M.f(M.C) -> M.C"))
    // The printer lists the result last; any other order is not its text.
    #expect(!Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Return = Owned To Guaranteed, Arg[0] = Owned To Guaranteed> of M.f(M.C) -> M.C"))
    // Any other change of the result still declines.
    #expect(!Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Return = Dead> of M.f(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.signatureSpecializationKeepsLayout(
        "function signature specialization <Return = Owned To Guaranteed and Exploded> of M.f(Swift.Int) -> M.S"))
}

/// A dead formal beside a re-owned result still shifts the formals after
/// it, and is still counted.
@Test func aDeadFormalBesideAReownedResultIsStillDropped() {
    let name = "function signature specialization <Arg[0] = Dead, Return = Owned To Guaranteed> of M.f(Swift.Int, Swift.Int) -> Swift.String"
    #expect(!Disassembler.signatureSpecializationKeepsLayout(name))
    #expect(Disassembler.deadFormals(ofSpecialization: name) == [0])
}

@Test func aReownedResultCloneTakesAndIsSeededWithItsFormalsIfPresent() async throws {
    let path = "Fixtures/Sample/libReownResult.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }

    // capture: `keep { o.v }` passes the closure's function and context.
    let capture = try #require(functions.first { $0.displayName.hasPrefix("ReownResult.capture(") })
    let call = try #require(capture.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.contains("of ReownResult.keep(") == true
    })
    #expect(call.callArguments?.count == 2, "\(String(describing: call.callArguments))")
    #expect(call.callArguments?.last == "arg0", "\(String(describing: call.callArguments))")

    // The getNext clone is seeded with a: its access to a.next names it.
    let clone = try #require(functions.first {
        $0.displayName.hasPrefix("function signature specialization <Return = Owned To Guaranteed> of ReownResult.getNext(")
    })
    let access = try #require(clone.instructions.first { DisassembledFunction.calleeName(of: $0) == "swift_beginAccess" })
    #expect(access.callArguments?.first == "(arg0 + 24)", "\(String(describing: access.callArguments))")
}

/// A clone that keeps its formals in place names a class formal's fields
/// as its original does: getNext's clone loads `[arg0 + 0x18]`, a.next,
/// and rendered `return ?`.
@Test func aReownedResultCloneNamesItsClassFormalsFieldsIfPresent() async throws {
    let path = "Fixtures/Sample/libReownResult.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let clone = try #require(functions.first {
        $0.displayName.hasPrefix("function signature specialization <Return = Owned To Guaranteed> of ReownResult.getNext(")
    })
    for text in [clone.renderStructured(), clone.renderPseudo()] {
        #expect(text.contains("return arg0.next\n"), Comment(rawValue: text))
    }
}
