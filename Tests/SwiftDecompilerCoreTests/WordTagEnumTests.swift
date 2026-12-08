import Foundation
import Testing
@testable import SwiftDecompilerCore

private let wordTagEnumImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libWordTagEnum.\($0).dylib" }

private func structured(_ name: String, in path: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix("WordTagEnum.\(name)") }, "no \(name)").renderStructured()
}

/// wordtagenum.swift at three levels. A single-payload enum whose payload
/// is one word-sized scalar with no spare bits is nine bytes and lowers
/// like `UInt64?`: payload in one register, tag byte in the next, the
/// formal after it in the third. With no footprint the formals after it
/// were unplaced: `pickRoute(e, k)` read `mix(?, 100)` for `mix(k, 100)`.
/// `Tally`'s `UInt64` payload is named through a symbolic reference.
@Test(arguments: wordTagEnumImages)
func theFormalsAfterAWordAndTagEnumArePlacedIfPresent(path: String) async throws {
    let onone = path.hasSuffix("Onone.dylib")
    guard let route = try await structured("pickRoute(", in: path),
          let wide = try await structured("wide(", in: path) else { return }
    // At -O the second argument is a select of the two constants.
    #expect(route.contains(onone ? "WordTagEnum.mix(arg1, 100)" : "WordTagEnum.mix(arg1, (("), Comment(rawValue: route))
    #expect(wide.contains(onone ? "WordTagEnum.mix(arg1, 7)" : "WordTagEnum.mix(arg1, (("), Comment(rawValue: wide))
}

/// A test of the tag byte names the cases it admits, or the ones it
/// excludes when they are fewer. The tag byte holds 0 for the payload
/// case and 1 for every empty case (`Wide.none` and `Wide.other` share
/// it, their payloads tell them apart), so `tag == 1` is `!= .big`. With
/// two payload cases of one word each the payload cases take tags 0 and
/// 1 and the empty case 2: `tag != 1` is `!= .b`. Before, the condition
/// read `(w1 & 0xff) == 1` at -Onone and was a `?` at -O.
@Test(arguments: wordTagEnumImages)
func aWordAndTagEnumsTagTestNamesItsCasesIfPresent(path: String) async throws {
    let onone = path.hasSuffix("Onone.dylib")
    guard let route = try await structured("pickRoute(", in: path),
          let wide = try await structured("wide(", in: path),
          let pair = try await structured("pairRoute(", in: path) else { return }
    if onone {
        #expect(route.contains("if (arg0 == WordTagEnum.Tally.missing)"), Comment(rawValue: route))
        #expect(wide.contains("if (arg0 == WordTagEnum.Wide.big)"), Comment(rawValue: wide))
        #expect(pair.contains("if (arg0 != WordTagEnum.Pair.b)"), Comment(rawValue: pair))
    } else {
        #expect(route.contains("WordTagEnum.mix(arg1, ((arg0 == WordTagEnum.Tally.count) ? 101 : 100))"), Comment(rawValue: route))
        #expect(wide.contains("WordTagEnum.mix(arg1, ((arg0 != WordTagEnum.Wide.big) ? 8 : 7))"), Comment(rawValue: wide))
        #expect(pair.contains("WordTagEnum.mix(arg1, ((arg0 != WordTagEnum.Pair.b) ? 14 : 13))"), Comment(rawValue: pair))
    }
}

/// At a call the enum keeps its two registers and names no value, and the
/// argument after it is placed.
@Test(arguments: wordTagEnumImages)
func aCallPlacesTheArgumentAfterAWordAndTagEnumIfPresent(path: String) async throws {
    guard let passed = try await structured("passOn(", in: path) else { return }
    #expect(passed.contains("WordTagEnum.pick(?, (arg1 + 100))"), Comment(rawValue: passed))
}

/// Not claimed: a class payload has spare bits and the enum is one word,
/// and two payload cases are another layout strategy.
@Test(arguments: wordTagEnumImages)
func otherPayloadEnumsPlaceNothingIfPresent(path: String) async throws {
    guard let pointer = try await structured("notWord(", in: path),
          let two = try await structured("twoPayloads(", in: path) else { return }
    for text in [pointer, two] {
        #expect(!text.contains("mix(arg1"), Comment(rawValue: text))
        #expect(!text.contains("arg0 == WordTagEnum") && !text.contains("arg0 != WordTagEnum"), Comment(rawValue: text))
    }
}

/// The size filter on its own: exactly the size asked for, less any name
/// two candidates share.
@Test func onlyANineByteNameNoOtherSharesIsAWordAndTagEnum() {
    let found = EnumCaseIndex.names([("M.A", 9), ("M.B", 8), ("M.C", 9), ("M.C", 9), ("M.D", nil)], ofSize: 9)
    #expect(found == ["M.A"])
}

/// A resilient enum is passed by address whatever its size here.
@Test func aResilientWordAndTagEnumIsNotClaimed() {
    let index = EnumCaseIndex(resilientEnums: ["M.T"], wordAndTagPayloadEnums: ["M.T", "M.U"])
    #expect(!index.isWordAndTagPayloadEnum("M.T"))
    #expect(index.isWordAndTagPayloadEnum("M.U"))
}

/// The shorter list is named; a value no case holds, or one every case
/// holds, names nothing; more than four names is declined.
@Test func aTagByteTestNamesTheShorterListOfCases() {
    let wide: [(name: String, byte: UInt8)] = [("big", 0), ("none", 1), ("other", 1)]
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.W", cases: wide, value: 1, wantEqual: true) == "(arg0 != M.W.big)")
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.W", cases: wide, value: 1, wantEqual: false) == "(arg0 == M.W.big)")
    #expect(Disassembler.tagByteTest(argument: 2, type: "M.W", cases: wide, value: 0, wantEqual: true) == "(arg2 == M.W.big)")
    let four: [(name: String, byte: UInt8)] = [("a", 0), ("b", 0), ("c", 1), ("d", 1), ("e", 2)]
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.F", cases: four, value: 1, wantEqual: true)
        == "((arg0 == M.F.c) || (arg0 == M.F.d))")
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.F", cases: four, value: 2, wantEqual: false) == "(arg0 != M.F.e)")
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.F", cases: four, value: 7, wantEqual: false) == nil)
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.W", cases: [("x", 1), ("y", 1)], value: 1, wantEqual: true) == nil)
    let ten = (0..<10).map { (name: "c\($0)", byte: UInt8($0 % 2)) }
    #expect(Disassembler.tagByteTest(argument: 0, type: "M.T", cases: ten, value: 0, wantEqual: true) == nil)
}

/// A case that leaves a bit of the byte free has no fixed value there, so
/// the enum's cases are not listed by that byte.
@Test func aByteACaseLeavesPartlyFreeListsNoCases() {
    typealias C = PayloadEnumCaseIndex.ResolvedCase
    let fixed = C(name: "a", isPayloadCase: false, fixedBytes: [8: 1], masks: [:], payloadWords: nil)
    let payload = C(name: "p", isPayloadCase: true, fixedBytes: [8: 0], masks: [:], payloadWords: 1)
    let spare = C(name: "s", isPayloadCase: true, fixedBytes: [8: 0x40], masks: [8: 0xC0], payloadWords: 1)
    let whole = PayloadEnumCaseIndex(byQualifiedName: ["M.E": .init(size: 9, cases: [payload, fixed])])
    #expect(whole.casesByFixedByte(ofEnum: "M.E", offset: 8)?.map(\.name) == ["p", "a"])
    #expect(whole.casesByFixedByte(ofEnum: "M.E", offset: 0) == nil)
    let partial = PayloadEnumCaseIndex(byQualifiedName: ["M.E": .init(size: 9, cases: [spare, fixed])])
    #expect(partial.casesByFixedByte(ofEnum: "M.E", offset: 8) == nil)
}
