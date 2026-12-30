import Foundation
import Testing
@testable import SwiftDecompilerCore

/// mergedwitness.swift (merged-body-type-names): `merged useP` is entered
/// from useP with an `any P` and, through useR's branch to useP, with an
/// `any R`. Its printed `P` is one entry's, so its witness call names no
/// requirement. useQ, a body of its own, still names Q's.
@Test func aMergedBodysWitnessCallNamesNoRequirementIfPresent() async throws {
    let path = "Fixtures/Sample/libMergedWitness.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let merged = try #require(functions.first { $0.displayName == "merged MergedWitness.useP(MergedWitness.P) -> Swift.Int" })
        .renderStructured()
    #expect(!merged.contains("requirement"), Comment(rawValue: merged))
    #expect(merged.contains("unresolved call"), Comment(rawValue: merged))
    let useQ = try #require(functions.first { $0.displayName == "MergedWitness.useQ(MergedWitness.Q) -> Swift.Int" })
        .renderStructured()
    #expect(useQ.contains("MergedWitness.Q requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: useQ))
}

@Test func onlyAMergedSymbolIsAMergedBody() {
    func function(_ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: "_f", demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol)
    }
    #expect(Disassembler.isMergedBody(function("merged M.useP(M.P) -> Swift.Int")))
    #expect(!Disassembler.isMergedBody(function("M.useP(M.P) -> Swift.Int")))
}
