import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test func consumingValueSelfSnapshotsSurviveDeinitWithoutClaimingCurrentFieldIfPresent() async throws {
    let oracle = "Fixtures/Sample/arc-value-self-oracle"
    guard FileManager.default.fileExists(atPath: oracle) else { return }
    for level in ["O", "Osize"] {
        let path = "Fixtures/Sample/libARCValueSelf.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: oracle)
        process.arguments = [URL(fileURLWithPath: path).path]
        process.standardOutput = output
        try process.run()
        let native = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "\(path): \(native)")
        #expect(native.contains("total=17; difference=-1; changed=12; branched=(7,7); valid=1"))

        try await withStableDependencies {
            let disassembler = Disassembler()
            let all = try await disassembler.disassemble(path: path)
            let filtered = try await disassembler.disassemble(path: path, functionFilter: "SnapshotLedger.")
            let image = try BinaryLoader.load(path: path)
            let streamed: [DisassembledFunction] = await disassembler.disassembleStreaming(machO: image, transform: { $0 })
            for functions in [all, filtered, streamed] {
                for method in ["total", "difference", "changed", "branched"] {
                    let function = try #require(functions.first { $0.displayName.contains("SnapshotLedger.\(method)(") })
                    let first = try #require(function.instructions.first)
                    #expect(first.annotation?.contains("entry-snapshot=entry_self_0:self.first") == true)
                    #expect(first.facts.entrySnapshotBindings.contains { $0.name == "entry_self_0" })
                    for render in [function.renderPseudo(), function.renderStructured()] {
                        #expect(render.contains("let entry_self_0 = self.first"), "\(path): \(render)")
                        #expect(render.contains("return ") && render.contains("entry_self_0"), "\(path): \(render)")
                        #expect(!render.contains("return ?"), "\(path): \(render)")
                        if method == "changed" {
                            #expect(!render.contains("return (self.first + arg0)"), "old self.first is a snapshot: \(render)")
                        } else {
                            #expect(render.contains("let entry_self_8 = self.second"), "\(path): \(render)")
                        }
                    }
                }
            }
        }
    }
}

/// arc_value_self_snapshot.swift at three levels, each method's whole
/// result. `changed` returns the entry `first` plus its replacement:
/// `self.first` there would name the replacement twice.
@Test(arguments: ["Onone", "O", "Osize"])
func aConsumingMethodReturnsItsEntryFieldsIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libARCValueSelf.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.contains("SnapshotLedger.\(name)(") }, "no \(name)")
            .renderStructured()
    }
    let total = try body("total")
    #expect(total.contains("return ((entry_self_8 * entry_self_0) + arg0)")
        || total.contains("return (arg0 + (entry_self_8 * entry_self_0))"), Comment(rawValue: total))
    #expect(try body("difference").contains("return (entry_self_0 - entry_self_8)"))
    let changed = try body("changed")
    #expect(changed.contains("return (entry_self_0 + arg0)"), Comment(rawValue: changed))
    #expect(!changed.contains("entry_self_8") && !changed.contains("self.first +"), Comment(rawValue: changed))
    let branched = try body("branched")
    #expect(branched.contains("return (entry_self_8 + entry_self_0)")
        || branched.contains("return (entry_self_0 + entry_self_8)"), Comment(rawValue: branched))
    // Before any call the field is still spelled as the field.
    #expect(branched.contains("ARCSnapshot.record(self.first)"), Comment(rawValue: branched))
}

/// The two guards on their own. A field with no binding has no name to
/// keep, and whatever holds it is forgotten whole; an entry that seeds no
/// field binds none.
@Test func onlyASeededWordFieldKeepsItsEntryValue() {
    let first = AbstractValue.selfFieldValue(offset: 0), second = AbstractValue.selfFieldValue(offset: 8)
    #expect(ValueTracer.entrySnapshot(first, offsets: [0]) == .entrySelfFieldValue(offset: 0))
    #expect(ValueTracer.entrySnapshot(second, offsets: [0]) == nil)
    #expect(ValueTracer.entrySnapshot(.binary(.add, first, second), offsets: [0]) == nil)
    #expect(ValueTracer.entrySnapshot(.binary(.add, first, second), offsets: [0, 8])
        == .binary(.add, .entrySelfFieldValue(offset: 0), .entrySelfFieldValue(offset: 8)))

    let map = FieldMap(typeName: "M.Pair", instanceSize: 16, fields: [(0, 8, "a", "Si"), (8, 8, "b", "Si")])
    let both = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x0": first, "x1": second])
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: map).map(\.statement)
        == ["let entry_self_0 = self.a", "let entry_self_8 = self.b"])
    // Only `a` is in a register.
    let one = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x0": first])
    #expect(Disassembler.entrySnapshotBindings(entry: one, fieldMap: map).map(\.offset) == [0])
    // A static method's entry: the metatype in x20, no field anywhere.
    let metatype = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x20": .selfIsaSnapshot, "x0": .argument(0)])
    #expect(Disassembler.entrySnapshotBindings(entry: metatype, fieldMap: map).isEmpty)
    // A Double field is no whole-word integer.
    let mixed = FieldMap(typeName: "M.Mixed", instanceSize: 16, fields: [(0, 8, "a", "Si"), (8, 8, "d", "Sd")])
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: mixed).isEmpty)
    #expect(Disassembler.entrySnapshotBindings(entry: both, fieldMap: nil).isEmpty)
}
