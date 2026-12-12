import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 224 (U01-a). The link entry of a `dynamic` function (`…TX`)
/// is named where the lookup and a replacement's thunk pass it
/// (dynreplbase.swift, dynreplprovider.swift). It rendered as a bare
/// address: `swift_getFunctionReplacement(0x8000, …)`.
private func linkEntryBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

@Test(arguments: ["libDynReplBase.O.dylib", "libDynReplBase.Onone.dylib"])
func aDynamicFunctionsLookupNamesItsLinkEntryIfPresent(image: String) async throws {
    guard let bodies = try await linkEntryBodies(image) else { return }
    let value = try #require(bodies["DynReplBase.value(Swift.Int) -> Swift.Int"], "\(bodies.keys.sorted())")
    #expect(value.contains("let r0 = swift_getFunctionReplacement(&dynamically replaceable variable for "
                           + "DynReplBase.value(Swift.Int) -> Swift.Int, DynReplBase.value(Swift.Int) -> Swift.Int)"), "\(value)")
    // The original body is still only the arm with no replacement.
    // The other arm is the replacement (DynamicReplacementRecordTests).
    #expect(value.contains("return (arg0 + 1)") && value.contains("return replacement of DynReplBase.value(arg0)"), "\(value)")
}

/// A replacement reaches the implementation it replaced through its own
/// link entry, not the original's.
@Test(arguments: ["libDynReplProvider.O.dylib", "libDynReplProvider.Onone.dylib"])
func aReplacementsThunkNamesItsOwnLinkEntryIfPresent(image: String) async throws {
    guard let bodies = try await linkEntryBodies(image) else { return }
    let thunk = try #require(
        bodies["dynamically replaceable thunk for DynReplProvider.replacedValue(Swift.Int) -> Swift.Int"], "\(bodies.keys.sorted())")
    // The record for that entry names what it replaces, so the lookup and
    // the jump read as one call (DynamicReplacementRecordTests).
    #expect(thunk.contains("previous implementation of DynReplBase.value(arg0)"), "\(thunk)")
}

/// A thunk the records do not resolve (a method's) still names the entry.
@Test(arguments: ["libDynReplSame.O.dylib", "libDynReplSame.Onone.dylib"])
func anUnresolvedThunkNamesItsOwnLinkEntryIfPresent(image: String) async throws {
    guard let bodies = try await linkEntryBodies(image) else { return }
    let thunk = try #require(
        bodies["dynamically replaceable thunk for DynReplSame.Holder.getReplaced() -> Swift.Int"], "\(bodies.keys.sorted())")
    #expect(thunk.contains("indirect_jump(swift_getOrigOfReplaceable(&dynamically replaceable variable for "
                           + "DynReplSame.Holder.getReplaced() -> Swift.Int))"), "\(thunk)")
}

/// Only a `…TX` symbol that demangles as a link entry is named this way.
@Test func onlyALinkEntrySymbolIsNamedAsOne() {
    let entry = "dynamically replaceable variable for M.f() -> ()"
    func name(_ symbol: String, _ demangled: String?) -> String? {
        Disassembler.DataSymbolNames.variableName(of: symbol) { _ in demangled }
    }
    #expect(name("_$s1M1fyyFTX", entry) == entry)
    // The same suffix on a symbol that demangles as something else, or not at all.
    #expect(name("_$s1M1fyyFTX", "M.f() -> ()") == nil)
    #expect(name("_$s1M1fyyFTX", nil) == nil)
    // The replacement key (`…Tx`) is no link entry.
    #expect(name("_$s1M1fyyFTx", "dynamically replaceable key for M.f() -> ()") == nil)
    // A global variable is still named by its own rule.
    #expect(name("_$s1M1gSivp", "M.g : Swift.Int") == "M.g")
    #expect(name("_counterTX", nil) == "counterTX")
}
