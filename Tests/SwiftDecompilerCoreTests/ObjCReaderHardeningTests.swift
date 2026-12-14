import Foundation
import MachOKit
import Testing
@testable import SwiftDecompilerCore

/// MachOObjCSection's readers on the `class_ro_t` of a Swift class.
/// MachOSwiftSection 0.26.0 reads the method and protocol lists of every
/// Swift class's read-only data to index `@objc` members, and reaches them
/// through Swift metadata, not `__objc_classlist`, so `MachOPreflight`'s
/// Objective-C checks never see them. Each list pointer is file bytes.
/// Found by `Tools/fuzz.swift metadata libGenericClassPacks.dylib 80 4242`,
/// mutant 32: `dump`, `interface` and `analyze` trapped.
///
/// True behaviour: a list that cannot be read holds nothing, and the
/// fixture's classes adopt no protocol and have no `@objc` method, so the
/// output is the intact file's.
private let fixture = "Fixtures/Sample/libGenericClassPacks.dylib"

/// `class_ro_t`, 64-bit: flags, instanceStart, instanceSize, reserved (four
/// u32), then ivarLayout, name, baseMethods (+0x20), baseProtocols (+0x28).
private let baseMethodsField = 0x20
private let baseProtocolsField = 0x28
private let metaclassFlag: UInt32 = 0x1
/// RO_HAS_CXX_STRUCTORS is clear and only the Swift-emitted bit and the
/// metaclass bit are set on these two.
private let swiftClassFlags: UInt32 = 0x80

/// The file offset of the first `class_ro_t` in the image's `__DATA_CONST,
/// __const` that is (or is not) a metaclass's, found by its header.
private func classReadOnlyData(metaclass: Bool, in data: Data, machO: MachOFile) throws -> Int {
    let section = try #require(machO.sections.first {
        $0.segmentName == "__DATA_CONST" && $0.sectionName == "__const"
    })
    func u32(_ at: Int) -> UInt32 { data.subdata(in: at..<at + 4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) } }
    func u64(_ at: Int) -> UInt64 { data.subdata(in: at..<at + 8).withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) } }
    let wanted = swiftClassFlags | (metaclass ? metaclassFlag : 0)
    let start = Int(section.offset), end = start + Int(section.size)
    var found: Int?
    for cursor in stride(from: start, to: end - 0x30, by: 8)
    where u32(cursor) == wanted && u32(cursor + 4) <= u32(cursor + 8) && u32(cursor + 8) <= 0x1000
        && u32(cursor + 12) == 0 && u64(cursor + baseMethodsField) == 0 && u64(cursor + baseProtocolsField) == 0 {
        found = cursor
        break
    }
    return try #require(found, "no class_ro_t with empty lists in \(fixture)")
}

private func interface(of data: Data) async throws -> String {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiftdc-objc-reader-\(UUID().uuidString).dylib")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let machO = try BinaryLoader.load(path: url.path)
    return try await withStableDependencies { try await InterfaceReconstructor().reconstruct(machO) }
}

@Test func aProtocolListThatRunsOffTheFileIsReadAsEmptyIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let intact = try Data(contentsOf: URL(fileURLWithPath: fixture))
    let machO = try BinaryLoader.load(path: fixture)
    let expected = try await interface(of: intact)
    try #require(!expected.isEmpty)

    // A pointer whose target resolves to the start of the file, where the
    // "count" is the Mach-O header's first eight bytes.
    var data = intact
    let readOnly = try classReadOnlyData(metaclass: false, in: data, machO: machO)
    data[readOnly + baseProtocolsField + 6] = 1
    #expect(try await interface(of: data) == expected)
}

@Test func aMethodListMarkedAsAListOfListsInAStandaloneFileIsNotReadIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let intact = try Data(contentsOf: URL(fileURLWithPath: fixture))
    let machO = try BinaryLoader.load(path: fixture)
    let expected = try await interface(of: intact)
    try #require(!expected.isEmpty)

    // The low bit marks a relative list of lists, which only a dyld shared
    // cache has; its entries' offsets then sum to a negative number.
    var data = intact
    let readOnly = try classReadOnlyData(metaclass: true, in: data, machO: machO)
    data[readOnly + baseMethodsField] = 3
    #expect(try await interface(of: data) == expected)
}
