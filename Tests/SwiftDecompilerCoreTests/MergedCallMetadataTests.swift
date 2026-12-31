import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A merged (`Tm`) body takes, after its first original's formals, the
/// constants its originals differ in. When that constant is type metadata
/// the pseudocode views dropped it as generic plumbing, and a call with
/// three arguments read as one with two.

@Test func aMergedCalleeKeepsItsTrailingMetadata() {
    let arguments = ["?", "?", "type metadata for Swift.String"]
    #expect(DisassembledFunction.strippingGenericPlumbing(
        arguments, callee: "merged MergedMeta.sink(Swift.String) -> ()") == arguments)
    // The text-level fold knows the callee only by the statement's text.
    #expect(DisassembledFunction.strippingGenericPlumbing(arguments, callee: "sink", calleeText: "merged ….sink") == arguments)
    #expect(DisassembledFunction.strippingGenericPlumbing(
        arguments, callee: "sink", calleeText: "let r0 = merged ….sink") == arguments)
    // Any other Swift callee passes its metadata after the formals.
    #expect(DisassembledFunction.strippingGenericPlumbing(arguments, callee: "M.sink(Swift.String) -> ()") == ["?", "?"])
    #expect(DisassembledFunction.strippingGenericPlumbing(arguments, callee: "sink", calleeText: "M.sink") == ["?", "?"])
    #expect(DisassembledFunction.strippingGenericPlumbing(arguments, callee: "sink", calleeText: "unmerged M.sink") == ["?", "?"])
}

/// mergedmeta.swift: `sink(String)` and `sinkC(Character)` are each
/// `adrp x2; ldr x2; b merged`, with the type's metadata in x2.
@Test(arguments: [false, true])
func aCallToAMergedBodyShowsTheMetadataItPassesIfPresent(pseudo: Bool) async throws {
    let path = "Fixtures/Sample/libMergedMeta.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("MergedMeta.\(name)(") })
        return pseudo ? function.renderPseudo() : function.renderStructured()
    }
    #expect(try body("sink").contains("merged ….sink(?, ?, type metadata for Swift.String)"))
    #expect(try body("sinkC").contains("merged ….sink(?, ?, type metadata for Swift.Character)"))
}
