import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 208 (O07-a). A `_read` accessor's ramp returns the continuation
/// in x0 and its yield after it. For one integer word loaded from a field
/// of self the yield is named (readyield.swift): `Counter.borrowed.read`
/// rendered `yield ?` and now reads `yield self.count`. x0 is never the
/// value.
private func readYieldRamps(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var ramps: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("ReadYield.") && !function.displayName.contains(".resume") {
        ramps[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return ramps
}

@Test(arguments: ["libReadYield.dylib", "libReadYield.O.dylib"])
func aReadRampYieldsItsSelfFieldIfPresent(image: String) async throws {
    guard let ramps = try await readYieldRamps(image) else { return }
    let lines = try #require(ramps["ReadYield.Counter.borrowed.read : Swift.Int"])
    #expect(lines.contains("yield self.count"), "\(lines)")
    #expect(!lines.contains { $0.hasPrefix("return") || $0 == "yield ?" }, "\(lines)")
    // The ordinary getter of the same storage still returns it (-O folds
    // it onto other bodies, where it has no name of its own).
    if let getter = ramps["ReadYield.Counter.plain.getter : Swift.Int"] {
        #expect(getter.contains("return self.count"), "\(getter)")
    } else {
        #expect(image.contains(".O."))
    }
}

/// What is not one integer word loaded from self stays `yield ?`: a
/// call's result, a Double (yielded in d0), a Bool (less than a word), a
/// struct's field (it arrives in an argument register), and a function
/// with a read accessor's name that returns no continuation
/// (readyieldfake.s), a String (two words), an Int read through a
/// pointer, and a modify ramp whose x1 is that pointer: an address
/// loaded from self, not the Int the accessor names.
@Test(arguments: ["libReadYield.dylib", "libReadYield.O.dylib"], [
    "ReadYield.Counter.scaled.read : Swift.Int", "ReadYield.Counter.ratio.read : Swift.Double",
    "ReadYield.Counter.flag.read : Swift.Bool", "ReadYield.Pair.borrowed.read : Swift.Int",
    "ReadYield.Counter.impostor.read : Swift.Int", "ReadYield.Counter.label.read : Swift.String",
    "ReadYield.Counter.slot.read : Swift.Int", "ReadYield.Counter.slot.modify : Swift.Int",
])
func anUnprovedReadYieldStaysDeclinedIfPresent(image: String, name: String) async throws {
    guard let ramps = try await readYieldRamps(image) else { return }
    let lines = try #require(ramps[name], "\(ramps.keys.sorted())")
    #expect(lines.contains("yield ?"), "\(lines)")
    #expect(lines.filter { $0.hasPrefix("yield") }.count == 1, "\(lines)")
}
