import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An async callee that throws an untyped error resumes its caller with
/// that error in x20, or nil. Nothing named x20 at the resume, so
/// awaitedpair.swift's `secondOrThrow` (`try await throwingPair(x).b ^ 1`)
/// read `if (x20 == 0) { return (awaited1.b ^ 1) } else { throw ? }`.

@Test func onlyAnAsyncThrowingSignatureHandsBackAnError() {
    #expect(Disassembler.signatureThrowsAsync("M.f(Swift.UInt64) async throws -> M.Pair"))
    #expect(!Disassembler.signatureThrowsAsync("M.f(Swift.UInt64) async -> M.Pair"))
    #expect(!Disassembler.signatureThrowsAsync("M.f(Swift.UInt64) throws -> M.Pair"))
    #expect(!Disassembler.signatureThrowsAsync("sub_1000"))
}

/// The awaited error against zero is a test against nil, like a call's.
@Test func aTestOfTheAwaitedErrorIsANilTest() {
    #expect(Disassembler.isCallErrorTest(.binary(.notEqual, .awaitError(1), .immediate(0))))
    #expect(Disassembler.isCallErrorTest(.binary(.equal, .immediate(0), .awaitError(1))))
    #expect(!Disassembler.isCallErrorTest(.binary(.equal, .awaitError(1), .immediate(1))))
    #expect(TypeInference.typeOf(.awaitError(1), arguments: [:]).category == .optional)
}

private func resume(_ name: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("(1) await resume partial function for AwaitedPair.\(name)(")
    }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
}

@Test func anAwaitedErrorIsTestedAndRethrownByNameIfPresent() async throws {
    guard let lines = try await resume("secondOrThrow", in: "libAwaitedPair.opt.dylib") else { return }
    #expect(Array(lines.dropFirst(2).prefix(5))
        == ["if (error == nil) {", "return (awaited1.b ^ 1)", "} else {", "throw error", "}"], "\(lines)")
    #expect(!lines.contains { $0.contains("x20") }, "\(lines)")
}

/// `typedSecond` awaits a callee with a typed error, which is not in x20:
/// x20 there is a flag, and its test stays a test of the register.
@Test func aTypedCalleesX20IsNotNamedIfPresent() async throws {
    guard let lines = try await resume("typedSecond", in: "libAwaitedPair.dylib") else { return }
    #expect(lines.contains("if (x20 != 0) {") && !lines.contains { $0.contains("error") }, "\(lines)")
}
