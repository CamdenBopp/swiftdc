import Foundation
import Testing
@testable import SwiftDecompilerCore

/// privatetypename.swift. A private type's demangled name ends in its
/// discriminator group, `PrivateTypeName.Cache.(Node in _…)`. A call
/// value's callee lost that group as if it were a parameter list:
/// `type metadata accessor for PrivateTypeName.Cache.(0, ?, ?, ?)` reads
/// as Cache's own accessor, and Plain's as `PrivateTypeName.()`.
@Test(arguments: ["Onone", "O", "Osize"])
func aPrivateTypesAccessorValueKeepsItsWholeNameIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libPrivateTypeName.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let count = try #require(functions.first { $0.displayName.hasPrefix("PrivateTypeName.Cache.count()") })
    for view in [count.renderStructured(), count.renderPseudo()] {
        #expect(view.contains("type metadata accessor for PrivateTypeName.Cache.(Node in _"), Comment(rawValue: view))
        #expect(!view.contains("type metadata accessor for PrivateTypeName.Cache.(0"), Comment(rawValue: view))
    }
}

@Test func aDiscriminatorGroupIsNoParameterList() {
    #expect(DisassembledFunction.strippedCallee("M.Cache.(Node in _5AAF664122D1616FA63D35FB53573B12)")
            == "M.Cache.(Node in _5AAF664122D1616FA63D35FB53573B12)")
    // A private function's parameter list still comes off.
    #expect(DisassembledFunction.strippedCallee("M.(helper in _5AAF)(Swift.Int) -> Swift.Int") == "M.(helper in _5AAF)")
}
