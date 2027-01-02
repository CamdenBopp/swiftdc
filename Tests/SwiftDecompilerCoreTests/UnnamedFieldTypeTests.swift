import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A field's resolved type is kept by the field's name. With reflection
/// names off every record has the empty name, so the last record's type
/// stood for every field: `Box { a: Int8; p: Int; tint: Color }` listed
/// `+0x10 1B : NoNames.Color` for the Int8, and the lowering read each
/// field's type from that one entry.
@Test func aFieldWithNoNameHasNoTypeOfAnotherFieldIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libNoNames.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let machO = try BinaryLoader.load(path: path)
        let maps = try await withStableDependencies { try FieldMapBuilder.build(in: machO) }
        func typeText(_ map: FieldMap, at offset: Int) throws -> String {
            let field = try #require(map.fields.first { $0.offset == offset })
            return FieldMap.printableTypeName(mangled: field.typeMangledName, resolved: map.fieldTypeNames[field.name])
        }
        let box = try #require(maps["NoNames.Box"])
        #expect(box.fieldTypeNames[""] == nil)
        // The Int8's record is a symbolic reference nothing here resolved:
        // `?`, not the `Color` of the field at +0x20.
        #expect(try typeText(box, at: 0x10) == "?")
        // A type its record spells out needs no table.
        #expect(try typeText(box, at: 0x18) == "Si")
        // `P { a: Int32; b: Double; c: Int32 }`: no field's type is read
        // from another's record, so its register layout is not claimed.
        let p = try #require(maps["NoNames.P"])
        #expect(p.fieldTypeNames.isEmpty)
        #expect(try typeText(p, at: 0) == "?")
        #expect(try typeText(p, at: 8) == "Sd")
        #expect(p.mixedScalarFieldBanksInRegisters == nil)
    }
}
