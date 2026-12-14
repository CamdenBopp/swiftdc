import Foundation
import Testing
@testable import SwiftDecompilerCore

private let images = [
    "Fixtures/Sample/libObjCNilBuffer.O0.dylib",
    "Fixtures/Sample/libObjCNilBuffer.O.dylib",
    "Fixtures/Sample/libObjCNilBuffer.Os.dylib",
]

@Test(arguments: images)
func aNilMessageLoadsOnlyBytesTheCallerWroteIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "f08c_")
    }
    for name in ["exact", "partial", "other", "overlap", "no_zero", "suffix"] {
        let function = try #require(functions.first { $0.symbol == "_f08c_\(name)" }, "\(path) \(name)")
        let exits = function.instructions.filter { $0.controlFlow == .return }
        try #require(exits.count == 2, "\(path) \(name)")
        // The assembler puts the send and its return before the nil block.
        let analysis = ValueTracer().analyze(function)
        #expect(analysis.exitValues[exits[0].address] != .immediate(0), "\(path) \(name)")
        #expect((analysis.exitValues[exits[1].address] == .immediate(0)) == (name == "exact"), "\(path) \(name)")
        // Without a result signature the same fact can be shown as x0's value.
        let zeroExits = ["return 0", "return // x0 = 0"]
        for body in [function.renderStructured(), function.renderPseudo()] {
            let lines = body.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            #expect(lines.contains(where: { zeroExits.contains($0) }) == (name == "exact"), "\(path) \(name):\n\(body)")
        }
    }
}

/// The rule is for a four-byte load of the upper half of one zero word.
/// An eight-byte load of the next word is not covered by that store.
@Test(arguments: images)
func aLoadOfTheWordAfterAZeroIsNotZeroIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "f08c_next")
    }
    let function = try #require(functions.first { $0.symbol == "_f08c_next" }, "\(path)")
    let exit = try #require(function.instructions.last { $0.controlFlow == .return })
    #expect(ValueTracer().analyze(function).exitValues[exit.address] != .immediate(0), "\(path)")
}
