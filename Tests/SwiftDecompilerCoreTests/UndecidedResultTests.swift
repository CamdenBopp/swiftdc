import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A caller that returns right after a call, x21 untouched, counts as
/// reading x21 (a possible forwarded Swift error). For a callee whose body
/// leaves x21 alone that read decided nothing, yet it hid what x0 holds:
/// `pick2`, whose caller reads w0, rendered a bare `return`, which reads as
/// void (undecidedresult.c, found by the sprint #175 agent).
@Test func undecidedCallerEvidenceKeepsTheReturnsX0IfPresent() async throws {
    let path = "Fixtures/Sample/libUndecidedResult.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, Comment(rawValue: name)).renderStructured()
    }
    for name in ["_pick2", "_csum"] {
        let text = try render(name)
        #expect(text.contains("return // x0 = ?"), "\(name): \(text)")
        #expect(!text.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == "return" },
                "\(name): \(text)")
    }
    // A caller reading x0 and x1 disproves a lone x0 result: nothing is
    // offered for x0.
    #expect(!(try render("_pair")).contains("x0 ="))
}

@Test func onlyReadsOfX0AndAForwardedX21LeaveTheResultOpen() {
    typealias Summary = CalleeRegisterSummary
    func summary(reads: [UInt64: Summary.ResultRead] = [:], clobbersX21: Bool = false) -> Summary {
        Summary(argumentReads: [], resultReads: reads, clobberedCalleeSaved: clobbersX21 ? ["x21"] : [])
    }
    let callee: UInt64 = 0x100
    let open = Summary.undecidedLoneResults([
        0x200: summary(reads: [callee: [.x0, .x21]]), callee: summary(),
    ])
    #expect(open == [callee])
    #expect(Summary.undecidedLoneResults([0x200: summary(reads: [callee: [.x21]]), callee: summary()]) == [callee])
    // Proven by callerProvenResults instead, or disproved, or a possible
    // thrower.
    #expect(Summary.undecidedLoneResults([0x200: summary(reads: [callee: [.x0]]), callee: summary()]).isEmpty)
    #expect(Summary.undecidedLoneResults([0x200: summary(reads: [callee: [.x0, .x1, .x21]]), callee: summary()]).isEmpty)
    #expect(Summary.undecidedLoneResults([
        0x200: summary(reads: [callee: [.x0, .x21]]), callee: summary(clobbersX21: true),
    ]).isEmpty)
}
