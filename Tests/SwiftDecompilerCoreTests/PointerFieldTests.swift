import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-e. A struct whose one field is a typed pointer is direct in
/// one register, named by the field. The probe for it found a type that
/// only starts with a pointer's spelling taken for the pointer:
/// `afterMeta(_ t: UnsafePointer<Int>.Type, _ k: Int)`, `k &* 9`, rendered
/// `return (9 * arg0)`, the thin metatype given k's register.
/// pointerfield.swift states each function's true result.
private let unoptimized = "libPointerField.dylib"
private let images = [unoptimized, "libPointerField.opt.dylib", "libPointerField.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("PointerField.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The pointer is the field, and the formal after it keeps its register.
@Test(arguments: images)
func aTypedPointerFieldIsItsStructsOneRegisterIfPresent(image: String) async throws {
    guard let addr = try await text("addr", in: image) else { return }
    let raw = try #require(try await text("addrRaw", in: image))
    if image == unoptimized {
        #expect(addr == "return (((arg0.p == 0) ? 0 : arg0.p) + arg1)")
        #expect(raw == "return (arg1 * ((arg0.p == 0) ? 0 : arg0.p))")
        #expect(try await text("addrMutable", in: image) == "return (((arg0.p == 0) ? 0 : arg0.p) - arg1)")
    } else {
        #expect(addr == "return (arg1 + arg0.p)")
        #expect(raw == "return (arg1 * arg0.p)")
    }
}

/// The memory behind the pointer is not proven: a pointee read claims
/// nothing, and never the pointer itself as the value. A buffer pointer is
/// two words and weak storage is by address, so neither is one register.
@Test(arguments: images)
func aPointeeReadClaimsNothingIfPresent(image: String) async throws {
    guard let read = try await text("read", in: image) else { return }
    #expect(read == "return ?")
    #expect(try await text("count", in: image) == "return ?")
    let weakly = try #require(try await text("weakly", in: image))
    #expect(weakly.hasSuffix("return ?") && !weakly.contains("arg"), "\(weakly)")
}

/// A pointer's metatype is no pointer. Its formal is not placed, so the
/// formal after it is not named `arg0`.
@Test(arguments: images)
func aPointerMetatypeIsNotAPointerRegisterIfPresent(image: String) async throws {
    guard let after = try await text("afterMeta", in: image) else { return }
    #expect(after == "return ?")
    #expect(try await text("afterMutableMeta", in: image) == "return ?")
    if image == unoptimized {
        #expect(try await text("metaField", in: image) == "return (arg0.n - arg1)")
        // A getter of the metatype field returns no register: it read
        // `return self.n`, the word x0 held on entry.
        let path = "Fixtures/Sample/\(image)"
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        let getter = try #require(functions.first { $0.displayName.hasPrefix("PointerField.T.t.getter") })
        #expect(!getter.renderStructured().contains("self.n"), "\(getter.renderStructured())")
    }
}

/// The classification: the whole generic, not a member of it.
@Test func aPointerTypeIsMatchedWhole() {
    for pointer in ["Swift.UnsafePointer<Swift.Int>", "Swift.UnsafeMutablePointer<Swift.Array<Swift.Int>>",
                    "Swift.UnsafeRawPointer", "Swift.OpaquePointer"] {
        #expect(Disassembler.isSingleRegisterPointer(pointer), "\(pointer)")
        #expect(TypeInference.classify(pointer) == .pointer, "\(pointer)")
        #expect(SwiftLowering.of(pointer) == .oneInteger, "\(pointer)")
    }
    for other in ["Swift.UnsafePointer<Swift.Int>.Type", "Swift.UnsafeMutablePointer<Swift.Int>.Type",
                  "Swift.UnsafePointer<Swift.Int>.Pointee", "Swift.UnsafeMutablePointer<A>.Stride",
                  "Swift.UnsafeRawPointer.Type"] {
        #expect(!Disassembler.isSingleRegisterPointer(other), "\(other)")
        #expect(TypeInference.classify(other) != .pointer, "\(other)")
        #expect(SwiftLowering.of(other) != .oneInteger, "\(other)")
    }
    #expect(SwiftLowering.of("Swift.Optional<Swift.UnsafePointer<Swift.Int>>") == .oneInteger)
    #expect(SwiftLowering.of("Swift.Optional<Swift.UnsafePointer<Swift.Int>.Type>") != .oneInteger)
}
