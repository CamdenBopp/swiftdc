import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A spawn is handed its operation as the address of an async function
/// pointer record: two 32-bit words, the function's address relative to
/// the record and the size of the context it needs. `async let v =
/// intResult(x)` in awaitresults.swift read `swift_asyncLet_begin(?, 0,
/// type metadata for Swift.Int, 0x1950, ?, ?)`, and nothing at the spawn
/// named the closure it runs.

@Test func aRecordPointsWhereItsRelativeWordSays() {
    // 0x1950: fffffbb4 00000020, the first record of libAwaitResults.opt.
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1950, relative: 0xffff_fbb4, contextSize: 0x20) == 0x1504)
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1000, relative: 0x40, contextSize: 0x30) == 0x1040)
    // No context is smaller than its two-word header, and sizes are
    // rounded to sixteen.
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1950, relative: 0xffff_fbb4, contextSize: 0) == nil)
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1950, relative: 0xffff_fbb4, contextSize: 8) == nil)
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1950, relative: 0xffff_fbb4, contextSize: 0x28) == nil)
    // A record is word-aligned and does not point at itself.
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1952, relative: 0xffff_fbb4, contextSize: 0x20) == nil)
    #expect(Disassembler.asyncFunctionPointerTarget(record: 0x1950, relative: 0, contextSize: 0x20) == nil)
}

@Test func aRecordIsNamedOnlyForOneAsyncFunction() {
    let forwarder = "partial apply forwarder for implicit closure #1 @Sendable () async -> Swift.Int in M.f(Swift.Int) async -> ()"
    #expect(Disassembler.asyncFunctionPointerName(target: forwarder, isFolded: false, isIndexedAsync: false)
        == "async function pointer to \(forwarder)")
    // The funclet index knows an async entry a stripped image cannot name by signature.
    #expect(Disassembler.asyncFunctionPointerName(target: "sub_1504", isFolded: false, isIndexedAsync: true)
        == "async function pointer to sub_1504")
    // Not shown to be async: a constant whose words happen to fit.
    #expect(Disassembler.asyncFunctionPointerName(target: "M.g(Swift.Int) -> Swift.Int", isFolded: false, isIndexedAsync: false) == nil)
    #expect(Disassembler.asyncFunctionPointerName(target: "sub_1504", isFolded: false, isIndexedAsync: false) == nil)
    // Several symbols share the target, or it has no name.
    #expect(Disassembler.asyncFunctionPointerName(target: forwarder, isFolded: true, isIndexedAsync: true) == nil)
    #expect(Disassembler.asyncFunctionPointerName(target: nil, isFolded: false, isIndexedAsync: true) == nil)
}

@Test(arguments: ["libAwaitResults.opt.dylib", "libAwaitResults.onone.dylib"])
func aSpawnNamesTheClosureItRunsIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let spawns = functions.flatMap { $0.renderStructured().components(separatedBy: "\n") }
        .filter { $0.contains("swift_asyncLet_begin(") }
    #expect(spawns.count == 2, "\(spawns)")
    #expect(spawns.contains { $0.contains(
        "async function pointer to partial apply forwarder for implicit closure #1 @Sendable () async -> Swift.Int in AwaitResults.useAsyncLet(Swift.Int) async -> ()") },
        "\(spawns)")
    #expect(spawns.allSatisfy { $0.contains("async function pointer to ") && !$0.contains("0x") }, "\(spawns)")
}
