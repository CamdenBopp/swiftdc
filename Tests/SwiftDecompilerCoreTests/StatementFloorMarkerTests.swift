import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A member an extension adds whose list has fewer words than its printed
/// formals take is marked as having lost one, and the mark is the `…` at
/// the end of its list. A call that stands as a statement and was given no
/// list at all dropped it: `t.grown(k &+ 52)`, one Int formal and no
/// register tracked, read `Sized.grown(self: ?)`, a one-parameter member
/// given nothing. Folded into an expression the same call read
/// `grown(self: ?, …)`.

@Test func aStatementCallThatLostEveryFormalSaysSoIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libFloorStatement.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        // At -O and -Osize the existential is specialized away, and the
        // calls are in the specialization's generic body.
        let name = level == "Onone"
            ? "FloorStatement.useAny("
            : "function signature specialization <Arg[0] = Existential To Protocol Constrained Generic> of FloorStatement.useAny("
        let function = try #require(functions.first { $0.demangledName?.hasPrefix(name) == true })
        for text in [function.renderStructured(), function.renderPseudo()] {
            let calls = text.split(separator: "\n").filter { $0.contains("FloorStatement.Sized.grown(") }
            // `k &+ 50` is tracked at -Onone, and shown: nothing is lost
            // there and nothing says so.
            #expect(calls.count == 2, Comment(rawValue: text))
            #expect(
                calls.filter { $0.hasSuffix("Sized.grown(self: ?, …)") }.count == (level == "Onone" ? 1 : 2),
                Comment(rawValue: text))
            if level == "Onone" {
                #expect(calls.contains { $0.hasSuffix("Sized.grown(self: ?, (arg1 + 50))") }, Comment(rawValue: text))
            }
            // The closed empty list is gone.
            #expect(!text.contains("Sized.grown(self: ?)"), Comment(rawValue: text))
        }
    }
}
