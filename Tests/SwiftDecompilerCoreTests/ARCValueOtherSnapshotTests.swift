import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test(arguments: [
    "Fixtures/Sample/libARCSnapshotOther.Onone.dylib",
    "Fixtures/Sample/libARCSnapshotOther.O.dylib",
    "Fixtures/Sample/libARCSnapshotOther.Osize.dylib",
])
func otherScalarValueSelfFieldsKeepTheirEntryValuesIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(!FixturePresenceTests.enforcingFixturePresence, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "Snapshot")
    }
    let bodies = Dictionary(uniqueKeysWithValues: functions.map {
        ($0.displayName, [($0.renderPseudo()), ($0.renderStructured())])
    })
    for (symbol, binding) in [
        ("SnapshotDouble.adjusted", "let entry_self_8 = self.rate"),
        ("SnapshotBool.read", "let entry_self_0 = self.flag"),
        ("SnapshotNarrow.add", "let entry_self_0 = self.part"),
    ] {
        let body = try #require(bodies.first { $0.key.contains(symbol) }?.value)
        for render in body {
            #expect(render.contains(binding), "\(path) \(symbol): \(render)")
            #expect(render.contains("return ") && render.contains("entry_self_"),
                    "\(path) \(symbol): \(render)")
            #expect(!render.contains("return ?"), "\(path) \(symbol): \(render)")
        }
    }
}

@Test func onlySeparatelySeededScalarStructFieldsGetEntryBindings() {
    let first = AbstractValue.selfFieldValue(offset: 0)
    let second = AbstractValue.selfFieldValue(offset: 8)
    var mixed = FieldMap(typeName: "M.Mixed", instanceSize: 16,
                         fields: [(0, 8, "count", "Si"), (8, 8, "rate", "Sd")])
    mixed.isStruct = true
    let both = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x0": first, "v0": second])
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: mixed).map(\.statement)
            == ["let entry_self_0 = self.count", "let entry_self_8 = self.rate"])
    let one = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x0": first])
    #expect(Disassembler.entrySnapshotBindings(entry: one, fieldMap: mixed).map(\.offset) == [0])

    var narrow = FieldMap(typeName: "M.Narrow", instanceSize: 16,
                          fields: [(0, 4, "part", "s5Int32V"), (8, 8, "stamp", "Si")])
    narrow.isStruct = true
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: narrow).map(\.offset) == [0, 8])
    var packed = FieldMap(typeName: "M.Packed", instanceSize: 2,
                          fields: [(0, 1, "a", "Sb"), (1, 1, "b", "Sb")])
    packed.isStruct = true
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: packed).isEmpty)
    mixed.isStruct = false
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: mixed).isEmpty)
    mixed.isStruct = true
    mixed.mayBeResilient = true
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: mixed).isEmpty)
}
