import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An image built with reflection names off keeps each field's offset and
/// type and writes 0 for its name, which reads as the empty string.
/// `Double(a) + b + Double(c)` read `self. + Double(self. …) + Double(self.
/// …)`, three different fields under one empty name, a store `self. = …`
/// and an entry binding `let entry_self_8 = self.`.

@Test func anAccessToAFieldWithNoNameIsNotNamed() {
    let unnamed = Result<FieldHit, FieldLookupFailure>.failure(.noLayout(reason: FieldMap.unnamedFieldReason))
    let map = FieldMap(typeName: "P", instanceSize: 32, fields: [(0, 4, "", "i"), (8, 8, "b", "d"), (16, 8, "c", "q"), (24, 8, "", "q")])
    #expect(map.lookup(offset: 0, bytes: 4) == unnamed)
    #expect(map.lookup(offset: 0, bytes: 1) == unnamed)
    #expect(map.lookup(offset: 24, bytes: 8) == unnamed)
    // A span that takes in an unnamed field names none of its fields.
    #expect(map.lookup(offset: 16, bytes: 16) == unnamed)
    // The named fields beside them are named as before.
    #expect(map.lookup(offset: 8, bytes: 8) == .success(.whole(name: "b", typeMangledName: "d")))
    #expect(map.lookup(offset: 8, bytes: 16) == .success(.spans(names: ["b", "c"])))
    // Padding is still padding: the two causes keep their own reasons.
    #expect(map.lookup(offset: 4, bytes: 4) == .failure(.padding))
}

@Test func aFieldWithNoNameBindsNoEntrySnapshot() {
    func bindings(_ first: String, _ second: String) -> [Instruction.EntrySnapshotBinding] {
        var map = FieldMap(typeName: "Pair", instanceSize: 16, fields: [(0, 8, first, "Si"), (8, 8, second, "Si")])
        map.isStruct = true
        let entry = MethodEntryConvention.swiftValueInstance(
            seededRegisters: ["x0": .selfFieldValue(offset: 0), "x1": .selfFieldValue(offset: 8)])
        return Disassembler.entrySnapshotBindings(entry: entry, fieldMap: map)
    }
    #expect(bindings("x", "y").map(\.expression) == ["self.x", "self.y"])
    #expect(bindings("", "y").map(\.expression) == ["self.y"])
    #expect(bindings("", "").isEmpty)
}

/// Whether `text` prints `prefix` with no name after it.
private func printsNoNameAfter(_ prefix: String, in text: String) -> Bool {
    var search = text.startIndex..<text.endIndex
    while let found = text.range(of: prefix, range: search) {
        guard found.upperBound < text.endIndex else { return true }
        let next = text[found.upperBound]
        if !(next.isLetter || next.isNumber || next == "_" || next == "`") { return true }
        search = found.upperBound..<text.endIndex
    }
    return false
}

@Test func anUnnamedFieldIsNotPrintedAsAnEmptyNameIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libNoNames.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("NoNames.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        // `last(_:)` and `Box.first()` are folded with a getter at -O and
        // -Osize and have no body of their own there.
        let names = ["P.sum(", "Pair.total(", "Box.paint("] + (level == "Onone" ? ["last(", "Box.first("] : [])
        for flat in [false, true] {
            for name in names {
                let text = try body(name, flat: flat)
                #expect(!printsNoNameAfter("self.", in: text), Comment(rawValue: text))
                #expect(!printsNoNameAfter("arg0.", in: text), Comment(rawValue: text))
            }
        }
        // The listing's notes are the same facts: `add x0, x20, #0x20` read
        // `&self.`.
        let paint = try #require(functions.first { $0.demangledName?.hasPrefix("NoNames.Box.paint(") == true })
        #expect(!printsNoNameAfter("self.", in: paint.render()), Comment(rawValue: paint.render()))
    }
}
