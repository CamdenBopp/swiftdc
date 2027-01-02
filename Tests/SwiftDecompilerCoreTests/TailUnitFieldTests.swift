import Foundation
import SwiftLayout
import Testing
@testable import SwiftDecompilerCore

/// A struct is lowered by bytes, not by fields: integers in one 8-byte
/// unit are one register. When the layout stops early, the unit of the
/// last trusted field may hold bytes nothing here describes. `SS { lo:
/// Int32; r: ClosedRange<Int8> }` is one register, and `Int(r.upperBound)`
/// read `(self.lo << 16) >>ˢ 56`, bits 40..47 of an Int32.

@Test func theLastUnitOfALayoutThatStoppedEarlyMustBeWhole() {
    // Complete: every byte is a field's or padding.
    #expect(FieldMap.lastUnitIsWhole([(0, 4)], stoppedEarly: false))
    #expect(FieldMap.lastUnitIsWhole([], stoppedEarly: false))
    // Stopped after an Int32: bytes 4..<8 are unknown.
    #expect(!FieldMap.lastUnitIsWhole([(0, 4)], stoppedEarly: true))
    #expect(!FieldMap.lastUnitIsWhole([(0, 8), (8, 1)], stoppedEarly: true))
    // Stopped on a unit boundary: the unknown bytes start a new register.
    #expect(FieldMap.lastUnitIsWhole([(0, 8)], stoppedEarly: true))
    #expect(FieldMap.lastUnitIsWhole([(0, 4), (8, 8)], stoppedEarly: true))
    #expect(FieldMap.lastUnitIsWhole([(0, 4), (4, 4)], stoppedEarly: true))
    #expect(FieldMap.lastUnitIsWhole([], stoppedEarly: true))
}

@Test func aFieldSharingItsUnitWithUnknownBytesIsNotARegister() {
    func entry(_ name: String, _ offset: Int, _ type: String, _ size: Int) -> FieldLayoutEntry {
        FieldLayoutEntry(fieldName: name, offset: offset, typeMangledName: type,
            layout: StaticTypeLayout(size: size, stride: size, alignmentMask: size - 1,
                extraInhabitantCount: 0, isBitwiseTakable: true), resolution: .computed)
    }
    func tail(at offset: Int) -> FieldLayoutEntry {
        FieldLayoutEntry(fieldName: "r", offset: offset, typeMangledName: "Foreign",
                         layout: nil, resolution: .unknown(reason: .resilientFieldUnresolved))
    }
    func banks(_ fields: [FieldLayoutEntry], size: Int) -> [Int]? {
        var map = FieldMap(typeName: "SS", layout: AggregateFieldLayout(
            fields: fields, size: size, stride: size, alignment: 8, extraInhabitantCount: 0))
        map.isStruct = true
        return map.mixedScalarFieldBanksInRegisters?.map(\.offset)
    }
    // `SS { lo: Int32; r: ClosedRange<Int8> }`: lo is not alone in x1.
    #expect(banks([entry("lo", 0, "s5Int32V", 4), tail(at: 4)], size: 4) == nil)
    // The same field with nothing after it is.
    #expect(banks([entry("lo", 0, "s5Int32V", 4)], size: 4) == [0])
    // A whole word before the unknown bytes keeps its register, and so
    // does an Int32 in a unit before it.
    #expect(banks([entry("a", 0, "Si", 8), tail(at: 8)], size: 8) == [0])
    #expect(banks([entry("lo", 0, "s5Int32V", 4), entry("a", 8, "Si", 8), tail(at: 16)], size: 16) == [0, 8])
    #expect(banks([entry("a", 0, "Si", 8), entry("lo", 8, "s5Int32V", 4), tail(at: 12)], size: 12) == nil)
}

@Test func aPrefixFieldIsNotTheRegisterItSharesIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libTailUnit.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("TailUnit.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // `Int(r.upperBound) &- k &* 79` never reads lo.
            let h = try body("SS.h(", flat: flat)
            #expect(!h.contains("self.lo"), Comment(rawValue: h))
            // x1 is lo and r together, so `f` no longer names it either:
            // its low 32 bits are lo, which this rule does not recover.
            let f = try body("SS.f(", flat: flat)
            #expect(!f.contains("self.lo"), Comment(rawValue: f))
            // Whole words before the unknown bytes are their own registers.
            let whole = try body("RS.f(", flat: flat)
            #expect(whole.contains("self.a - (") && whole.contains("self.b"), Comment(rawValue: whole))
        }
    }
}
