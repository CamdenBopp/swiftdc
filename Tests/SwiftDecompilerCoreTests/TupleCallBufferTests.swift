import Foundation
import Testing
@testable import SwiftDecompilerCore

private func tupleCallBodies(_ level: String) async throws -> [String: [String]] {
    let path = "Fixtures/Sample/libTupleCallClient.\(level).dylib"
    try #require(FileManager.default.fileExists(atPath: path), "Build \(path) with Fixtures/Sample/build.sh")
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("Cli.") {
        let name = function.displayName.dropFirst("Cli.".count).prefix { $0 != "(" && $0 != "<" }
        bodies[String(name)] = [function.renderStructured(), function.renderPseudo()]
    }
    return bodies
}

@Test(arguments: ["Onone", "O", "Osize"])
func oneTupleResultBufferMovesOnlyCallFormals(_ level: String) async throws {
    let bodies = try await tupleCallBodies(level)
    let local = level == "Onone" ? "local_28" : "local_20"
    let bothLocal = level == "Onone" ? "local_30" : "local_20"
    let second = level == "Osize" ? "?" : "(arg0 + 1)"
    let expected: [(String, String)] = [
        ("useDirect", "Prov.split<A>(\(local), \(second))"),
        ("useBuffer", "Prov.split<A>(\(local), \(second))"),
        ("useBoth", "Prov.split<A>(\(bothLocal), \(level == "Osize" ? "?" : "arg1"))"),
        ("useFlip", "Prov.flip<A>(\(level == "Osize" ? "?" : "arg1"), \(bothLocal))"),
    ]
    for (name, call) in expected {
        for body in try #require(bodies[name], "\(level) \(name)") {
            #expect(body.contains(call), "\(level) \(name):\n\(body)")
            #expect(body.contains("return ?"), "tuple result remains unplaced: \(body)")
        }
    }
}

@Test(arguments: ["Onone", "O", "Osize"])
func otherTupleCallConventionsStayDeclined(_ level: String) async throws {
    let bodies = try await tupleCallBodies(level)
    let expected: [(String, String)] = [
        ("useBothBuffers", "Prov.both<A, B>(?, ?)"),
        ("useSeven", "Prov.seven<A>(?, ?, ?, ?, ?, ?, ?, ?)"),
        ("useFloatStack", "Prov.nineFloats<A>(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"),
        ("useThrowing", "Prov.splitThrowing<A>(?, ?)"),
        ("useAsync", "Prov.splitAsync<A>(?, ?)"),
    ]
    for (name, call) in expected {
        for body in try #require(bodies[name], "\(level) \(name)") {
            #expect(body.contains(call), "\(level) \(name):\n\(body)")
        }
    }
}
