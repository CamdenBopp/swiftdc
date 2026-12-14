import Foundation
import Testing
@testable import SwiftDecompilerCore

private let genericMetatypeCastImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libGenericMetatypeCast.\($0).dylib" }

/// genericmetatypecast.swift at three levels. `t is Array<T>.Type` calls the
/// Array accessor with the request and T (`mov x0, #0; mov x1, x2; bl
/// $sSaMa`) and casts to its result. The display strip took T off the
/// accessor's call as generic plumbing, and `accessor for Swift.Array(0)`
/// read like a non-generic type's: the cast rendered `as? Swift.Array.Type`,
/// a type the program does not have. The cast now stays the runtime call.
@Test(arguments: genericMetatypeCastImages)
func aMetatypeCastToAGenericSystemTypeIsNotNamedIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func function(_ name: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName.hasPrefix("GenericMetatypeCast.\(name)") }, "no \(name)")
    }
    for name in ["isArrayOf<", "asOptionalOf<"] {
        let target = try function(name)
        for text in [target.renderStructured(), target.renderPseudo(), target.render()] {
            #expect(!text.contains("Swift.Array.Type") && !text.contains("Swift.Optional.Type"), Comment(rawValue: text))
        }
    }
    let listing = try function("isArrayOf<").render()
    #expect(listing.contains("type metadata accessor for Swift.Array(0, type metadata for A)"), Comment(rawValue: listing))
    // A system type with no key arguments is still its name.
    let keyPath = try function("isKeyPath(").renderStructured()
    #expect(keyPath.contains("(arg0 as? Swift.AnyKeyPath.Type)"), Comment(rawValue: keyPath))
}

/// The name on its own: a system type the table gives key arguments is not
/// named from a request alone; one with none, and a type the table does
/// not know, still are.
@Test func aRequestAloneNamesNoGenericSystemType() {
    #expect(DisassembledFunction.swiftTypeName(fromMetadata: "type metadata accessor for Swift.Array(0)") == nil)
    #expect(DisassembledFunction.swiftTypeName(fromMetadata: "type metadata accessor for Swift.Dictionary(0)") == nil)
    #expect(DisassembledFunction.swiftTypeName(fromMetadata: "type metadata accessor for Swift.AnyKeyPath(0)") == "Swift.AnyKeyPath")
    #expect(DisassembledFunction.swiftTypeName(fromMetadata: "type metadata accessor for Cast.Plain(0)") == "Cast.Plain")
}
