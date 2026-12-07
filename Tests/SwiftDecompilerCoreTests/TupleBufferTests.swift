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
func twoTupleResultBuffersKeepTheirElementsIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    // Predicted, not observed. Require each witness independently of call order.
    let expected = [
        ("both", ["initializeWithCopy value witness for A(&result.0, arg0)",
                  "initializeWithCopy value witness for B(&result.1, arg1)"]),
        ("reversed", ["initializeWithCopy value witness for B(&result.0, arg1)",
                      "initializeWithCopy value witness for A(&result.1, arg0)"]),
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(body.contains(line), "\(image) \(name):\n\(body)") }
            #expect(!body.contains("return ("), "\(image) \(name):\n\(body)")
        }
    }
}

@Test(arguments: images)
func aTupleResultOfAnotherShapeIsNotPlacedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for name in ["threeBuffers", "real", "triple", "named"] {
        for body in try #require(bodies[name], "\(name)") {
            #expect(!body.contains("result.") && !body.contains("arg0") && !body.contains("arg1"),
                    "\(image) \(name):\n\(body)")
        }
    }
    // A call to such a function takes its formals after the result
    // buffer in x0: &k in x1 and k + 1 in x2.
    if !image.contains(".opt") {
        for body in try #require(bodies["useSplit"]) {
            #expect(body.contains("TupleBuffer.split<A>(local_28, (arg0 + 1))"), "\(body)")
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

@Test func twoTupleResultBuffersRequireAnOrdinaryUnconstrainedPair() {
    let pair = "M.f<A, B>(A, B) -> (A, B)"
    #expect(Disassembler.leadingTupleResultBuffers(pair) == 2)
    #expect(Disassembler.leadingTupleResultBuffers("M.f<A, B>(A, B) -> (B, A)") == 2)
    #expect(Disassembler.tupleResultBufferElement(pair) == nil)
    #expect(Disassembler.unconstrainedGenericMetadataRegisters(
        callee: pair, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(), fieldMaps: [:]
    ).isEmpty)
    for name in ["M.f<A, B>(A, B) async -> (A, B)", "M.f<A, B>(A, B) throws -> (A, B)",
                 "M.Box.f<A, B>(A, B) -> (A, B)", "static M.f<A, B>(A, B) -> (A, B)",
                 "M.f<A, B where A: M.P>(A, B) -> (A, B)", "M.f<A, B>(A, B) -> (A, A)",
                 "M.f<A, B>(A, B) -> (A, B, B)", "M.f<A, B>(B, A) -> (A, B)"] {
        #expect(!Disassembler.hasTwoLeadingTupleResultBuffers(name), "\(name)")
    }
}

/// The two destinations are placed only at an entry whose name is its
/// own symbol's. A body named some other way gets no formal placed.
@Test func twoTupleResultBuffersNeedTheFunctionsOwnSymbolName() {
    func registers(source: RecoverySource) -> [String: Int]? {
        let function = DisassembledFunction(
            symbol: "_$s1M4pairyx_q_tx_q_tr0_lF", demangledName: "M.pair<A, B>(A, B) -> (A, B)",
            startAddress: 0, instructions: [], source: source)
        return Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)?.scalars
    }
    #expect(registers(source: .symbol) == ["x2": 0, "x3": 1])
    #expect(registers(source: .address) == nil)
}
