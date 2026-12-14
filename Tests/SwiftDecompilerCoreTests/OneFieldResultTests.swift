import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L07-a. A struct result whose whole value is one scalar field
/// comes back in that field's register, and the register is the field:
/// `make(x).d * 2`, with `struct D { var d: Double }`, rendered `make(arg0)`
/// and `return ?`, the result's v0 being neither the call nor anything
/// named. onefieldresult.swift states each function's result.
private let images = ["libOneFieldResult.dylib", "libOneFieldResult.opt.dylib", "libOneFieldResult.size.dylib"]

private func bodies(in image: String) async throws -> ((String) throws -> String)? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    return { name in
        let function = try #require(functions.first { $0.displayName.hasPrefix("OneFieldResult.\(name)(") }, "\(name) in \(image)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") }.joined(separator: "\n")
    }
}

/// A member read off a call or a bound result: `).d`, `r0.u`.
private func projectsAResult(_ text: String) -> Bool {
    text.contains(#/(\)|\br[0-9]+)\.[a-z]/#)
}

@Test(arguments: images)
func aOneFieldResultIsReadAsItsFieldIfPresent(image: String) async throws {
    guard let body = try await bodies(in: image) else { return }
    let unoptimized = image == "libOneFieldResult.dylib"
    #expect(try body("useF") == "return (OneFieldResult.makeF(arg0).f + Float(1.0))")
    // A wrapper of a one-field struct: the whole path.
    #expect(try body("useWrap") == "return (OneFieldResult.makeWrap(arg0).i.u ^ 6)")
    // Optimized, `x * 2` is `x + x` and `x * 3` is `x + (x << 1)`, on the
    // one bound result.
    #expect(try body("use") == (unoptimized ? "return (OneFieldResult.make(arg0).d * 2.0)"
        : "let r0 = OneFieldResult.make(arg0)\nreturn (r0.d + r0.d)"))
    #expect(try body("useU") == (unoptimized ? "return (3 * OneFieldResult.makeU(arg0).u)"
        : "let r0 = OneFieldResult.makeU(arg0)\nreturn (r0.u + (r0.u << 1))"))
    // Two calls, each field its own call's.
    #expect(try body("both") == "let r0 = OneFieldResult.make(arg0)\nreturn (r0.d - OneFieldResult.make(arg1).d)")
    // The float result leaves nothing of the call in x0.
    let after = try body("gpAfterFloat")
    #expect(after.hasPrefix("OneFieldResult.sink(OneFieldResult.make(arg1).d)"), "\(after)")
    #expect(after.components(separatedBy: "\n").last.map { $0.hasPrefix("return ") && !$0.contains("make") } == true, "\(after)")
    // One word of two, the integer of a mixed pair, a narrow field and a
    // generic one name no field.
    for name in ["useTwo", "useMixed", "useNarrow", "useGen"] {
        let text = try body(name)
        #expect(!projectsAResult(text), "\(image) \(name): \(text)")
    }
    // A branch on the result tests its field. The structurer reads a
    // tested x0 as the call before it, and has to be told.
    let check = try body("check")
    #expect(check.contains("OneFieldResult.makeU(arg0).u ") || check.contains("r0.u "), "\(image): \(check)")
    #expect(!check.contains("makeU(arg0) ") && !check.contains("(r0 "), "\(image): \(check)")
    // Nested past what a render follows: unknown, with no field of it.
    let deep = try body("deep")
    #expect(!projectsAResult(deep) && !deep.contains("?."), "\(image): \(deep)")
    // A scalar result is the whole call.
    let plain = try body("usePlain")
    #expect(plain.contains("OneFieldResult.plain(arg0)") && !projectsAResult(plain), "\(plain)")
}

/// Without reflection metadata no layout is known, and nothing is read as
/// a field.
@Test func aResultOfUnknownLayoutIsNotProjectedIfPresent() async throws {
    guard let body = try await bodies(in: "libOneFieldResult.noreflection.dylib") else { return }
    for name in ["use", "useU", "useF", "useWrap", "both", "gpAfterFloat"] {
        let text = try body(name)
        #expect(!projectsAResult(text), "\(name): \(text)")
    }
}

@Test func onlyAStructOfOneCoveringScalarHasAFieldBank() {
    func map(_ name: String, _ fields: [(Int, Int, String, String)], generic: Bool = false,
             isStruct: Bool = true, resilient: Bool = false) -> FieldMap {
        var map = FieldMap(
            typeName: name, instanceSize: fields.map { $0.0 + $0.1 }.max() ?? 0,
            fields: fields.map { (offset: $0.0, bytes: $0.1, name: $0.2, typeEncoding: "") }
        ).withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields.map { ($0.2, $0.3) }))
        map.isGeneric = generic
        map.isStruct = isStruct
        map.mayBeResilient = resilient
        return map
    }
    let maps = Dictionary(uniqueKeysWithValues: [
        map("Mod.D", [(0, 8, "d", "Swift.Double")]),
        map("Mod.F", [(0, 4, "f", "Swift.Float")]),
        map("Mod.U", [(0, 8, "u", "Swift.UInt64")]),
        map("Mod.Wrap", [(0, 8, "i", "Mod.U")]),
        map("Mod.Two", [(0, 8, "a", "Swift.UInt64"), (8, 8, "b", "Swift.UInt64")]),
        map("Mod.Mixed", [(0, 8, "a", "Swift.UInt64"), (8, 8, "d", "Swift.Double")]),
        map("Mod.Narrow", [(0, 4, "n", "Swift.UInt32")]),
        map("Mod.Gen", [(0, 8, "v", "Swift.UInt64")], generic: true),
        map("Mod.Enum", [(0, 8, "p", "Swift.UInt64")], isStruct: false),
        map("Mod.Resilient", [(0, 8, "r", "Swift.UInt64")], resilient: true),
    ].map { ($0.typeName, $0) })
    func bank(_ type: String) -> ValueTracer.CallResultBank? {
        Disassembler.oneFieldResultBank(type, fieldMaps: maps, enumCaseIndex: EnumCaseIndex(),
                                        classTypeIndex: ClassTypeIndex())
    }
    #expect(bank("Mod.D") == .floatingField(path: "d", bits: 64))
    #expect(bank("Mod.F") == .floatingField(path: "f", bits: 32))
    #expect(bank("Mod.U") == .integerField(path: "u"))
    #expect(bank("Mod.Wrap") == .integerField(path: "i.u"))
    for type in ["Mod.Two", "Mod.Mixed", "Mod.Narrow", "Mod.Gen", "Mod.Enum", "Mod.Resilient", "Mod.Missing"] {
        #expect(bank(type) == nil, "\(type)")
    }
    // Through the signature: the struct's bank, and a scalar's as before.
    func named(_ callee: String) -> ValueTracer.CallResultBank {
        Disassembler.callResultBank(of: callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(),
                                    fieldMaps: maps)
    }
    #expect(named("Mod.make(Swift.Double) -> Mod.D") == .floatingField(path: "d", bits: 64))
    #expect(named("Mod.makeTwo(Swift.UInt64) -> Mod.Two") == .notOneRegister)
    #expect(named("Mod.plain(Swift.UInt64) -> Swift.UInt64") == .integer)

    // The register each bank leaves the field in, and nothing in the other.
    let field = AbstractValue.unary(.resultField("u"), .callResult(0x40))
    #expect(ValueTracer.CallResultBank.integerField(path: "u").integerValue(at: 0x40) == field)
    #expect(ValueTracer.CallResultBank.integerField(path: "u").floatingValue(at: 0x40) == nil)
    #expect(ValueTracer.CallResultBank.floatingField(path: "d", bits: 64).integerValue(at: 0x40) == .unknown)
    #expect(ValueTracer.CallResultBank.floatingField(path: "d", bits: 64).floatingValue(at: 0x40)
        == .unary(.floatResult(bits: 64, upperZero: true), .unary(.resultField("d"), .callResult(0x40))))
    #expect(ValueTracer.CallResultBank.integer.integerValue(at: 0x40) == .callResult(0x40))
}
