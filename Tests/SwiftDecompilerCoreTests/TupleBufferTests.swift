import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G02-c. A tuple result with a generic element returns that
/// element through a buffer passed ahead of the formals, in x0, and a
/// word-sized integer beside it in x0. Such an entry was left unseeded
/// whole: `split<A>(A, Int) -> (A, Int)` rendered an unresolved indirect
/// call and `return ?`. tuplebuffer.swift states each body's behaviour.
private let images = ["libTupleBuffer.dylib", "libTupleBuffer.opt.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("TupleBuffer.") {
        let name = function.displayName.dropFirst("TupleBuffer.".count).prefix { $0 != "(" && $0 != "<" }
        bodies[String(name)] = [function.renderStructured(), function.renderPseudo()]
    }
    return bodies
}

@Test(arguments: images)
func aTupleResultBufferIsNoFormalIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let optimized = image.contains(".opt")
    let expected: [(String, [String])] = [
        ("split", ["initializeWithCopy value witness for A(&result.0, arg0)", "return (result.0, (arg1 + 3))"]),
        ("count", ["initializeWithCopy value witness for A(&result.0, arg0)",
                   optimized ? "return (result.0, (arg1 + (arg1 << 2)))" : "return (result.0, (5 * arg1))"]),
        // The direct element first: the buffer is still x0.
        ("flip", ["initializeWithCopy value witness for A(&result.1, arg1)", "return ((arg0 - 7), result.1)"]),
        ("wide", ["initializeWithCopy value witness for A(&result.0, arg0)",
                  optimized ? "return (result.0, (arg2 ^ arg1))" : "return (result.0, (arg1 ^ arg2))"]),
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(body.contains(line), "\(image) \(name):\n\(body)") }
        }
    }
}

@Test(arguments: images)
func aTupleResultOfAnotherShapeIsNotPlacedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for name in ["both", "real", "triple", "named"] {
        for body in try #require(bodies[name], "\(name)") {
            #expect(!body.contains("result.") && !body.contains("arg0") && !body.contains("arg1"),
                    "\(image) \(name):\n\(body)")
        }
    }
    // A call to such a function still shows its declared parameters, unread.
    if !image.contains(".opt") {
        for body in try #require(bodies["useSplit"]) {
            #expect(body.contains("TupleBuffer.split<A>(?, ?)"), "\(body)")
        }
    }
}

@Test func onlyAPairOfAParameterAndAWordIsOneBuffer() {
    let head = "M.f<A, B>(A, Swift.Int) -> "
    #expect(Disassembler.tupleResultBufferElement(head + "(A, Swift.Int)") == 0)
    #expect(Disassembler.tupleResultBufferElement(head + "(Swift.UInt64, B)") == 1)
    for result in ["(A, B)", "(A, Swift.Double)", "(A, Swift.Int, Swift.Int)", "(A, Swift.String)",
                   "(Swift.Int, Swift.Int)", "A", "(A, Swift.Int) -> Swift.Int", "(Swift.Array<A>, Swift.Int)"] {
        #expect(Disassembler.tupleResultBufferElement(head + result) == nil, "\(result)")
    }
    #expect(Disassembler.leadingTupleResultBuffers(head + "(A, Swift.Int)") == 1)
    #expect(Disassembler.leadingTupleResultBuffers(head + "(A, B)") == nil)
    #expect(Disassembler.leadingTupleResultBuffers(head + "(Swift.Int, Swift.Int)") == 0)
    #expect(Disassembler.leadingTupleResultBuffers(head + "A") == 0)
}
