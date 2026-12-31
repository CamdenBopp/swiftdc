import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint A05-d. An awaited struct of an integer word and a Double
/// resumes its caller with the integer in x0 and the Double in d0. Only
/// two integer words were named, so `await mixed(x).n &+ 2` rendered
/// `await mixed(?)` with no binding and `return ?`. awaitedmixed.swift
/// states what each function returns.
private let images = ["libAwaitedMixed.dylib", "libAwaitedMixed.opt.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// The statements of an async function's entry and of its resumes, in
/// order, without the comment lines.
private func chain(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let parts = functions.filter { $0.displayName.contains("AwaitedMixed.\(name)(") }
    try #require(!parts.isEmpty, "\(name)")
    return parts.flatMap { function in
        function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "}" && !$0.hasPrefix("//") }
    }
}

@Test(arguments: images)
func anAwaitedIntegerAndDoubleAreItsTwoFieldsIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    let mixed = "let awaited1 = await AwaitedMixed.mixed(?)", flipped = "let awaited1 = await AwaitedMixed.flipped(?)"
    #expect(try chain("countOf", in: functions) == [mixed, "return (awaited1.n + 2)"])
    #expect(try chain("realOf", in: functions) == [mixed, "return (awaited1.d * 3.0)"])
    // The Double declared first: the registers are the same.
    #expect(try chain("flippedCount", in: functions) == [flipped, "return (awaited1.n ^ 5)"])
    #expect(try chain("flippedReal", in: functions) == [flipped, "return (awaited1.d + -7.0)"])
    // Two Doubles are d0 and d1.
    let spread = try chain("spread", in: functions)
    // Unoptimized, the two words of the result's variable are zeroed first.
    let zeroed = image.contains(".opt") ? [] : ["mem64[x22 + 0x10] = 0", "mem64[x22 + 0x18] = 0"]
    #expect(Array(spread.prefix(zeroed.count + 1)) == zeroed + ["let awaited1 = await AwaitedMixed.point(?)"])
    // Unoptimized, this one leaves through the context.
    if image.contains(".opt") { #expect(spread.last == "return (awaited1.y - awaited1.x)") }
    // `str d0, [x9, #0x10]!` moves x9 first, so y goes to x9 + 0x18 of the
    // x9 before it: `mem64[x9 + 0x8]` read as the slot beside x.
    else { #expect(spread.contains("mem64[? + 0x8] = awaited1.y")) }
}

/// A Float, three registers, and a typed-throws callee.
@Test(arguments: images)
func anAwaitedResultOfAnotherMixedShapeIsNotNamedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for name in ["narrowCount", "threeLast", "typedCount"] {
        let lines = try chain(name, in: functions)
        #expect(!lines.contains { $0.contains("awaited1") }, "\(name): \(lines)")
    }
}
