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

/// A metadata accessor's arguments are its type's key arguments, not
/// plumbing after formals. Stripped, `Array<A>`'s accessor read
/// `type metadata accessor for Swift.Array(0)`, the request alone, which
/// is the call a non-generic type's accessor makes (libSwiftSyntax,
/// `SyntaxCollection.insert(contentsOf:at:)`).
@Test func aNestedMetadataAccessorKeepsItsKeyArguments() {
    func strip(_ text: String) -> String { DisassembledFunction.strippingNestedPlumbing(text) }
    #expect(strip("g(type metadata accessor for Swift.Array(0, type metadata for A), x)")
            == "g(type metadata accessor for Swift.Array(0, type metadata for A), x)")
    #expect(strip("let r0 = M.T.init(self: type metadata accessor for M.Box(0, type metadata for A), ?)")
            == "let r0 = M.T.init(self: type metadata accessor for M.Box(0, type metadata for A), ?)")
    // Any other call still loses its trailing metadata.
    #expect(strip("g(f(a, type metadata for A), x)") == "g(f(a), x)")
}

/// anymeta.swift: the cast to a struct of this module is `swift_dynamicCast`
/// with five operands. Its target is the struct's metadata, named by its
/// symbol, so the call reads as the conditional cast it is; while the
/// address printed raw it stayed the runtime call. The source type, an
/// address the instructions build, never reads as an empty group.
@Test func aCastFromAnyKeepsItsSourceMetadataIfPresent() async throws {
    let path = "Fixtures/Sample/libAnyMeta.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let asCol = try #require(functions.first { $0.displayName.hasPrefix("AnyMeta.asCol(") })
    for view in [asCol.renderStructured(), asCol.renderPseudo()] {
        #expect(view.contains("((local_30 as? AnyMeta.Col) != nil)"), Comment(rawValue: view))
        #expect(!view.contains(", (), "), Comment(rawValue: view))
    }
    let asInt = try #require(functions.first { $0.displayName.hasPrefix("AnyMeta.asInt(") }).renderStructured()
    #expect(asInt.contains("as? Swift.Int)"), Comment(rawValue: asInt))
}
