import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A value witness whose runtime signature returns a value keeps what x0
/// holds at its returns, as a comment: its mangled name prints no
/// signature, and a Swift symbol was left out of that comment, so
/// `getEnumTagSinglePayload value witness for …` read a bare `return`, as
/// if it returned nothing (witnessreturn.swift; issues.md s14-1, reproduced
/// by the sprint #181 agent). A witness that returns nothing keeps its
/// bare `return`.
@Test func aValueWitnessThatReturnsAValueShowsItIfPresent() async throws {
    let path = "Fixtures/Sample/libWitnessReturn.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, Comment(rawValue: name)).renderStructured()
    }
    let tag = try render("getEnumTagSinglePayload value witness for WitnessReturn.Tagged")
    // `cbz w1` then `mov w8, #-1; add w0, w8, #1`: 0.
    #expect(tag.contains("if ((arg1 & 0xffffffff) == 0) {\n        return // x0 = 0\n"), "\(tag)")
    #expect(!tag.contains("return\n"), "\(tag)")
}

@Test func onlyTheValueWitnessesThatReturnSomethingQualify() {
    for slot in ["initializeBufferWithCopyOfBuffer", "initializeWithCopy", "assignWithCopy",
                 "initializeWithTake", "assignWithTake", "getEnumTagSinglePayload", "getEnumTag"] {
        #expect(Disassembler.valueWitnessReturnsAValue("\(slot) value witness for M.T"), Comment(rawValue: slot))
        #expect(Disassembler.valueWitnessReturnsAValue("merged \(slot) value witness for M.T"))
    }
    for slot in ["destroy", "storeEnumTagSinglePayload", "destructiveProjectEnumData", "destructiveInjectEnumTag"] {
        #expect(!Disassembler.valueWitnessReturnsAValue("\(slot) value witness for M.T"), Comment(rawValue: slot))
    }
    #expect(!Disassembler.valueWitnessReturnsAValue("M.getEnumTag(M.T) -> Swift.UInt32"))
}
