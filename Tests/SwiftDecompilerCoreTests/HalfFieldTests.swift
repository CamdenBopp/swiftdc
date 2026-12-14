import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint L01-b. A struct formal passed directly takes the registers its
/// scalars lower to. Only structs of `Double`, `Float` and integers each
/// alone in an 8-byte unit were seeded, so `read(_ v: Half)` with
/// `Half { h: Float16 }`, whose v.h is h0, rendered `return ?`.
/// halffield.swift states each function's true behaviour.
private let unoptimized = "libHalfField.dylib"
private let images = [unoptimized, "libHalfField.opt.dylib", "libHalfField.size.dylib"]

private func body(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("HalfField.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The field is the next float register after the formals before it, and
/// the formal after it the one after that.
@Test(arguments: images)
func aFloat16FieldOfAStructFormalIsItsFloatRegisterIfPresent(image: String) async throws {
    guard let less = try await body("lessRead", in: image) else { return }
    #expect(less == "return (arg0 - arg1.h)")
    // Two fields, two registers, in order: a - b * k, never b - a * k.
    #expect(try await body("spread", in: image) == "return (arg0.a - (arg0.b * arg1))")
    guard image == unoptimized else {
        // v.h - k is lessRead(v.h, Half(h: k)) with every register in place.
        #expect(try await body("readLess", in: image) == "return HalfField.lessRead(arg0.h, ?)")
        return
    }
    #expect(try await body("read", in: image) == "return arg0.h")
    #expect(try await body("readLess", in: image) == "return (arg0.h - arg1)")
}

/// Two integers merged into one register name neither field, and the
/// register still takes its place: x is the second integer register and h
/// the first float one.
@Test(arguments: images)
func aMergedRegisterOfAStructFormalNamesNothingIfPresent(image: String) async throws {
    guard let half = try await body("packedHalf", in: image) else { return }
    #expect(half == (image == unoptimized ? "return (Float16(arg1) + arg0.h)" : "return (arg0.h + Float16(arg1))"))
    let low = try #require(try await body("packedLow", in: image))
    #expect(low == "return ?")
}
