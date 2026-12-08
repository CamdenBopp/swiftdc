import Foundation
import Testing
@testable import SwiftDecompilerCore

/// accessorkeys.swift. An in-image generic type's metadata accessor takes
/// the request, then its descriptor's key arguments: up to three in
/// registers, past three one pointer to them all. Its body reads none of
/// them, so laid out from the body every call read `(…)`.
@Test(arguments: ["Onone", "O", "Osize"])
func aGenericMetadataAccessorTakesItsDescriptorsKeyArgumentsIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libAccessorKeys.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func function(_ name: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName.hasPrefix("AccessorKeys.\(name)<") || $0.displayName.hasPrefix("AccessorKeys.\(name)(") },
                     "no \(name)")
    }
    /// The `args(…)` of the call to `type`'s accessor in `name`.
    func keys(_ name: String, _ type: String) throws -> String {
        let listing = try function(name).render()
        let line = try #require(listing.split(separator: "\n").first { $0.contains("; type metadata accessor for AccessorKeys.\(type)  ") && $0.contains("  args(") },
                                Comment(rawValue: listing))
        return String(line[try #require(line.range(of: "  args(")).upperBound...].dropLast())
    }
    // The swapped order is the caller's: S2<U, T> passes U first.
    #expect(try keys("fwdS2swap", "S2") == "0, type metadata for B, type metadata for A")
    #expect(try keys("fwdS3", "S3") == "0, type metadata for A, type metadata for B, type metadata for C")
    #expect(try keys("fwdE1", "E1") == "0, type metadata for A")
    #expect(try keys("fwdC2", "C2") == "0, type metadata for A, type metadata for B")
    // A conformance's witness table is a key argument after the metadata.
    #expect(try keys("fwdSP", "SP") == "0, type metadata for A, ?")
    // Four keys pass as one pointer.
    #expect(try keys("fwdSPQ", "SPQ").split(separator: ",").count == 2)
    // A pack's length and pointer are keys too: A, the length, the pack.
    #expect(try keys("fwdVQ", "VQ").split(separator: ",").count == 4)
    // A non-generic accessor takes the request alone, and its value still
    // names the type.
    let plain = try function("concPlainC").renderStructured()
    #expect(plain.contains("AccessorKeys.sink(AccessorKeys.PlainC.self)"), Comment(rawValue: plain))
}

@Test func anAccessorClaimedWithTwoKeyCountsHasNoLayout() {
    let counts = MetadataSymbolizer.accessorKeyCounts(claims: [
        (0x100, 2), (0x100, 2),   // one count twice: kept
        (0x200, 1), (0x200, 3),   // two counts: declined
        (0x300, 0),               // non-generic: no layout
        (0x400, 2), (0x400, 0),   // generic and non-generic: declined
    ])
    #expect(counts == [0x100: 2])
}

/// genexlib.swift's `gHold` at -O: `Holder<T>`'s accessor value is the
/// `self` of `__allocating_init`. The structured string fold stripped its
/// key as plumbing, leaving `Holder(0)`, the call a non-generic type's
/// accessor makes.
@Test func aNestedGenericAccessorValueKeepsItsKeysIfPresent() async throws {
    let path = "Fixtures/Sample/libGenExLib.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let render = try #require(functions.first { $0.displayName.hasPrefix("GenExLib.gHold<") }).renderStructured()
    #expect(render.contains("type metadata accessor for GenExLib.Holder(0, type metadata for A)"), Comment(rawValue: render))
}

/// A type metadata completion function requests each field's metadata
/// (request 0x13f) and tests the state the accessor returns in x1, `cmp
/// x1, #0x3f; b.hi`. The accessor call is hidden as generic plumbing, so
/// the test read `if (x1 >ᵁ 0x3f)`, as if of the x1 the function was
/// handed, and S3's three tests of three calls printed alike. A register
/// a call wrote, other than its result in x0, is `?`.
@Test(arguments: ["O", "Osize"])
func aStateACallLeftInX1IsNoIncomingRegisterIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libAccessorKeys.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let completion = try #require(functions.first { $0.displayName == "type metadata completion function for AccessorKeys.S3" })
        .renderStructured()
    #expect(completion.components(separatedBy: "if (? >ᵁ 0x3f)").count == 4, Comment(rawValue: completion))
    #expect(!completion.contains("x1 >ᵁ"), Comment(rawValue: completion))
}
