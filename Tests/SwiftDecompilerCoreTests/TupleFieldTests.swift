import Foundation
import Testing
@testable import SwiftDecompilerCore

/// tuplefield.swift states each body's behaviour.
private let levels = ["Onone", "O", "Osize"]

/// A tuple's storage on its own: each element at the next multiple of its
/// alignment, a nested tuple at its own alignment and counted by its size,
/// not its stride. Anything that is no fixed scalar has no storage here.
@Test func aTupleOfFixedScalarsHasItsStorage() throws {
    func size(_ type: String) -> Int? { SwiftLowering.tupleStorage(of: type)?.size }
    #expect(size("(Swift.Int, Swift.Double)") == 16)
    #expect(size("(a: Swift.Int, b: Swift.Int)") == 16)
    #expect(size("(Swift.Int32, Swift.Int32)") == 8)
    #expect(size("(Swift.Int, (Swift.Int, Swift.Int))") == 24)
    #expect(size("(Swift.Int8, Swift.Int64)") == 16)
    #expect(size("(Swift.Int64, Swift.Int8)") == 9)
    #expect(size("((Swift.Int64, Swift.Int8), Swift.Int8)") == 10)
    #expect(size("(Swift.Float, Swift.Float)") == 8)
    #expect(size("(Swift.Int, Swift.Int, Swift.Int)") == 24)
    for type in ["(Swift.Int, Swift.Optional<Swift.Int>)", "(TupleField.Ref, Swift.Int)", "(Swift.Int, Swift.String)",
                 "(Swift.Int, ())", "(Swift.Int, (Swift.Int) -> Swift.Int)", "(Swift.Int, A)",
                 "(Swift.Int) -> Swift.Int", "(Swift.Int, Swift.Int) -> (Swift.Int, Swift.Int)",
                 "Swift.Optional<(Swift.Int, Swift.Int)>"] {
        #expect(SwiftLowering.tupleStorage(of: type) == nil, "\(type)")
    }
    // (Int8, Int64): the Int64 is aligned to 8.
    let padded = try #require(SwiftLowering.tupleStorage(of: "(Swift.Int8, Swift.Int64)"))
    #expect(padded.leaves.map(\.offset) == [0, 8] && padded.leaves.map(\.bytes) == [1, 8] && padded.alignment == 8)
    // ((Int64, Int8), Int8): the outer Int8 follows the inner size, 9.
    let nest = try #require(SwiftLowering.tupleStorage(of: "((Swift.Int64, Swift.Int8), Swift.Int8)"))
    #expect(nest.leaves.map(\.offset) == [0, 8, 9])
    #expect(nest.leaves.map(\.path) == [["0", "0"], ["0", "1"], ["1"]])
    // A Double is in the floating bank, an Int16 is two bytes at 2.
    let mixed = try #require(SwiftLowering.tupleStorage(of: "(Swift.Int8, Swift.Int16, Swift.Double, Swift.Float)"))
    #expect(mixed.leaves.map(\.offset) == [0, 2, 8, 16] && mixed.leaves.map(\.isFloat) == [false, false, true, true])
    #expect(mixed.size == 20 && mixed.alignment == 8)
    // A nested tuple starts at a multiple of its own alignment and gives
    // that alignment to the tuple around it.
    let inner = try #require(SwiftLowering.tupleStorage(of: "(Swift.Int8, (Swift.Int64, Swift.Int8))"))
    #expect(inner.leaves.map(\.offset) == [0, 8, 16] && inner.size == 17)
    #expect(nest.alignment == 8)
    // Eight tuples deep is read, nine is not.
    func nested(_ levels: Int) -> String {
        (1 ..< levels).reduce("(Swift.Int, Swift.Int)") { type, _ in "(Swift.Int, \(type))" }
    }
    #expect(size(nested(SwiftLowering.maximumFieldPathDepth)) == 8 * (SwiftLowering.maximumFieldPathDepth + 1))
    #expect(size(nested(SwiftLowering.maximumFieldPathDepth + 1)) == nil)
}

/// The struct's registers on its own, from a hand-built layout: a tuple
/// field's scalars sit at the field's offset, and a field whose bytes or
/// offset disagree with the tuple's derived storage places nothing.
@Test func aTupleFieldIsPlacedOnlyWhereTheLayoutAgrees() {
    func registers(_ fields: [(Int, Int, String, String)]) -> [SwiftLowering.ValueRegister]? {
        let map = FieldMap(
            typeName: "M.S", instanceSize: fields.map { $0.0 + $0.1 }.max() ?? 0,
            fields: fields.map { (offset: $0.0, bytes: $0.1, name: $0.2, typeEncoding: "") }
        ).withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields.map { ($0.2, $0.3) }))
        return SwiftLowering.directValueRegisters(of: "M.S", fieldMaps: ["M.S": map])
    }
    typealias Register = SwiftLowering.ValueRegister
    // An Int, then the tuple's Int and Double at 8 and 16.
    #expect(registers([(0, 8, "a", "Swift.Int"), (8, 16, "pair", "(Swift.Int, Swift.Double)")]) == [
        Register(begin: 0, end: 8, isFloat: false), Register(begin: 8, end: 16, isFloat: false),
        Register(begin: 16, end: 24, isFloat: true),
    ])
    // The image gives the field 24 bytes and the printed tuple is 16.
    #expect(registers([(0, 24, "pair", "(Swift.Int, Swift.Int)")]) == nil)
    // Two Int16 belong at an even offset.
    #expect(registers([(0, 1, "a", "Swift.Int8"), (2, 4, "pair", "(Swift.Int16, Swift.Int16)")]) == [
        Register(begin: 0, end: 6, isFloat: false),
    ])
    #expect(registers([(0, 1, "a", "Swift.Int8"), (1, 4, "pair", "(Swift.Int16, Swift.Int16)")]) == nil)
}

/// A struct with a stored tuple field passed directly places its scalars,
/// so the formal after it is read from the right register. Unplaced, the
/// struct took every later formal with it: `halves(_: H, _ k: Int)`
/// returns `k &* 5` and read `return ?`.
@Test(arguments: levels)
func aStructWithATupleFieldPlacesTheFormalAfterItIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libTupleField.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ name: String) throws -> String {
        try #require(functions.first {
            $0.displayName.hasPrefix("TupleField.\(name)(") || $0.displayName.hasPrefix("TupleField.\(name)<")
        }, "no \(name)").renderStructured()
    }
    let optimized = level != "Onone"
    // k * 5 and k * 7: the Int is x1, after H's one word and T's x0.
    #expect(try body("halves").contains(optimized ? "return (arg1 + (arg1 << 2))" : "return (5 * arg1)"))
    #expect(try body("second").contains(optimized ? "return ((arg1 << 3) - arg1)" : "return (7 * arg1)"))
    // Q's k is its third word and the Int the fourth.
    #expect(try body("packedNest").contains("return ((arg0.k + arg1) + 111)"))
    // F's two Floats are s0 and s1, its Int32 w0.
    let floats = try body("floats")
    #expect(floats.contains("arg0.k") && floats.contains("arg1") && floats.contains("+ 113)"), Comment(rawValue: floats))
    // The call passes T's two scalars and then the 9.
    #expect(try body("caller").contains("return (TupleField.first(?, 9) + 135)"))
    // Not placed: an Optional, a reference, a String, an empty, a closure
    // and a generic element, and a struct passed by address.
    for name in ["optional", "reference", "stringy", "empty", "closure", "generic"] {
        let text = try body(name)
        #expect(text.contains("return ?"), "\(level) \(name):\n\(text)")
    }
    // Control without a tuple.
    #expect(try body("plain").contains("return ((arg0.a + arg1) + 127)"))
}
