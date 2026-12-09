import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A lazy protocol witness table accessor returns the table, cached or
/// just made (`ldr x0, [sp, #8]; ret`), but rendered a bare `return`,
/// which reads as void (lazywitness.swift; found by the sprint #196
/// agent). Three things kept the comment on x0 away: its mangling is
/// Swift's, its conformance clause (`Swift.Int64 : Swift.BinaryInteger`)
/// passed for an accessor's ` : Type` signature, and its callers' reads
/// counted as evidence about its result.
@Test func aLazyWitnessTableAccessorShowsItReturnsAValueIfPresent() async throws {
    let path = "Fixtures/Sample/libLazyWitness.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let accessors = functions.filter { $0.displayName.hasPrefix("lazy protocol witness table accessor for ") }
    try #require(!accessors.isEmpty)
    for accessor in accessors {
        let text = accessor.renderStructured()
        #expect(text.contains("    return // x0 = ?\n"), "\(text)")
        #expect(!text.contains("    return\n"), "\(text)")
    }
}

@Test func theSignaturelessHelpersAreTheValueReturningOnes() {
    #expect(Disassembler.signaturelessSwiftHelperReturnsAValue(
        "lazy protocol witness table accessor for type Swift.Int64 and conformance Swift.Int64 : Swift.BinaryInteger in Swift"))
    #expect(Disassembler.signaturelessSwiftHelperReturnsAValue("merged lazy protocol witness table accessor for type M.S and conformance M.S : M.P in M"))
    #expect(Disassembler.signaturelessSwiftHelperReturnsAValue("getEnumTag value witness for M.E"))
    #expect(Disassembler.signaturelessSwiftHelperReturnsAValue("key path index equality operator for (Swift.Int)"))
    #expect(!Disassembler.signaturelessSwiftHelperReturnsAValue("protocol conformance descriptor for M.S : M.P in M"))
    #expect(!Disassembler.signaturelessSwiftHelperReturnsAValue("destroy value witness for M.S"))
}
