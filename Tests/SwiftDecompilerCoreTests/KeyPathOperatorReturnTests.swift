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

/// The hash operator returns an Int. At -Onone it calls the hashValue
/// witness with `bl` and returns its result with `ret`, and rendered only
/// the call, reading as void: a call's result left in x0 proved nothing,
/// and the operator was left out on the belief that it always ends in a
/// tail call, which holds at -O only.
@Test func aKeyPathHashOperatorReturnsItsWitnessResultIfPresent() async throws {
    let path = "Fixtures/Sample/libKeyPathOps.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let hash = try #require(functions.first { $0.displayName.hasPrefix("key path index hash operator for ") })
    let text = hash.renderStructured()
    #expect(text.contains("    let r0 = protocol witness for Swift.Hashable.hashValue.getter"), "\(text)")
    #expect(text.contains("    return // x0 = r0\n"), "\(text)")
}

@Test func onlyTheKeyPathIndexOperatorsQualify() {
    #expect(Disassembler.keyPathOperatorReturnsAValue("key path index hash operator for (Swift.Int)"))
    #expect(Disassembler.keyPathOperatorReturnsAValue("key path index equality operator for (Swift.Int)"))
    #expect(Disassembler.keyPathOperatorReturnsAValue("merged key path index equality operator for (Swift.Int)"))
    #expect(!Disassembler.keyPathOperatorReturnsAValue("key path getter for M.Root.n : M.Root"))
    #expect(!Disassembler.keyPathOperatorReturnsAValue("key path setter for M.Root.n : M.Root"))
}
