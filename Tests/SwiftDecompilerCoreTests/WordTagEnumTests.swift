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
    #expect(route.contains(onone ? "WordTagEnum.mix(arg1, 100)" : "WordTagEnum.mix(arg1, ?)"), Comment(rawValue: route))
    #expect(wide.contains(onone ? "WordTagEnum.mix(arg1, 7)" : "WordTagEnum.mix(arg1, ?)"), Comment(rawValue: wide))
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
