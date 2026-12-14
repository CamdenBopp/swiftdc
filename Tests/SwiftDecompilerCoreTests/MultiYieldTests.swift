import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 209 (O07-b). A `_read` ramp yields its pieces in order behind
/// the continuation: for a tuple of two integer words, x1 then x2
/// (multiyield.swift). `Holder.pair.read` rendered `yield ?` and now
/// reads `yield (self.a, self.c)`.
private func multiYieldRamps(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var ramps: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("MultiYield.Holder.") && !function.displayName.contains(".resume") {
        ramps[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return ramps
}

@Test(arguments: ["libMultiYield.dylib", "libMultiYield.O.dylib"])
func aReadRampYieldsTwoIntegerWordsInOrderIfPresent(image: String) async throws {
    guard let ramps = try await multiYieldRamps(image) else { return }
    let lines = try #require(ramps["MultiYield.Holder.pair.read : (Swift.Int, Swift.Int)"])
    #expect(lines.contains("yield (self.a, self.c)"), "\(lines)")
    #expect(lines.filter { $0.hasPrefix("yield") }.count == 1, "\(lines)")
}

/// The whole yield stays `?` when any piece is unproved or the schema is
/// not two integer words: three words, a call's result as either piece,
/// a pointer, a Double in d0, a struct of mixed banks, and a struct
/// yielded by address.
@Test(arguments: ["libMultiYield.dylib", "libMultiYield.O.dylib"], [
    "MultiYield.Holder.triple.read : (Swift.Int, Swift.Int, Swift.Int)",
    "MultiYield.Holder.halfComputed.read : (Swift.Int, Swift.Int)",
    "MultiYield.Holder.firstComputed.read : (Swift.Int, Swift.Int)",
    "MultiYield.Holder.intAndPointer.read : (Swift.Int, Swift.UnsafeRawPointer)",
    "MultiYield.Holder.intAndReal.read : (Swift.Int, Swift.Double)",
    "MultiYield.Holder.mixed.read : MultiYield.Mixed",
    "MultiYield.Holder.wide.read : MultiYield.Wide",
])
func anUnprovedMultiPieceYieldStaysDeclinedIfPresent(image: String, name: String) async throws {
    guard let ramps = try await multiYieldRamps(image) else { return }
    let lines = try #require(ramps[name], "\(ramps.keys.sorted())")
    #expect(lines.contains("yield ?"), "\(lines)")
    #expect(lines.filter { $0.hasPrefix("yield") }.count == 1, "\(lines)")
}
