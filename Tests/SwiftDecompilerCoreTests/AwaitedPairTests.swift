import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint A05-c. An awaited call that returns a two-word struct resumes
/// its caller with one field in x0 and the other in x1. Only a result in
/// one register was named, so `await pair(x).b` rendered `await pair(?)`
/// with no binding, and `return ?` in the resume. awaitedpair.swift
/// states what each function returns.
private let images = ["libAwaitedPair.dylib", "libAwaitedPair.opt.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// The statements of an async function's entry and of its resumes, in
/// order, without the comment lines.
private func chain(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let parts = functions.filter { $0.displayName.contains("AwaitedPair.\(name)(") }
    try #require(!parts.isEmpty, "\(name)")
    return parts.flatMap { function in
        function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "}" && !$0.hasPrefix("//") }
    }
}

@Test(arguments: images)
func anAwaitedPairIsItsTwoFieldsIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try chain("second", in: functions) == ["let awaited1 = await AwaitedPair.pair(?)", "return awaited1.b"])
    #expect(try chain("first", in: functions)
        == ["let awaited1 = await AwaitedPair.pair(?)", "return (awaited1.a + 1)"])
    // An integer and a Double: x0 and d0 (sprint A05-d).
    #expect(try chain("mixedCount", in: functions)
        == ["let awaited1 = await AwaitedPair.mixed(?)", "return (awaited1.n + 2)"])
    guard image == "libAwaitedPair.opt.dylib" else { return }
    // Unoptimized, these two leave through the context and are not read.
    #expect(try chain("spread", in: functions)
        == ["let awaited1 = await AwaitedPair.pair(?)", "return (awaited1.b - awaited1.a)"])
    // An untyped error is in x20, beside both fields.
    #expect(try chain("secondOrThrow", in: functions) == [
        "let awaited1 = await AwaitedPair.throwingPair(?)",
        "if (error == nil) {", "return (awaited1.b ^ 1)", "} else {", "throw error",
    ])
}

/// Each result is not two eight-byte fields, or its callee
/// does not deliver them as its signature says.
@Test(arguments: images)
func anAwaitedResultOfAnotherShapeIsNotNamedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for name in ["third", "upperHalf", "unevenFirst", "maybeValue", "typedSecond"] {
        let lines = try chain(name, in: functions)
        #expect(!lines.contains { $0.contains("awaited1") }, "\(name): \(lines)")
        #expect(lines.first?.hasPrefix("await AwaitedPair.") == true, "\(name): \(lines)")
    }
}
