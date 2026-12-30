import Foundation
import MachOKit
import MachOSwiftSection
import Testing
@testable import SwiftDecompilerCore

/// The records that trail a generic context, with a kind the ABI does not
/// define. Each field is
/// file bytes, and MachOSwiftSection force-unwrapped the enum made from
/// each.
///
/// `libDescriptorKinds.dylib` (descriptor_kinds.swift) has one type for each
/// record; each test corrupts one field of one record. True behaviour: the
/// record's type cannot be described and is named as not rendered, every
/// other type prints as before, and nothing stops the program.
private let fixture = "Fixtures/Sample/libDescriptorKinds.dylib"


/// The generic context of the struct whose name ends in `name`.
private func genericContext(of name: String, in machO: MachOFile) throws -> TypeGenericContext {
    for type in UnrecordedTypes.all(in: machO) {
        guard case .struct(let model) = type,
              let typeName = try? model.descriptor.name(in: MachOContext(machO)), typeName == name
        else { continue }
        return try #require(model.genericContext, "\(name) has no generic context")
    }
    Issue.record("no struct named \(name) in \(fixture)")
    throw CancellationError()
}

/// `interface` and `dump` of the fixture with `bytes` written at `offset`.
private func rendered(writing bytes: [UInt8], at offset: Int) async throws -> (interface: String, dump: String) {
    var data = try Data(contentsOf: URL(fileURLWithPath: fixture))
    data.replaceSubrange(offset ..< offset + bytes.count, with: bytes)
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiftdc-generic-record-\(UUID().uuidString).dylib")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let machO = try BinaryLoader.load(path: url.path)
    let interface = try await withStableDependencies { try await InterfaceReconstructor().reconstruct(machO) }
    let dump = await withStableDependencies { await SwiftDeclarationDumper().dump(machO) }
    return (interface, dump)
}

/// The type whose record was corrupted is named as not rendered, with the
/// reason, in both views; it is not declared; and the other four are.
private func expectDeclined(_ name: String, in output: (interface: String, dump: String)) {
    #expect(!output.interface.contains("struct \(name)"), "interface declares \(name)")
    #expect(output.interface.contains("//   struct DescriptorKinds.\(name)"), "interface does not say \(name) is missing")
    #expect(output.dump.contains("// struct DescriptorKinds.\(name): not rendered: unknownGenericRequirement"),
            "dump does not say why \(name) is missing")
    #expect(!output.dump.contains("\nstruct DescriptorKinds.\(name)"), "dump declares \(name)")
    for other in ["Plain", "Bounded", "Constrained", "Sized", "Variadic", "Holder"] where other != name {
        #expect(output.interface.contains("struct \(other)"), "interface lost \(other)")
        #expect(output.dump.contains("struct DescriptorKinds.\(other)"), "dump lost \(other)")
    }
}

private func littleEndian<T: FixedWidthInteger>(_ value: T) -> [UInt8] {
    withUnsafeBytes(of: value.littleEndian) { Array($0) }
}

@Test func aLayoutRequirementOfUndefinedLayoutKindIsReadWithoutATrapIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let machO = try BinaryLoader.load(path: fixture)
    let requirement = try #require(
        try genericContext(of: "Bounded", in: machO).currentRequirements.first { $0.layout.flags.kind == .layout })
    // The content word of a layout requirement is its layout kind; only 0
    // (class) is defined.
    let contentField = requirement.offset + 8
    let output = try await rendered(writing: littleEndian(UInt32(0x7f)), at: contentField)
    expectDeclined("Bounded", in: output)
}

@Test func aRequirementOfUnknownKindIsReadWithoutATrapIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let machO = try BinaryLoader.load(path: fixture)
    let requirement = try #require(
        try genericContext(of: "Constrained", in: machO).currentRequirements.first { $0.layout.flags.kind == .protocol })
    // Five bits hold the kind; 0x1e is between sameShape/invertedProtocols
    // and layout (0x1f), and undefined.
    let flags = (requirement.layout.flags.rawValue & ~0x1f) | 0x1e
    let output = try await rendered(writing: littleEndian(flags), at: requirement.offset)
    expectDeclined("Constrained", in: output)
}

@Test func aValueParameterOfUnknownTypeIsReadWithoutATrapIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let machO = try BinaryLoader.load(path: fixture)
    let value = try #require(try genericContext(of: "Sized", in: machO).currentValues.first)
    // 0 is Int, the only value type defined.
    let output = try await rendered(writing: littleEndian(UInt32(0x7)), at: value.offset)
    // The type is still declared, and so are its members: only the value
    // parameter's type is not known, and it prints as `_`, never as the
    // `Int` it was (MachOSwiftSection 0.29.0; the 0.26.0 fork dropped the
    // whole type).
    #expect(output.interface.contains("struct Sized<let a: _>"), "\(output.interface)")
    #expect(output.dump.contains("struct DescriptorKinds.Sized<let a: _>"), "\(output.dump)")
    #expect(!output.interface.contains("Sized<let a: Int>") && !output.dump.contains("Sized<let a: Swift.Int>"))
    for other in ["Plain", "Bounded", "Constrained", "Variadic", "Holder"] {
        #expect(output.interface.contains("struct \(other)"), "interface lost \(other)")
        #expect(output.dump.contains("struct DescriptorKinds.\(other)"), "dump lost \(other)")
    }
}

@Test func aProtocolSignatureRequirementOfUnknownKindIsReadWithoutATrapIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: fixture) else { return }
    let machO = try BinaryLoader.load(path: fixture)
    let refined = try #require(try machO.swift.protocols.first { $0.name == "Refined" })
    let requirement = try #require(refined.requirementInSignatures.first?.descriptor)
    #expect(requirement.layout.flags.kind == .protocol)
    let flags = (requirement.layout.flags.rawValue & ~0x1f) | 0x1e
    let output = try await rendered(writing: littleEndian(flags), at: requirement.offset)
    // The protocol's signature cannot be stated, so it is not declared.
    // `dump` says so with the reason. `interface` only omits it: its note
    // of what was not declared covers `__swift5_types`, not protocols
    // (OPEN in PRODUCTION-READINESS.md).
    #expect(output.dump.contains("// protocol Refined: not rendered: unknownGenericRequirement"))
    #expect(!output.dump.contains("protocol DescriptorKinds.Refined"))
    #expect(!output.interface.contains("protocol Refined"))
    for other in ["Marker", "Carrier"] {
        #expect(output.interface.contains("protocol \(other)"), "interface lost \(other)")
        #expect(output.dump.contains("protocol DescriptorKinds.\(other)"), "dump lost \(other)")
    }
}
