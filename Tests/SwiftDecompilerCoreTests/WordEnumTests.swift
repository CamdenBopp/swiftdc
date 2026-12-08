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
        // Two registers: the tag byte names the case and k is x2. k * 11
        // for .signed, k + 4 for .unsigned.
        let wide = try body("wideThen")
        #expect(wide.contains("((arg0 == WordEnum.Wide.unsigned) ? (arg1 + 4) : "), Comment(rawValue: wide))
        // A floating one and a generic enum: nothing is seeded, so no
        // formal is named from the wrong register.
        for name in ["loneThen", "treeThen"] {
            let text = try body(name)
            #expect(!text.contains("arg"), Comment(rawValue: text))
        }
    }
}

/// The call layout on its own: a one-word payload enum takes one integer
/// register and the Int after it the next. An enum the index does not
/// hold, or a resilient one, is unplaced with everything after it.
@Test func aCallPlacesAOneWordPayloadEnumInOneIntegerRegister() throws {
    func layout(_ cases: EnumCaseIndex) -> Disassembler.SwiftArgumentLayout? {
        Disassembler.swiftCallArgumentLayout(
            callee: "M.f(Swift.Int, M.Expr, Swift.Int) -> Swift.Int",
            enumCaseIndex: cases, classTypeIndex: ClassTypeIndex())
    }
    let placed = try #require(layout(EnumCaseIndex(oneWordPayloadEnums: ["M.Expr"])))
    #expect(placed.slots.map(\.type) == ["Swift.Int", "M.Expr", "Swift.Int"])
    #expect(placed.slots.map(\.registers) == [1, 1, 1])
    #expect(placed.slots.allSatisfy { $0.kind == .integer })
    #expect(placed.unplaced == 0)
    for cases in [EnumCaseIndex(oneWordPayloadEnums: ["M.Other"]),
                  EnumCaseIndex(resilientEnums: ["M.Expr"], oneWordPayloadEnums: ["M.Expr"])] {
        let declined = try #require(layout(cases))
        #expect(declined.slots.map(\.type) == ["Swift.Int"])
        #expect(declined.unplaced == 2)
    }
}

/// wordenum.swift at both levels: a caller passes the enum's word and
/// then the Int. Unplaced, the enum took the Int with it: `exprThen(?, ?)`.
@Test func aCallPassesAOneWordPayloadEnumAndTheIntAfterItIfPresent() async throws {
    for path in wordEnumImages {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix("WordEnum.\(name)(") }).renderStructured()
        }
        #expect(try body("forwardExpr").contains("return WordEnum.exprThen(arg0, 7)"))
        #expect(try body("forwardChain").contains("return WordEnum.chainThen(arg0, (arg1 + 1))"))
        // .end is the null word.
        #expect(try body("callEnd").contains("return WordEnum.chainThen(0, 4)"))
    }
}
