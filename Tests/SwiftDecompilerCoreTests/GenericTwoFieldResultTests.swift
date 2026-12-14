import Foundation
import Testing
@testable import SwiftDecompilerCore

private let genericPairImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libGenericTwoField.\($0).dylib" }

/// generictwofield.swift at three levels. A specialization returning
/// `GenericPair<A, A>` hands back a field in each of x0 and x1, and
/// `bl; add x0, x0, x19` read `return (makeGenericPair(arg0) + arg1)` for
/// `makeGenericPair(n).a &+ m`: the first field as the whole call.
@Test(arguments: genericPairImages)
func aGenericStructOfTwoFieldsIsNotItsFirstRegisterIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("GenericTwoField.\(name)(") }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    let specialized = !path.hasSuffix("Onone.dylib")
    for name in ["firstOfGenericPair", "secondOfGenericPair"] {
        for text in try views(name) {
            #expect(!text.contains("FixedWidthInteger>(arg0) + arg1)"), Comment(rawValue: text))
        }
    }
    for text in try views("firstOfGenericPair") {
        #expect(text.contains(specialized ? "return (? + arg1)\n" : "return ?\n"), Comment(rawValue: text))
    }
    for text in try views("secondOfGenericPair") {
        #expect(text.contains("return ?\n"), Comment(rawValue: text))
    }
    // One field is the register: unchanged where the call is specialized.
    guard specialized else { return }
    for text in try views("valueOfGenericOne") {
        #expect(text.contains("GenericTwoField.makeGenericOne<A where A: Swift.FixedWidthInteger>(arg0) + arg1)"),
                Comment(rawValue: text))
    }
}

/// The count of fields on its own: a struct, generic, with more than one
/// field record, named with its arguments.
@Test func onlyAGenericStructOfSeveralFieldsIsCounted() {
    func map(_ fields: [String], isStruct: Bool = true, isGeneric: Bool = true) -> FieldMap {
        var map = FieldMap(typeName: "M.T", instanceSize: 0, fields: [])
        map.isStruct = isStruct
        map.isGeneric = isGeneric
        return map.withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields.map { ($0, "A") }))
    }
    func counted(_ type: String, _ map: FieldMap) -> Bool {
        Disassembler.isGenericStructOfSeveralFields(type, fieldMaps: ["M.T": map])
    }
    #expect(counted("M.T<A, A>", map(["a", "b"])))
    #expect(!counted("M.T<A>", map(["a"])))
    #expect(!counted("M.T<A, A>", map(["a", "b"], isStruct: false)))
    #expect(!counted("M.T<A, A>", map(["a", "b"], isGeneric: false)))
    #expect(!counted("M.U<A, A>", map(["a", "b"])))
    #expect(!counted("M.T", map(["a", "b"])))
    // A type nested in a generic one is another type.
    #expect(!counted("M.T<A>.Inner", map(["a", "b"])))
    #expect(!counted("M.T<A>.Inner<B>", map(["a", "b"])))
    #expect(counted("M.T<M.T<A, A>, Swift.Int>", map(["a", "b"])))
}
