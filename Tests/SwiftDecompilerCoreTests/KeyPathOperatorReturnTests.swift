import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A key path's index equality operator returns a Bool, but its mangling
/// prints no signature, so its return read as void: -Onone `return` after
/// the `==` witness call, -O "no statement recovered" (keypathops.swift;
/// found by the sprint #191 agent). It now says what x0 holds.
@Test(arguments: [("libKeyPathOps.dylib", "return // x0 = ((r0 & 1) != 0)"), ("libKeyPathOps.O.dylib", "return // x0 = ?")])
func aKeyPathEqualityOperatorShowsItsResultIfPresent(image: String, expected: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let equality = try #require(functions.first { $0.displayName.hasPrefix("key path index equality operator for ") })
    let text = equality.renderStructured()
    #expect(text.contains("    \(expected)\n"), "\(text)")
    #expect(!text.contains("    return\n"), "\(text)")
}

@Test func onlyTheEqualityOperatorQualifies() {
    #expect(Disassembler.keyPathOperatorReturnsAValue("key path index equality operator for (Swift.Int)"))
    #expect(Disassembler.keyPathOperatorReturnsAValue("merged key path index equality operator for (Swift.Int)"))
    #expect(!Disassembler.keyPathOperatorReturnsAValue("key path getter for M.Root.n : M.Root"))
    #expect(!Disassembler.keyPathOperatorReturnsAValue("key path setter for M.Root.n : M.Root"))
}
