import Foundation
import Testing
@testable import SwiftDecompilerCore

private let optionalFloat16Images = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libOptionalFloat16.\($0).dylib" }

private func views(_ name: String, in path: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("OptionalFloat16.\(name)") }, "no \(name)")
    return [function.renderStructured(), function.renderPseudo()]
}

/// optionalfloat16.swift at three levels. `Float16?` is one general
/// register, so the formal after it is in the next one. With no footprint
/// it and everything after it were unplaced: `beforeH(h, a, b)` read
/// `ofSink(?, ?)` for `ofSink(b, a)`.
@Test(arguments: optionalFloat16Images)
func theFormalsAfterAnOptionalFloat16ArePlacedIfPresent(path: String) async throws {
    guard let before = try await views("beforeH(", in: path), let passed = try await views("passOnH(", in: path),
          let mixed = try await views("mixedH(", in: path) else { return }
    for text in before { #expect(text.contains("OptionalFloat16.ofSink(arg2, arg1)"), Comment(rawValue: text)) }
    // The tag is not known where the optional is handed on.
    for text in passed { #expect(text.contains("OptionalFloat16.takeH(?, (arg1 + 100))"), Comment(rawValue: text)) }
    // A naked Float16 ahead of it is in h0 and takes no general register.
    for text in mixed { #expect(text.contains("OptionalFloat16.ofSink(arg2, ?)"), Comment(rawValue: text)) }
}

/// A constant argument is nil or its half: `mov w0, #0x10000` is nil and
/// `mov w0, #0x3e00` is 1.5. Read as a four-byte payload, 0x10000 would be
/// a value with tag 0. A NaN is its bits. At -Onone the payload and tag
/// are stored apart and stay `?`.
@Test(arguments: optionalFloat16Images)
func anOptionalFloat16ArgumentIsNilOrItsHalfIfPresent(path: String) async throws {
    let expected: [(String, String)] = path.hasSuffix("Onone.dylib")
        ? [("callNil(", "takeH(?, 11)"), ("callSome(", "takeH(?, 22)"), ("callTwo(", "twoH(?, ?, 55)")]
        : [("callNil(", "takeH(nil, 11)"), ("callSome(", "takeH(1.5, 22)"), ("callNegative(", "takeH(-2.0, 33)"),
           ("callNaN(", "takeH(Float16(bitPattern: 0x7e00), 44)"), ("callTwo(", "twoH(nil, 1.5, 55)")]
    for (name, call) in expected {
        guard let views = try await views(name, in: path) else { return }
        for text in views { #expect(text.contains("OptionalFloat16.\(call)\n"), Comment(rawValue: text)) }
    }
}

/// A struct that holds one is (i32, i64): its `k` is the second register
/// and the formal after the struct the third.
@Test(arguments: optionalFloat16Images)
func aStructHoldingAnOptionalFloat16IsPlacedIfPresent(path: String) async throws {
    guard let views = try await views("takeBox(", in: path) else { return }
    for text in views { #expect(text.contains("OptionalFloat16.ofSink(arg0.k, arg1)"), Comment(rawValue: text)) }
}

/// A nested Optional has a second tag and is not claimed.
@Test(arguments: optionalFloat16Images)
func aNestedOptionalFloat16PlacesNothingIfPresent(path: String) async throws {
    guard let views = try await views("takeNestedH(", in: path) else { return }
    for text in views { #expect(text.contains("OptionalFloat16.ofSink(?, ?)"), Comment(rawValue: text)) }
}

/// The table on its own: two payload bytes and one register.
@Test func anOptionalFloat16IsOneIntegerRegister() {
    for type in ["Swift.Optional<Swift.Float16>", "Swift.Float16?"] {
        #expect(Disassembler.optionalScalarPayload(ofParameterType: type)?.bytes == 2, "\(type)")
        #expect(Disassembler.optionalScalarPayload(ofParameterType: type)?.type == "Swift.Float16", "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) == 1, "\(type)")
    }
    #expect(Disassembler.optionalScalarPayload(ofParameterType: "Swift.Optional<Swift.Optional<Swift.Float16>>") == nil)
    #expect(Disassembler.integerRegisterFootprint(ofParameterType: "Swift.Optional<Swift.Optional<Swift.Float16>>") == nil)
}
