import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint E10-c. A rethrow has no `swift_willThrow`: the caller tests x21
/// after a throwing call and returns with it as it is. Only a hook, a fresh
/// error box or a nonzero constant proved a throw, so such an exit was
/// `machine_return() /* unresolved Swift success/error exit */`. An exit
/// every path reaches by the nonzero edge of a full-width `cbnz x21`, with
/// x21 unwritten since, is a throw. erroredge.s states each function's
/// true behaviour.
private func body(_ name: String, structured: Bool = true) async throws -> [String]? {
    let path = "Fixtures/Sample/libErrorEdge.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ErrorEdge.\(name)(") }, "\(name)")
    let text = structured ? function.renderStructured() : function.renderPseudo()
    return text.components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

private let unresolved = DisassembledFunction.unresolvedSwiftExitStatement

@Test func anExitOnlyTheErrorEdgeReachesIsAThrowIfPresent() async throws {
    guard let own = try await body("own") else { return }
    #expect(own == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "throw ?", "} else {", "return (r0 + 1)", "}"])
    // After a call that keeps x21, into the epilogue the return shares.
    #expect(try await body("cleanup") == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "free(0)", "throw ?", "}", "return (r0 + 1)"])
    // An entry is no error: risky's own normal return stays a return.
    #expect(try #require(try await body("risky")).contains("return (arg0 << 1)"))
}

/// What proves nothing, or something else.
@Test func anErrorEdgeProvesNoThrowPastAWriteOrAnUnknownCallIfPresent() async throws {
    guard let written = try await body("written") else { return }
    #expect(written.contains(unresolved) && !written.contains("throw ?"), "\(written)")
    // x21 cleared: the error is swallowed and the path returns.
    #expect(try await body("zeroed") == ["let r0 = ErrorEdge.risky(arg0)", "if (error != nil) {", "return r0", "} else {", "return (r0 + 1)", "}"])
    for name in ["narrow", "called", "late", "after", "both"] {
        let lines = try #require(try await body(name))
        #expect(lines.contains(unresolved) && !lines.contains("throw ?"), "\(name): \(lines)")
    }
    // An async function's error does not travel in x21.
    let waited = try #require(try await body("waited"))
    #expect(!waited.contains("throw ?"), "\(waited)")
}

/// The error edge of the test itself, into the epilogue the return shares:
/// the test block also falls through, so a throw at its end would read as
/// unconditional. It stays unresolved.
@Test func theTestsOwnErrorEdgePrintsNoUnconditionalThrowIfPresent() async throws {
    for structured in [true, false] {
        guard let shared = try await body("shared", structured: structured) else { return }
        #expect(!shared.contains("throw ?"), "\(shared)")
        #expect(shared.contains(unresolved), "\(shared)")
    }
}
