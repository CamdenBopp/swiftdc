import Foundation
import Testing
@testable import SwiftDecompilerCore

private let wordEnumImages = ["Onone", "O"].map { "Fixtures/Sample/libWordEnum.\($0).dylib" }

/// The layout on its own: a one-word payload enum takes the next integer
/// register and is the parameter, a full bank declines it, and an enum the
/// index does not hold places nothing.
@Test func aOneWordPayloadEnumTakesOneIntegerRegister() {
    let cases = EnumCaseIndex(oneWordPayloadEnums: ["M.Expr"])
    func registers(_ formals: [String]) -> [String: Int]? {
        let function = DisassembledFunction(
            symbol: "_$s1M1fyyF", demangledName: "M.f(\(formals.joined(separator: ", "))) -> Swift.Int",
            startAddress: 0, instructions: [], source: .symbol)
        return Disassembler.swiftArgumentRegisters(of: function, enumCaseIndex: cases, keepingProvenPrefix: true)?.scalars
    }
    #expect(registers(["M.Expr", "Swift.Int"]) == ["x0": 0, "x1": 1])
    #expect(registers(["Swift.Int", "M.Expr", "Swift.Int"]) == ["x0": 0, "x1": 1, "x2": 2])
    #expect(registers(["M.Other", "Swift.Int"]) == nil)
    // The ninth integer is on the stack, and the enum's place there is
    // not read: the eight before it stay.
    let eight = Array(repeating: "Swift.Int", count: 8)
    #expect(registers(eight + ["M.Expr"]) == Dictionary(uniqueKeysWithValues: (0 ..< 8).map { ("x\($0)", $0) }))
    // A resilient enum is passed by address whatever its size.
    let resilient = EnumCaseIndex(resilientEnums: ["M.Expr"], oneWordPayloadEnums: ["M.Expr"])
    #expect(!resilient.isOneWordPayloadEnum("M.Expr"))
}

/// Only a size of one word counts, and a name two enums share names
/// neither.
@Test func onlyAWordSizedUniqueNameIsOneWord() {
    #expect(EnumCaseIndex.oneWordNames([("M.A", 8), ("M.B", 9), ("M.C", nil), ("M.D", 4)]) == ["M.A"])
    #expect(EnumCaseIndex.oneWordNames([("M.A", 8), ("M.A", 8), ("M.B", 8)]) == ["M.B"])
    #expect(EnumCaseIndex.oneWordNames([("M.A", 8), ("M.A", 16)]) == [])
}

/// wordenum.swift: which enums the image proves one word. `Wide` has a
/// ninth tag byte and `Lone` lowers as its Double.
@Test func theImageProvesWhichPayloadEnumsAreOneWordIfPresent() throws {
    for path in wordEnumImages {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let cases = EnumCaseIndex.build(in: try BinaryLoader.load(path: path))
        for name in ["Expr", "Chain", "Handle"] {
            #expect(cases.isOneWordPayloadEnum("WordEnum.\(name)"), "\(name) in \(path)")
        }
        for name in ["Wide", "Lone"] {
            #expect(!cases.isOneWordPayloadEnum("WordEnum.\(name)"), "\(name) in \(path)")
        }
    }
}

/// wordenum.swift at both levels: each body reads its Int from the register
/// after the enum's one word, and the enum's own word is the first formal.
@Test func aFormalAfterAOneWordPayloadEnumIsSeededIfPresent() async throws {
    for path in wordEnumImages {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix("WordEnum.\(name)(") }).renderStructured()
        }
        // k * 3 for .end (the null word), k - 2 for .node.
        let chain = try body("chainThen")
        #expect(chain.contains("(arg0 == 0) ? "), Comment(rawValue: chain))
        #expect(chain.contains(" : (arg1 - 2)"), Comment(rawValue: chain))
        // k * 9 for .none, k + 1 for .raw.
        let handle = try body("handleThen")
        #expect(handle.contains("(arg0 == 0) ? "), Comment(rawValue: handle))
        #expect(handle.contains(" : (arg1 + 1)"), Comment(rawValue: handle))
        // The tag is the top two bits of the word: k for .add (1), k + 7
        // for .neg.
        let expr = try body("exprThen")
        #expect(expr.contains("(arg0 >>\u{1D41} 62)"), Comment(rawValue: expr))
        #expect(expr.contains(" == 1) ? arg1 : (arg1 + 7)"), Comment(rawValue: expr))
        // Two registers, a floating one and a generic enum: nothing is
        // seeded, so no formal is named from the wrong register.
        for name in ["wideThen", "loneThen", "treeThen"] {
            let text = try body(name)
            #expect(!text.contains("arg"), Comment(rawValue: text))
        }
    }
}
