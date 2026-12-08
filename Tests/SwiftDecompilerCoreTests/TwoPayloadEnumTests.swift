import Foundation
import Testing
@testable import SwiftDecompilerCore

private let twoPayloadEnumImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libTwoPayloadEnum.\($0).dylib" }

private func structured(_ name: String, in path: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix("TwoPayloadEnum.\(name)") }, "no \(name)").renderStructured()
}

/// twopayloadenum.swift at three levels. Several payload cases, each one
/// word scalar, lower to `{ i64, i8 }` (the multi-payload strategy's
/// payload chunk, then its extra tag byte): the formal after the enum is
/// x2. With no footprint `route(e, k)`'s `.neither` arm read `mix(?, 3)`
/// for `mix(k, 3)` and `carry` read `route(?, ?)`.
@Test(arguments: twoPayloadEnumImages)
func theFormalsAfterATwoPayloadEnumArePlacedIfPresent(path: String) async throws {
    guard let route = try await structured("route(", in: path),
          let carry = try await structured("carry(", in: path),
          let triple = try await structured("triple(", in: path) else { return }
    #expect(route.contains("TwoPayloadEnum.mix(arg1, 3)"), Comment(rawValue: route))
    #expect(carry.contains("TwoPayloadEnum.route(?, (arg1 + 100))"), Comment(rawValue: carry))
    // Three payload cases, a Double among them.
    #expect(triple.contains("TwoPayloadEnum.mix(arg1, "), Comment(rawValue: triple))
}

/// Not claimed: a class payload beside a word one, and payloads narrower
/// than a word (one register for the whole enum).
@Test(arguments: twoPayloadEnumImages)
func aMixedOrNarrowPayloadEnumPlacesNothingIfPresent(path: String) async throws {
    guard let mixed = try await structured("mixed(", in: path),
          let narrow = try await structured("narrow(", in: path) else { return }
    for text in [mixed, narrow] { #expect(!text.contains("mix(arg1"), Comment(rawValue: text)) }
}

/// A test of the extra tag byte names its case: payload case i is tag i,
/// the empty cases share the next. `route`'s tests read `(w1 & 0xff) ==
/// 0` and `w8 != 1` before; `triple`'s `!= 0` is `!= .x`.
@Test(arguments: twoPayloadEnumImages)
func aTwoPayloadEnumsTagTestNamesItsCaseIfPresent(path: String) async throws {
    let onone = path.hasSuffix("Onone.dylib")
    guard let route = try await structured("route(", in: path),
          let triple = try await structured("triple(", in: path) else { return }
    #expect(route.contains("if (arg0 == TwoPayloadEnum.Either.first)"), Comment(rawValue: route))
    #expect(route.contains(onone ? "if (arg0 == TwoPayloadEnum.Either.second)" : "if (arg0 != TwoPayloadEnum.Either.second)"),
            Comment(rawValue: route))
    #expect(triple.contains(onone ? "if (arg0 != TwoPayloadEnum.Trio.x)"
                                  : "TwoPayloadEnum.mix(arg1, ((arg0 != TwoPayloadEnum.Trio.x) ? 5 : 4))"),
            Comment(rawValue: triple))
}
