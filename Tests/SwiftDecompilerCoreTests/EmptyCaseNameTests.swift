import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An image built with reflection names off (`-Xfrontend
/// -disable-reflection-names`) keeps every case record and writes 0 for its
/// name, which reads as the empty string. `k > 3 ? .blue : .green` read
/// `(arg0 > 3) ? NoNames.Color. : NoNames.Color.`, one operand for tags 2
/// and 1, and a payload enum's empty case `return NoNames.Shape.`.

@Test func aCaseWithNoNameIsNotNamed() {
    let unnamed = ["", "", ""]
    let index = EnumCaseIndex(
        byName: ["Color": unnamed, "Dir": ["n", "e"]],
        byQualifiedName: ["M.Color": unnamed, "M.Dir": ["n", "e"]])
    #expect(index.caseName(ofEnum: "M.Color", tag: 2) == nil)
    #expect(index.caseName(ofEnum: "Color", tag: 1) == nil)
    // The cases are still counted: the enum is one register of three tags.
    #expect(index.isNoPayloadEnum("M.Color"))
    #expect(index.tagsFit("M.Color", unsignedBits: 8))
    // A named enum beside it keeps its names.
    #expect(index.caseName(ofEnum: "M.Dir", tag: 1) == "e")
    #expect(index.caseName(ofEnum: "Dir", tag: 0) == "n")
}

@Test func aPayloadEnumWithUnnamedCasesNamesNoCase() {
    // `Shape { none; some(Int); other }`: the payload word, then a tag byte.
    func entry(_ none: String, _ other: String) -> PayloadEnumCaseIndex.Entry {
        PayloadEnumCaseIndex.Entry(size: 9, cases: [
            .init(name: none, isPayloadCase: false, fixedBytes: [0: 0, 8: 1], masks: [:], payloadWords: nil),
            .init(name: other, isPayloadCase: false, fixedBytes: [0: 1, 8: 1], masks: [:], payloadWords: nil),
        ])
    }
    let index = PayloadEnumCaseIndex(
        byName: ["Shape": entry("", ""), "Named": entry("none", "other")],
        byQualifiedName: ["M.Shape": entry("", ""), "M.Named": entry("none", "other")])
    #expect(index.caseName(ofEnum: "M.Named", x0: 1, x1: 1) == "other")
    #expect(index.caseName(ofEnum: "Named", x0: 0, x1: 1) == "none")
    #expect(index.casesByFixedByte(ofEnum: "M.Named", offset: 8)?.count == 2)
    #expect(index.caseName(ofEnum: "M.Shape", x0: 1, x1: 1) == nil)
    #expect(index.caseName(ofEnum: "Shape", x0: 0, x1: 1) == nil)
    #expect(index.casesByFixedByte(ofEnum: "M.Shape", offset: 8) == nil)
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

@Test func anUnnamedCaseKeepsItsTagIfPresent() async throws {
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
        for flat in [false, true] {
            // Tags 2 and 1: two operands, not one empty name twice.
            let pick = try body("pick(", flat: flat)
            #expect(!printsNoNameAfter("NoNames.Color.", in: pick), Comment(rawValue: pick))
            #expect(pick.contains(level == "Onone" ? "? 1 : 2)" : "? 2 : 1)"), Comment(rawValue: pick))
            let isBlue = try body("isBlue(", flat: flat)
            #expect(!printsNoNameAfter("NoNames.Color.", in: isBlue), Comment(rawValue: isBlue))
            if level != "Onone" { #expect(isBlue.contains("(arg0 == 2)"), Comment(rawValue: isBlue)) }
            let other = try body("shapeOther(", flat: flat)
            #expect(!printsNoNameAfter("NoNames.Shape.", in: other), Comment(rawValue: other))
            let paint = try body("Box.paint(", flat: flat)
            #expect(!printsNoNameAfter("NoNames.Color.", in: paint), Comment(rawValue: paint))
        }
    }
}
