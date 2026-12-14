import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-c. `Unicode.Scalar` is one frozen UInt32, one general
/// register. It was listed with String and Character as two to four words,
/// so a formal after it was unplaced: `value(_ s: Unicode.Scalar, _ k:
/// Int)` rendered `return ?` and its caller `value(?, ?)`.
/// unicodescalar.swift states each function's true behaviour.
private let unoptimized = "libScalarPiece.dylib"
private let images = [unoptimized, "libScalarPiece.opt.dylib", "libScalarPiece.size.dylib"]

private func body(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ScalarPiece.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The scalar is one register and the formals around it keep theirs. Its
/// value is the low 32 bits, never the whole register.
@Test(arguments: images)
func aUnicodeScalarFormalIsOneRegisterIfPresent(image: String) async throws {
    guard let value = try await body("value", in: image) else { return }
    let between = try #require(try await body("between", in: image))
    if image == unoptimized {
        // The getter takes the scalar as its receiver and nothing after it.
        #expect(value == "return ((Swift.Unicode.Scalar.value.getter(self: arg0) & 0xffffffff) + arg1)")
        #expect(between == "return (((3 * arg0) + (Swift.Unicode.Scalar.value.getter(self: arg1) & 0xffffffff)) - arg2)")
    } else {
        #expect(value == "return (arg1 + (arg0 & 0xffffffff))")
        #expect(between == "return (((arg0 + (arg0 << 1)) + (arg1 & 0xffffffff)) - arg2)")
    }
    // The caller passes the scalar's value and the formal after it.
    let drive = try #require(try await body("drive", in: image))
    #expect(drive.contains("ScalarPiece.value(97, arg0)") && drive.contains("ScalarPiece.between(arg0, 98, 2)"), "\(drive)")
}

/// A Character is a String's words, a scalar's view another type, and a
/// pair of scalars a tuple: none is one register, and what follows each
/// stays unplaced.
@Test(arguments: images)
func aCharacterOrAScalarViewIsNotOneRegisterIfPresent(image: String) async throws {
    guard let drive = try await body("drive", in: image) else { return }
    #expect(!drive.contains("afterView(arg") && !drive.contains("afterView(1"), "\(drive)")
    for name in ["afterCharacter", "afterView", "afterPair"] {
        let text = try #require(try await body(name, in: image))
        #expect(!text.contains("arg1"), "\(name): \(text)")
    }
}

/// The classification itself.
@Test func aUnicodeScalarLowersToOneInteger() {
    #expect(SwiftLowering.of("Swift.Unicode.Scalar") == .oneInteger)
    #expect(SwiftLowering.of("Swift.Character") == .direct)
    #expect(SwiftLowering.of("Swift.Unicode.Scalar.UTF8View") == .unknown)
    #expect(SwiftLowering.of("(Swift.Unicode.Scalar, Swift.Unicode.Scalar)") != .oneInteger)
    #expect(SwiftLowering.of("Mine.Unicode.Scalar") == .unknown)
    #expect(Disassembler.extensionReceiverWords("Swift.Unicode.Scalar") == 1)
}
