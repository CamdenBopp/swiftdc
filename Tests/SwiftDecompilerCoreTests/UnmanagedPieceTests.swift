import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-d. `Unmanaged<T>` is one frozen `unowned(unsafe)` reference,
/// one general register. It was listed with the buffer pointers as two
/// words, so a formal after it was unplaced: `after(_ u: Unmanaged<Box>,
/// _ k: Int)` rendered `return ?` and its caller `after(?, ?)`.
/// unmanagedpiece.swift states each function's true result.
private let unoptimized = "libUnmanagedPiece.dylib"
private let images = [unoptimized, "libUnmanagedPiece.opt.dylib", "libUnmanagedPiece.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("UnmanagedPiece.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// One register, so the formals around it keep theirs. No retain, release
/// or pointee is made up for it: it is the word it was given.
@Test(arguments: images)
func anUnmanagedFormalIsOneRegisterIfPresent(image: String) async throws {
    guard let after = try await text("after", in: image) else { return }
    let between = try #require(try await text("between", in: image))
    if image == unoptimized {
        #expect(after == "return (arg1 + 9)")
        #expect(between == "return ((3 * arg0) - arg2)")
        #expect(try await text("opaque", in: image) == "return arg0")
        #expect(try await text("pass", in: image) == "return arg0")
    } else if image == "libUnmanagedPiece.size.dylib" {
        #expect(after == "return (arg1 + 9)")
        #expect(between == "return ((arg0 + (arg0 << 1)) - arg2)")
    } else {
        // Its dead formal is dropped: the specialization takes what is left.
        #expect(after.hasSuffix("UnmanagedPiece.after(arg1)"), "\(after)")
        #expect(between.hasSuffix("UnmanagedPiece.between(arg0, arg2)"), "\(between)")
    }
    for body in [after, between] {
        #expect(!body.contains("retain") && !body.contains("release"), "\(body)")
    }
}

/// An optional Unmanaged is not proven one register: what follows it is
/// still unplaced.
@Test(arguments: images)
func anOptionalUnmanagedFormalIsNotPlacedIfPresent(image: String) async throws {
    guard let optional = try await text("afterOptional", in: image) else { return }
    #expect(!optional.contains("arg1"), "\(optional)")
}

/// The classification itself: the whole type, not a type nested in it or
/// one that only shares the spelling.
@Test func anUnmanagedLowersToOneInteger() {
    #expect(SwiftLowering.of("Swift.Unmanaged<M.Box>") == .oneInteger)
    #expect(SwiftLowering.of("Swift.Unmanaged<M.Box>.Inner") == .unknown)
    #expect(SwiftLowering.of("Mine.Unmanaged<M.Box>") == .unknown)
    #expect(SwiftLowering.of("Swift.Optional<Swift.Unmanaged<M.Box>>") != .oneInteger)
    #expect(SwiftLowering.of("Swift.UnsafeBufferPointer<Swift.Int>") == .direct)
}
