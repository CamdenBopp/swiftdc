import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L08-b. Apple arm64 packs each stack argument at the next offset
/// its own size aligns, so behind eight Ints a UInt8, a UInt16, a UInt32
/// and a UInt8 are at sp, sp + 2, sp + 4 and sp + 8. A call's stack
/// arguments were read only from stores at multiples of eight, and
/// `packed(1, …, 8, p, q, r, s)` rendered `(…, (arg0 & 255), ?, ?, ?)`.
/// packedstackargs.swift states each call.
private let images = ["libPackedStackArgs.dylib", "libPackedStackArgs.opt.dylib", "libPackedStackArgs.size.dylib"]

@Test(arguments: images)
func aNarrowStackArgumentIsReadFromItsOwnStoreIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func call(_ name: String) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("PackedStackArgs.\(name)(") }, "\(name) in \(image)")
        return try #require(function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.hasPrefix("return PackedStackArgs.") }, "\(name) in \(image)")
    }
    let registers = "1, 2, 3, 4, 5, 6, 7, 8"
    #expect(try call("callPacked") == "return PackedStackArgs.packed(\(registers), (arg0 & 255), (arg1 & 0xffff), (arg2 & 0xffffffff), (arg3 & 255))")
    // The Int behind the narrow three is at sp + 8, as it always was.
    #expect(try call("callAligned") == "return PackedStackArgs.aligned(\(registers), (arg0 & 255), (arg1 & 0xffff), (arg2 & 0xffffffff), arg3)")
    // A hole no store fills does not hide the argument after it.
    #expect(try call("callHoled") == "return PackedStackArgs.holed(\(registers), (arg0 & 255), (arg1 & 0xffffffff))")
    // Two constant UInt16s: unoptimized, a store each; optimized, one
    // four-byte store writes both and neither is read from it.
    #expect(try call("callHalves") == "return PackedStackArgs.halves(\(registers), (arg0 & 0xffffffff), "
        + (image == "libPackedStackArgs.dylib" ? "0x1111, 0x2222)" : "?, ?)"))
}

/// The reader on its own: slots at multiples of eight, and stores that
/// begin inside one.
@Test func aPackedWordNeedsAStoreAtItsOffsetOfItsWidth() {
    func layout(_ types: [String]) -> Disassembler.SwiftArgumentLayout {
        Disassembler.SwiftArgumentLayout(slots: [], stack: types.map { ($0, .integer) }, splitStackSizes: [])
    }
    func value(_ n: UInt64) -> AbstractValue { .immediate(n) }
    func packed(_ entries: [Int: (UInt64, Int)]) -> [Int: PackedStackArgument] {
        entries.mapValues { PackedStackArgument(value: value($0.0), bytes: $0.1) }
    }
    func read(_ types: [String], slots: [(UInt64, Int)], _ inside: [Int: (UInt64, Int)]) -> [[AbstractValue]?] {
        Disassembler.stackParameterWords(layout(types), stackArguments: slots.map { value($0.0) },
                                         widths: slots.map(\.1), packed: packed(inside))
    }
    let narrow = ["Swift.UInt8", "Swift.UInt16", "Swift.UInt32", "Swift.UInt8"]
    // sp: 1 byte; sp + 2: 2; sp + 4: 4; sp + 8: 1.
    #expect(read(narrow, slots: [(0x12, 1), (0x9a, 1)], [2: (0x3456, 2), 4: (0x789a, 4)])
        == [[value(0x12)], [value(0x3456)], [value(0x789a)], [value(0x9a)]])
    // A hole: the UInt32 is at sp + 4 whatever is, or is not, before it.
    #expect(read(["Swift.UInt8", "Swift.UInt32"], slots: [(1, 1)], [4: (7, 4)]) == [[value(1)], [value(7)]])
    // A store of another width at the offset is not the parameter, and
    // nothing after it is read: the offsets are no longer proven.
    let wide = read(narrow, slots: [(0x12, 1), (0x9a, 1)], [2: (0x3456, 4), 4: (0x789a, 4)])
    #expect(wide[0] == [value(0x12)] && wide[1] == nil && wide[2] == nil && wide[3] == nil)
    // No store at the offset, and a store only at another one.
    #expect(read(narrow, slots: [(0x12, 1), (0x9a, 1)], [4: (0x789a, 4)])[1] == nil)
    #expect(read(["Swift.UInt8", "Swift.UInt16"], slots: [(1, 1)], [1: (5, 2)])[1] == nil)
    // Two UInt16s behind a UInt32, written by one four-byte store.
    let halves = read(["Swift.UInt32", "Swift.UInt16", "Swift.UInt16"], slots: [(9, 4)], [4: (0x2222_1111, 4)])
    #expect(halves[0] == [value(9)] && halves[1] == nil && halves[2] == nil)
}
