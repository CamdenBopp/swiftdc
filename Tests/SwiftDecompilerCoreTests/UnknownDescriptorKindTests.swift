import Foundation
import MachOKit
import MachOSwiftSection
import Testing
@testable import SwiftDecompilerCore

/// A method or protocol requirement descriptor whose flags spell a kind this
/// reader does not know. Four bits hold the kind; six values are defined for
/// a method and nine for a requirement. No compiler emits another yet, so the
/// image is `libAsyncMethods.opt.stripped.dylib` with those four bits set to
/// 15 in every class method descriptor and every requirement of a conformed
/// protocol. The oracle for which address is which member is the unstripped
/// build's symbol table.
///
/// True behaviour: nothing is known about such a slot, so it gets no name
/// and binds no `self`. An override of it is still an override, and says
/// only that.

private let unstrippedFixture = "Fixtures/Sample/libAsyncMethods.opt.dylib"
private let strippedFixture = "Fixtures/Sample/libAsyncMethods.opt.stripped.dylib"

private let animalLegs = "_$s12AsyncMethods6AnimalC4legsSiyF"
private let dogLegs = "_$s12AsyncMethods3DogC4legsSiyF"
private let boxSize = "_$s12AsyncMethods3BoxVAA7FetcherA2aDP4sizeSiyFTW"

/// The kind field of both flag words, and a value neither enum defines.
private let kindMask: UInt32 = 0xf
private let unknownKind: UInt32 = 0xf

private func symbolAddresses(_ path: String) throws -> [String: UInt64] {
    let machO = try BinaryLoader.load(path: path)
    var byName: [String: UInt64] = [:]
    for symbol in machO.symbols where symbol.offset > 0 { byName[symbol.name] = UInt64(symbol.offset) }
    return byName
}

/// The stripped fixture with the kind of the chosen descriptors made
/// unknown, written to a temporary file, and how many of each were changed.
private func withUnknownKinds(methods: Bool, requirements: Bool) throws -> (url: URL, methods: Int, requirements: Int) {
    let machO = try BinaryLoader.load(path: strippedFixture)
    var flagOffsets: [Int] = []
    var methodCount = 0, requirementCount = 0
    if methods {
        for type in UnrecordedTypes.all(in: machO) {
            guard case .class(let model) = type else { continue }
            for method in model.methodDescriptors {
                flagOffsets.append(method.offset)
                methodCount += 1
            }
        }
    }
    if requirements {
        var seen: Set<Int> = []
        for conformance in try machO.swift.protocolConformances {
            guard let descriptor = conformance.protocol?.resolved,
                  let proto = try? MachOSwiftSection.Protocol(descriptor: descriptor, in: machO.context)
            else { continue }
            for requirement in proto.requirements where seen.insert(requirement.offset).inserted {
                flagOffsets.append(requirement.offset)
                requirementCount += 1
            }
        }
    }
    var data = try Data(contentsOf: URL(fileURLWithPath: strippedFixture))
    for offset in flagOffsets {
        let range = offset ..< offset + MemoryLayout<UInt32>.size
        let flags = data.subdata(in: range).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        let patched = (flags & ~kindMask) | unknownKind
        withUnsafeBytes(of: patched.littleEndian) { data.replaceSubrange(range, with: $0) }
    }
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("swiftdc-unknown-kind-\(UUID().uuidString).dylib")
    try data.write(to: url)
    return (url, methodCount, requirementCount)
}

private func fixturesPresent() -> Bool {
    FileManager.default.fileExists(atPath: unstrippedFixture)
        && FileManager.default.fileExists(atPath: strippedFixture)
}

@Test func aMethodDescriptorOfUnknownKindIsNotNamedIfPresent() async throws {
    guard fixturesPresent() else { return }
    let symbols = try symbolAddresses(unstrippedFixture)
    let legs = try #require(symbols[animalLegs])
    let override = try #require(symbols[dogLegs])

    // The control: with its kind intact the slot is named and binds `self`.
    let intact = try BinaryLoader.load(path: strippedFixture)
    let intactNames = await withStableDependencies { MetadataSymbolizer().functionNames(in: intact) }
    #expect(intactNames.unique[legs] == "AsyncMethods.Animal.method")
    #expect(intactNames.unique[override] == "AsyncMethods.Dog.method")
    #expect(SelfTypeIndex.build(in: intact).binding(for: legs) != nil)

    let image = try withUnknownKinds(methods: true, requirements: false)
    defer { try? FileManager.default.removeItem(at: image.url) }
    try #require(image.methods > 0, "no class method descriptor was found to change")
    let machO = try BinaryLoader.load(path: image.url.path)
    let names = await withStableDependencies { MetadataSymbolizer().functionNames(in: machO) }
    #expect(names.unique[legs] == nil, "named \(names.unique[legs] ?? "")")
    #expect(names.folded[legs] == nil)
    #expect(SelfTypeIndex.build(in: machO).binding(for: legs) == nil)
    // The override's own record is intact; what it overrides has no kind.
    #expect(names.unique[override] == "AsyncMethods.Dog.override")
}

@Test func aRequirementOfUnknownKindNamesNoWitnessIfPresent() async throws {
    guard fixturesPresent() else { return }
    let symbols = try symbolAddresses(unstrippedFixture)
    let witness = try #require(symbols[boxSize])

    let intact = try BinaryLoader.load(path: strippedFixture)
    let intactNames = await withStableDependencies { MetadataSymbolizer().functionNames(in: intact) }
    #expect(intactNames.unique[witness] == "Box: Fetcher.method")

    let image = try withUnknownKinds(methods: false, requirements: true)
    defer { try? FileManager.default.removeItem(at: image.url) }
    try #require(image.requirements > 0, "no protocol requirement was found to change")
    let machO = try BinaryLoader.load(path: image.url.path)
    let names = await withStableDependencies { MetadataSymbolizer().functionNames(in: machO) }
    #expect(names.unique[witness] == nil, "named \(names.unique[witness] ?? "")")
    #expect(names.folded[witness] == nil)
}
