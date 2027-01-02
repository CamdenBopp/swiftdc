import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An argument label that is not an ASCII identifier was read as no label.
/// `U(größe: a).s &+ U(b).s` calls two initializers and rendered both
/// `LabelUnicode.U.init(…)`, the name of the unlabelled one, and
/// `init(größe:k:)` rendered `init(_:k:)`, which the image does not have.
/// A raw label (SE-0451) is everything between its backticks, its spaces
/// spelled U+00A0.

@Test func aLabelOutsideASCIIIsALabel() {
    #expect(DisassembledFunction.argumentLabelSuffix("größe: Swift.Int") == "(größe:)")
    #expect(DisassembledFunction.argumentLabelSuffix("größe: Swift.Int, k: Swift.Int") == "(größe:k:)")
    #expect(DisassembledFunction.argumentLabelSuffix("_: Swift.Int, 値: Swift.Int") == "(_:値:)")
    #expect(DisassembledFunction.argumentLabelSuffix("値:") == "(値:)")
    #expect(DisassembledFunction.strippedCallee("M.U.init(größe: Swift.Int) -> M.U") == "M.U.init(größe:)")
    #expect(DisassembledFunction.strippedCallee(
        "function signature specialization <Arg[1] = Dead> of M.U.init(größe: Swift.Int) -> M.U")
        == "function signature specialization <Arg[1] = Dead> of M.U.init(größe:)")
}

@Test func aRawLabelIsALabel() {
    #expect(DisassembledFunction.argumentLabelSuffix("`a\u{a0}b`: Swift.Int") == "(`a\u{a0}b`:)")
    #expect(DisassembledFunction.argumentLabelSuffix("x: Swift.Int, `1st`: Swift.Int") == "(x:`1st`:)")
    // An unclosed backtick is no label.
    #expect(DisassembledFunction.argumentLabelSuffix("`a: Swift.Int") == "")
}

@Test func aTypeIsStillNoLabel() {
    #expect(DisassembledFunction.argumentLabelSuffix("Swift.Int, Swift.Int") == "")
    #expect(DisassembledFunction.argumentLabelSuffix("(a: Swift.Int, b: Swift.Int)") == "")
    #expect(DisassembledFunction.argumentLabelSuffix("Größe.T, (größe: Swift.Int)") == "")
    #expect(DisassembledFunction.argumentLabelSuffix("bitPattern: Swift.UInt64") == "(bitPattern:)")
    #expect(DisassembledFunction.argumentLabelSuffix("_: Swift.Int, by: Swift.Double") == "(_:by:)")
}

@Test func initializersThatDifferInANonASCIILabelKeepTheirNamesIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libLabelUnicode.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("LabelUnicode.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // Two initializers, two names: the bare one is `init(_:)`.
            let mk = try body("mk(", flat: flat)
            #expect(mk.contains("LabelUnicode.U.init(größe:)(arg0)"), Comment(rawValue: mk))
            #expect(mk.contains("LabelUnicode.U.init(arg1)"), Comment(rawValue: mk))
            #expect(!mk.contains("LabelUnicode.U.init(arg0)"), Comment(rawValue: mk))
            let raw = try body("mkRaw(", flat: flat)
            #expect(raw.contains("LabelUnicode.U.init(`a\u{a0}b`:)(arg0)"), Comment(rawValue: raw))
            #expect(raw.contains("LabelUnicode.U.init(größe:k:)(arg1, arg0)"), Comment(rawValue: raw))
            #expect(!raw.contains("init(_:k:)"), Comment(rawValue: raw))
        }
    }
}
