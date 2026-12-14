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

private func name(
    _ target: String?, folded: Bool = false, indexed: Bool = false, symbol: Bool? = true, spawn: Bool = false
) -> String? {
    Disassembler.asyncFunctionPointerName(
        target: target, isFolded: folded, isIndexedAsync: indexed, symbolIsRecord: symbol, isSpawnOperation: spawn)
}

@Test func aRecordIsNamedOnlyForOneAsyncFunction() {
    let forwarder = "partial apply forwarder for implicit closure #1 @Sendable () async -> Swift.Int in M.f(Swift.Int) async -> ()"
    #expect(name(forwarder) == "async function pointer to \(forwarder)")
    // The funclet index knows an async entry a stripped image cannot name by signature.
    #expect(name("sub_1504", indexed: true) == "async function pointer to sub_1504")
    // Not shown to be async: a constant whose words happen to fit.
    #expect(name("M.g(Swift.Int) -> Swift.Int") == nil)
    #expect(name("sub_1504") == nil)
    // Several symbols share the target, or it has no name.
    #expect(name(forwarder, folded: true, indexed: true) == nil)
    #expect(name(nil, indexed: true) == nil)
}

/// The address itself has to be shown to be a record. Its own symbol
/// decides where it has one; where it has none, only the operation a spawn
/// is handed is taken for one.
@Test func anAddressIsARecordByItsSymbolOrAsASpawnsOperation() {
    let target = "M.f(Swift.Int) async -> Swift.Int"
    #expect(name(target, symbol: true) != nil)
    // A symbol of something else: a table that happens to have the shape.
    #expect(name(target, symbol: false) == nil)
    #expect(name(target, symbol: false, spawn: true) == nil)
    // No symbol: stripped, or a datum the linker did not name.
    #expect(name(target, symbol: nil) == nil)
    #expect(name(target, symbol: nil, spawn: true) != nil)
}

@Test func aRecordsSymbolIsASwiftTuSymbolOrAsyncMains() {
    #expect(Disassembler.AsyncRecordSymbols.namesRecord("_$s1M1fyS2iYaFTu"))
    // An async `main` has a C name, and so has its record.
    #expect(Disassembler.AsyncRecordSymbols.namesRecord("_async_MainTu"))
    #expect(!Disassembler.AsyncRecordSymbols.namesRecord("_ars_table"))
    #expect(!Disassembler.AsyncRecordSymbols.namesRecord("_$s1M1fyS2iYaF"))
    #expect(!Disassembler.AsyncRecordSymbols.namesRecord("_async_Main"))
}

/// asyncrecordshape.s has four pieces of read-only data with the record's
/// shape that point at one async function. A C table with its own symbol
/// and an unnamed datum stored to memory are not records, and both read
/// `async function pointer to M.f(…)` before this was checked.
@Test func dataShapedLikeARecordIsNotOneIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncRecordShape.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let lines = try #require(functions.first { $0.symbol == "_ars_use" }).renderStructured()
        .components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
    let record = "async function pointer to M.f(Swift.Int) async -> Swift.Int"
    try #require(lines.count == 4, "\(lines)")
    // `_ars_table`, a symbol that is no record's.
    #expect(lines[0].hasPrefix("mem64[arg0] = 0x"), "\(lines)")
    // An unnamed datum that is only stored.
    #expect(lines[1].hasPrefix("mem64[arg0 + 0x8] = 0x"), "\(lines)")
    // The record's own symbol.
    #expect(lines[2] == "mem64[arg0 + 0x10] = \(record)", "\(lines)")
    // An unnamed datum handed to a spawn as its operation.
    #expect(lines[3] == "swift_task_create(0, 0, 0, \(record), 0)", "\(lines)")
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
