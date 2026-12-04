import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A parenthesised value is not an argument list: only a call's group
/// loses trailing metadata.
@Test func onlyACallsGroupLosesItsPlumbing() {
    func strip(_ text: String) -> String { DisassembledFunction.strippingNestedPlumbing(text) }
    #expect(strip("f(a, type metadata for M.T)") == "f(a)")
    #expect(strip("let r0 = M.g<A>(a, type metadata for M.T)") == "let r0 = M.g<A>(a)")
    #expect(strip("M.T.init(_:)(a, type metadata for M.T)") == "M.T.init(_:)(a)")
    #expect(strip("(type metadata for Any + 8)") == "(type metadata for Any + 8)")
    #expect(strip("return (type metadata for Any + 8)") == "return (type metadata for Any + 8)")
    #expect(strip("mem64[arg0] = (type metadata for Any + 8)") == "mem64[arg0] = (type metadata for Any + 8)")
    // A call inside a plain group is still a call, and a group inside a
    // call is still a value.
    #expect(strip("(f(a, type metadata for M.T) + 1)") == "(f(a) + 1)")
    #expect(strip("cast(x, (type metadata for Any + 8), 6)") == "cast(x, (type metadata for Any + 8), 6)")
}

/// anymeta.swift: the cast to a struct of this module stays a runtime
/// call, and its source type is the operand the instructions build.
@Test func aCastFromAnyKeepsItsSourceMetadataIfPresent() async throws {
    let path = "Fixtures/Sample/libAnyMeta.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let asCol = try #require(functions.first { $0.displayName.hasPrefix("AnyMeta.asCol(") })
    for view in [asCol.renderStructured(), asCol.renderPseudo()] {
        #expect(view.contains("swift_dynamicCast(local_40, local_30, (type metadata for Any + 8), "), Comment(rawValue: view))
        #expect(!view.contains(", (), "), Comment(rawValue: view))
    }
    let asInt = try #require(functions.first { $0.displayName.hasPrefix("AnyMeta.asInt(") }).renderStructured()
    #expect(asInt.contains("as? Swift.Int)"), Comment(rawValue: asInt))
}
