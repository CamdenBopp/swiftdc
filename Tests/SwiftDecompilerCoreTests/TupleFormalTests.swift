import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L04-a. A tuple formal is expanded into one lowered argument
/// per element. Nothing placed it, so the tuple and every formal after it
/// were lost: `pairThen(_ p: (a: Int, b: Int), _ k: Int)`, which returns
/// sink(p.a) + p.b + k, rendered `sink(?)` and `return ?`.
/// tupleformal.swift states what each function returns.
private let images = ["libTupleFormal.dylib", "libTupleFormal.opt.dylib"]

private func bodies(in image: String) async throws -> [String: String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: String] = [:]
    for function in functions where function.displayName.hasPrefix("TupleFormal.") {
        let name = function.displayName.dropFirst("TupleFormal.".count).prefix { $0 != "(" && $0 != "<" }
        bodies[String(name)] = function.renderStructured() + "\n" + function.renderPseudo()
    }
    return bodies
}

@Test(arguments: images)
func aTupleFormalIsOneRegisterPerElementIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected: [(String, [String])] = [
        ("pairThen", ["TupleFormal.sink(arg0.a)", "arg0.b", "arg1"]),
        ("thenPair", ["TupleFormal.sink(arg0)", "arg1.a", "- arg1.b)"]),
        // No labels: the elements are named by position.
        ("plainPair", ["TupleFormal.sink(arg0.1)", "arg0.0", "arg1"]),
        // The Double is d0, and k is the second x register.
        ("mixedThen", ["TupleFormal.note(arg0.d)", "(TupleFormal.sink(arg0.n) - arg1)"]),
        ("fiveThen", ["TupleFormal.sink(arg0.e)", "arg0.a", "arg0.b", "arg0.c", "arg0.d", "arg1"]),
    ]
    for (name, parts) in expected {
        let body = try #require(bodies[name], "\(name)")
        for part in parts { #expect(body.contains(part), "\(image) \(name) lacks \(part):\n\(body)") }
        #expect(!body.contains("sink(?)") && !body.contains("return ?"), "\(image) \(name):\n\(body)")
    }
}

@Test(arguments: images)
func aTupleFormalOfAnotherShapeIsNotPlacedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    // An address, a String element, a nested element: nothing is named.
    for name in ["bump", "named", "nested"] {
        let body = try #require(bodies[name], "\(name)")
        #expect(!body.contains("arg0.") && !body.contains("arg1"), "\(image) \(name):\n\(body)")
    }
    // A tuple that does not fit in the registers left: the formals before
    // it keep their places, and nothing after it is named.
    let late = try #require(bodies["late"])
    #expect(late.contains("TupleFormal.sink(arg0)"), "\(image):\n\(late)")
    #expect(!late.contains("arg7") && !late.contains("arg8"), "\(image):\n\(late)")
}

@Test func onlyAWholeParenthesizedListOfTwoOrMoreIsATuple() {
    func names(_ parameter: String) -> [String]? {
        Disassembler.tupleElements(ofParameter: parameter).map { $0.map { "\($0.label)=\($0.type)" } }
    }
    #expect(names("(a: Swift.Int, b: Swift.Double)") == ["a=Swift.Int", "b=Swift.Double"])
    #expect(names("(Swift.Int, Swift.Int)") == ["0=Swift.Int", "1=Swift.Int"])
    #expect(names("p: (a: Swift.Int, b: Swift.Int)") == ["a=Swift.Int", "b=Swift.Int"])
    #expect(names("__owned (a: Swift.Int, b: Swift.Int)") == ["a=Swift.Int", "b=Swift.Int"])
    for other in ["Swift.Int", "(Swift.Int)", "inout (a: Swift.Int, b: Swift.Int)",
                  "(Swift.Int) -> (Swift.Int, Swift.Int)", "x: Swift.Int"] {
        #expect(names(other) == nil, "\(other)")
    }
}

/// A tuple whose elements do not all fit in the registers left is not
/// placed, and neither is anything after it: where its elements go on
/// the stack is not read here.
@Test func aTupleFormalThatCrossesTheLastRegisterEndsThePlacement() {
    let ints = Array(repeating: "Swift.Int", count: 7).joined(separator: ", ")
    let function = DisassembledFunction(
        symbol: "_$s1M1fyyF", demangledName: "M.f(\(ints), (a: Swift.Int, b: Swift.Int), Swift.Int) -> Swift.Int",
        startAddress: 0, instructions: [], source: .symbol)
    let placed = Disassembler.swiftArgumentRegisters(of: function, keepingProvenPrefix: true)
    #expect(placed?.scalars == Dictionary(uniqueKeysWithValues: (0..<7).map { ("x\($0)", $0) }))
    #expect(placed?.fields.isEmpty == true)
}
