import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L03-b. A struct whose whole value is a one-field struct travels
/// as that field's one register. Only a field that was itself a scalar was
/// seeded, so `read(_ o: Outer, _ k: UInt64)`, `o.i.n &- k`, rendered
/// `return ?`. nestedfield.swift states each function's true result.
private let unoptimized = "libNestedField.dylib"
private let images = [unoptimized, "libNestedField.opt.dylib", "libNestedField.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("NestedField.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The register is named by the whole path down to its scalar, in either
/// bank and at any depth, and the formal after it keeps its own register.
@Test(arguments: images)
func aWrappedScalarIsNamedByItsPathIfPresent(image: String) async throws {
    guard let read = try await text("read", in: image) else { return }
    #expect(read == "return (arg0.i.n - arg1)")
    #expect(try await text("readReal", in: image) == "return (arg0.r.d - arg1)")
    #expect(try await text("readDeep", in: image) == "return (arg1 * arg0.o.i.n)")
    // As a receiver the same word is the wrapper field, minus the formal.
    #expect(try await text("Outer.less", in: image) == "return (self.i - arg0)")
    if image == unoptimized {
        // A reference under a wrapper is a word; an integer wrapper beside
        // a float wrapper keeps its own register.
        #expect(try await text("addressOf", in: image) == "return (arg0.r.b + arg1)")
        #expect(try await text("readMixed", in: image) == "return (arg0.i.n + arg1)")
    }
}

/// Two fields sharing one register are no single field, and the memory
/// behind a wrapped reference is not proven: neither is named.
@Test(arguments: images)
func aSharedRegisterOrPointeeIsNotNamedIfPresent(image: String) async throws {
    guard let two = try await text("readTwo", in: image) else { return }
    #expect(two == "return ?")
    // At -Onone its copies of the wrapper above a passed address are
    // counted as not shown.
    #expect(try await text("readRef", in: image)
        == (image == unoptimized ? "// 4 stores not shown and not explained (see swiftdc audit)\nreturn ?" : "return ?"))
}

/// The path itself, on hand-built layouts.
@Test func aFieldPathFollowsOnlyExactSingleFieldWrappers() {
    func map(_ name: String, _ fields: [(Int, Int, String, String)], generic: Bool = false) -> FieldMap {
        var map = FieldMap(
            typeName: name, instanceSize: fields.map { $0.0 + $0.1 }.max() ?? 0,
            fields: fields.map { (offset: $0.0, bytes: $0.1, name: $0.2, typeEncoding: "") }
        ).withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields.map { ($0.2, $0.3) }))
        map.isGeneric = generic
        return map
    }
    let inner = map("M.Inner", [(0, 8, "n", "Swift.UInt64")])
    let outer = map("M.Outer", [(0, 8, "i", "M.Inner")])
    let deep = map("M.Deep", [(0, 8, "o", "M.Outer")])
    let two = map("M.Two", [(0, 4, "a", "Swift.UInt32"), (4, 4, "b", "Swift.UInt32")])
    let holder = map("M.Holder", [(0, 8, "t", "M.Two")])
    let pair = map("M.Pair", [(0, 8, "x", "M.Inner"), (8, 8, "y", "Swift.Double")])
    let loop = map("M.Loop", [(0, 8, "next", "M.Loop")])
    let generic = map("M.G", [(0, 8, "n", "Swift.UInt64")], generic: true)
    let overG = map("M.OverG", [(0, 8, "g", "M.G")])
    let boxed = map("M.Box", [(16, 8, "v", "Swift.Int")])
    let overBox = map("M.OverBox", [(0, 8, "b", "M.Box")])
    let overClassLayout = map("M.OverLayout", [(0, 8, "c", "M.Klass")])
    let klass = map("M.Klass", [(0, 8, "v", "Swift.Int")])
    let odd = map("M.Odd", [(8, 8, "z", "Swift.Int")])
    let overOdd = map("M.OverOdd", [(0, 8, "o", "M.Odd")])
    let maps = Dictionary(uniqueKeysWithValues: [inner, outer, deep, two, holder, pair, loop, generic, overG,
                                                 boxed, overBox, klass, overClassLayout, odd, overOdd].map { ($0.typeName, $0) })
    let classes = ClassTypeIndex(qualifiedClassNames: ["M.Box", "M.Klass"])
    func path(_ map: FieldMap, _ offset: Int = 0, _ bytes: Int = 8) -> [String]? {
        SwiftLowering.scalarFieldPath(in: map, offset: offset, bytes: bytes, fieldMaps: maps,
                                      enumCaseIndex: EnumCaseIndex(), classTypeIndex: classes)
    }
    #expect(path(inner) == ["n"])
    #expect(path(outer) == ["i", "n"])
    #expect(path(deep) == ["o", "i", "n"])
    #expect(path(pair) == ["x", "n"])
    #expect(path(pair, 8) == ["y"])
    // A class-typed field is one word and ends the path there: its map is
    // its instance's, which is never descended into.
    #expect(path(overBox) == ["b"])
    #expect(path(overClassLayout) == ["c"])
    // Two fields in the register, a part of a field, bytes no field has.
    #expect(path(holder) == nil)
    #expect(path(two, 0, 8) == nil)
    #expect(path(outer, 0, 4) == nil)
    #expect(path(outer, 8) == nil)
    // The wrapper's bytes are the inner type's from its start: a field
    // further in is not at them.
    #expect(path(overOdd) == nil)
    // A recursive or generic inner layout.
    #expect(path(loop) == nil)
    #expect(path(overG) == nil)
}
