import Foundation
import MachOKit
import Testing
@testable import SwiftDecompilerCore

private let frozenLevels = ["Onone", "O", "Osize"]
private typealias Record = LibraryEvolutionEvidence.MetadataRecord
private let marked: UInt32 = 0x0200_0007, clear: UInt32 = 0x0000_0007, incomplete: UInt32 = 0x0040_0007

/// frozenkit.swift, built with library evolution. `Fixed` is `@frozen` and
/// travels in x0; `SameSize` has the same storage, is resilient and
/// travels by address. Nothing told them apart, so `takeFixed` read
/// `return ?` like `takeSame`. The value witness tables do.
@Test(arguments: frozenLevels)
func aFrozenStructOfAResilientModuleIsReadDirectlyIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libFrozenKit.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("FrozenKit.\(name)(") }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    // f.n - 3 * k
    let expected = level == "Onone" ? "return (arg0.n - (3 * arg1))" : "return ((arg1 - (arg1 << 2)) + arg0.n)"
    for text in try views("takeFixed") { #expect(text.contains(expected), Comment(rawValue: text)) }
    // The resilient twin is by address, and still declined.
    for text in try views("takeSame") {
        #expect(text.contains("return ?") && !text.contains("arg0.n"), Comment(rawValue: text))
    }
}

/// What the image's metadata shows: the frozen struct borrows the
/// runtime's table for one word, and the resilient one has its own with
/// the addressable-for-dependencies flag.
@Test(arguments: frozenLevels)
func theWitnessTablesTellAFrozenStructFromAResilientOneIfPresent(level: String) throws {
    let path = "Fixtures/Sample/libFrozenKit.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let records = LibraryEvolutionEvidence.metadataRecords(in: machO)
    #expect(records.first { $0.name == "FrozenKit.Fixed" } == Record(name: "FrozenKit.Fixed", isStruct: true, table: .borrowed))
    let same = try #require(records.first { $0.name == "FrozenKit.SameSize" })
    guard case .own(let flags) = same.table else { Issue.record("\(same)"); return }
    #expect(same.isStruct && flags & LibraryEvolutionEvidence.addressableForDependenciesFlag != 0)
    let exported = LibraryEvolutionEvidence.exportedTypes(in: machO)
    #expect(LibraryEvolutionEvidence.frozenStructs(among: exported, in: machO) == ["FrozenKit.Fixed"])
}

/// The proof is how one compiler computes one flag. An image stamped by
/// any other compiler is not asked: the same bytes with the stamp's minor
/// version changed prove nothing, and `takeFixed` is declined again.
@Test func anImageOfAnUnmeasuredCompilerProvesNoFrozenStructIfPresent() async throws {
    let path = "Fixtures/Sample/libFrozenKit.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let original = try BinaryLoader.load(path: path)
    let section = try #require(original.sections.first { $0.sectionName == "__objc_imageinfo" })
    var bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    // { version, flags }: the flags word's third byte is the minor version.
    let minor = Int(section.offset) + 4 + 2
    #expect(bytes[minor] == 4 && bytes[minor + 1] == 6)
    bytes[minor] = 5
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("swiftdc-frozen-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let patched = directory.appendingPathComponent("libFrozenKit.O.dylib").path
    try bytes.write(to: URL(fileURLWithPath: patched))
    let machO = try BinaryLoader.load(path: patched)
    let exported = LibraryEvolutionEvidence.exportedTypes(in: machO)
    #expect(exported.contains("FrozenKit.Fixed"))
    #expect(LibraryEvolutionEvidence.frozenStructs(among: exported, in: machO).isEmpty)
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: patched) }
    let take = try #require(functions.first { $0.displayName.hasPrefix("FrozenKit.takeFixed(") }).renderStructured()
    #expect(take.contains("return ?"), Comment(rawValue: take))
}

/// A record is read only where the symbol's address holds struct or enum
/// metadata: with the kind word of `Fixed` changed, it has none.
@Test func aMetadataSymbolWithoutItsKindWordIsNoRecordIfPresent() throws {
    let path = "Fixtures/Sample/libFrozenKit.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let original = try BinaryLoader.load(path: path)
    let symbol = try #require(original.symbols.first { $0.name == "_$s9FrozenKit5FixedVN" })
    let offset = try #require(original.fileOffset(of: UInt64(symbol.offset)))
    var bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    #expect(bytes[Int(offset)] == 0 && bytes[Int(offset) + 1] == 2)
    bytes[Int(offset) + 1] = 3
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("swiftdc-frozen-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let patched = directory.appendingPathComponent("libFrozenKit.O.dylib").path
    try bytes.write(to: URL(fileURLWithPath: patched))
    let records = LibraryEvolutionEvidence.metadataRecords(in: try BinaryLoader.load(path: patched))
    #expect(!records.contains { $0.name == "FrozenKit.Fixed" })
    #expect(records.contains { $0.name == "FrozenKit.SameSize" })
}

/// A dyld cache image's value witness slots are not chained fixups, so
/// it has no records and none of its structs is proven frozen.
@Test func aDyldCacheImageHasNoMetadataRecords() throws {
    guard let machO = try? BinaryLoader.loadFromDyldCache(
        cachePath: nil, selector: .path("/usr/lib/swift/libswiftObservation.dylib")) else { return }
    let exported = LibraryEvolutionEvidence.exportedTypes(in: machO)
    #expect(!exported.isEmpty)
    #expect(LibraryEvolutionEvidence.metadataRecords(in: machO).isEmpty)
    #expect(LibraryEvolutionEvidence.frozenStructs(among: exported, in: machO).isEmpty)
}

@Test func onlySwiftSixPointFourIsAMeasuredCompiler() {
    #expect(LibraryEvolutionEvidence.witnessFlagsAreMeasured(major: 6, minor: 4))
    for (major, minor) in [(6, 3), (6, 5), (5, 4), (7, 4), (0, 0), (6, 0)] {
        #expect(!LibraryEvolutionEvidence.witnessFlagsAreMeasured(major: major, minor: minor), "\(major).\(minor)")
    }
}

/// The rule on its own, over records.
@Test func aStructIsFrozenOnlyWhereItsModuleMarksResilientTables() {
    func frozen(_ records: [Record], exported: Set<String> = ["M.A", "M.B", "M.E", "N.A"]) -> Set<String> {
        LibraryEvolutionEvidence.frozenStructs(among: exported, records: records)
    }
    let marker = Record(name: "M.B", isStruct: true, table: .own(flags: marked))
    // A borrowed table or a clear own one, beside a marked table of the module.
    #expect(frozen([marker, Record(name: "M.A", isStruct: true, table: .borrowed)]) == ["M.A"])
    #expect(frozen([marker, Record(name: "M.A", isStruct: true, table: .own(flags: clear))]) == ["M.A"])
    // An enum's marked table shows the compiler marks, and is no struct.
    #expect(frozen([Record(name: "M.E", isStruct: false, table: .own(flags: marked)),
                    Record(name: "M.A", isStruct: true, table: .borrowed)]) == ["M.A"])
    #expect(frozen([marker, Record(name: "M.E", isStruct: false, table: .own(flags: clear))]).isEmpty)
    // No marked table in the module: an older compiler, nothing proven.
    #expect(frozen([Record(name: "M.A", isStruct: true, table: .borrowed)]).isEmpty)
    #expect(frozen([Record(name: "M.A", isStruct: true, table: .own(flags: clear))]).isEmpty)
    // Another module's marked table says nothing about this one.
    #expect(frozen([Record(name: "N.A", isStruct: true, table: .own(flags: marked)),
                    Record(name: "M.A", isStruct: true, table: .borrowed)]).isEmpty)
    // Marked itself, or incomplete.
    #expect(frozen([marker]).isEmpty)
    #expect(frozen([marker, Record(name: "M.A", isStruct: true, table: .own(flags: incomplete))]).isEmpty)
    // Not exported: internal, and not this rule's to say.
    #expect(frozen([marker, Record(name: "M.A", isStruct: true, table: .borrowed)], exported: ["M.B"]).isEmpty)
    // Two records of one name that disagree, in either order, and two that agree.
    let own = Record(name: "M.A", isStruct: true, table: .own(flags: marked))
    let lent = Record(name: "M.A", isStruct: true, table: .borrowed)
    #expect(frozen([marker, lent, own]).isEmpty)
    #expect(frozen([marker, own, lent]).isEmpty)
    #expect(frozen([marker, lent, lent]).isEmpty)
}
