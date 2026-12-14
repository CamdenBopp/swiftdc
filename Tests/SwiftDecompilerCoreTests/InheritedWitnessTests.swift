import Foundation
import Testing
@testable import SwiftDecompilerCore

private let inheritedWitnessFixtures = ["Onone", "O", "Osize"].map {
    "Fixtures/Sample/libInheritedWitness.\($0).dylib"
}

private func inheritedWitnessViews(_ path: String) async throws -> (String) throws -> [String] {
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return { member in
        let function = try #require(functions.first { $0.displayName.hasPrefix("InheritedWitness.\(member)<") },
                                    "\(path): \(member)")
        return [function.renderPseudo(), function.renderStructured()]
    }
}

/// `x.one()` on `T: Child`, where `Child: Base`, loads T's Base table from
/// word 1 of its Child table and calls Base's requirement through it. The
/// base-protocol words follow the canonical requirement-signature order, so
/// `Both: Other, Base` keeps Base at word 1 and Other at word 2, and two
/// hops (`Grand: Child: Base`) name the protocol at the end of the path.
/// -Osize outlines the one-requirement calls, so it checks the rest.
@Test func aCallThroughABaseProtocolsTableNamesItsRequirementIfPresent() async throws {
    for path in inheritedWitnessFixtures where FileManager.default.fileExists(atPath: path) {
        let views = try await inheritedWitnessViews(path)
        let outlined = path.hasSuffix(".Osize.dylib")
        var expected: [(String, String)] = [
            ("callTwo", "return InheritedWitness.Base requirement 1 (method) witness for A(self: arg0, "),
            ("callOwn", "InheritedWitness.Child requirement 1 (method) witness for A(self: arg0, "),
            ("secondTwo", "InheritedWitness.Other requirement 0 (method) witness for A(self: arg0, "),
            ("secondTwo", "InheritedWitness.Base requirement 1 (method) witness for B(self: arg1, "),
        ]
        if !outlined {
            expected += [
                ("stockedOne", "InheritedWitness.Base requirement 0 (method) witness for A(self: arg0, "),
                // Base is not class-bound: the object goes in a stack slot and
                // self is its address (`add x20, sp, #8`).
                ("flaggedOne", "InheritedWitness.Base requirement 0 (method) witness for A(self: local_"),
                ("callOne", "InheritedWitness.Base requirement 0 (method) witness for A(self: arg0, "),
                ("bothOne", "InheritedWitness.Base requirement 0 (method) witness for A(self: arg0, "),
                ("bothOther", "InheritedWitness.Other requirement 0 (method) witness for A(self: arg0, "),
                ("grandOne", "InheritedWitness.Base requirement 0 (method) witness for A(self: arg0, "),
            ]
        }
        for (member, call) in expected {
            for text in try views(member) {
                #expect(text.contains(call), "\(path) \(member): \(text)")
                #expect(!text.contains("unresolved call"), "\(path) \(member): \(text)")
            }
        }
        // No requirement of the wrong protocol is named anywhere.
        for text in try views("bothOne") { #expect(!text.contains("Other requirement"), "\(path): \(text)") }
        for text in try views("bothOther") { #expect(!text.contains("Base requirement"), "\(path): \(text)") }
    }
}

/// An associated type's conformance comes from
/// swift_getAssociatedConformanceWitness, not a base-protocol word, so a
/// call through it names nothing.
@Test func anAssociatedConformanceIsNoBaseTableIfPresent() async throws {
    for path in inheritedWitnessFixtures where FileManager.default.fileExists(atPath: path) {
        let views = try await inheritedWitnessViews(path)
        for text in try views("viaAssoc") {
            #expect(text.contains("unresolved call"), "\(path): \(text)")
            #expect(!text.contains("Base requirement"), "\(path): \(text)")
        }
    }
}

/// A generic witness table path is the table, or loads from it at
/// non-zero word offsets, at most three deep. Word 0 is the conformance
/// descriptor, no table.
@Test func aWitnessTablePathIsBaseWordsFromAGenericTable() {
    let table = AbstractValue.genericWitnessTable(0)
    func word(_ value: AbstractValue, _ offset: Int) -> AbstractValue { .loadedFrom(value, offset: offset) }
    #expect(ValueTracer.isGenericWitnessTablePath(table))
    #expect(ValueTracer.isGenericWitnessTablePath(word(table, 8)))
    #expect(ValueTracer.isGenericWitnessTablePath(word(word(table, 8), 16)))
    #expect(ValueTracer.isGenericWitnessTablePath(word(word(word(table, 8), 8), 8)))
    #expect(!ValueTracer.isGenericWitnessTablePath(
        word(word(word(word(table, 8), 8), 8), 8)))
    #expect(!ValueTracer.isGenericWitnessTablePath(word(table, 0)))
    #expect(!ValueTracer.isGenericWitnessTablePath(word(table, 12)))
    #expect(!ValueTracer.isGenericWitnessTablePath(.unknown))
    #expect(!ValueTracer.isGenericWitnessTablePath(word(.unknown, 8)))
}

/// Each step of a table path must be a base-protocol word. The patched
/// callOne loads word 2 of its Child table, Child's own() method, and
/// calls through that as if it were a table: nothing is named.
@Test func aLoadThroughAMethodWordNamesNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libInheritedWitnessPatched.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    for text in try await inheritedWitnessViews(path)("callOne") {
        #expect(text.contains("unresolved call"), "\(text)")
        #expect(!text.contains("requirement"), "\(text)")
    }
}

/// The patched Both's requirement signature gives one table-taking Self
/// entry against two base-protocol words. The two sources disagree on
/// which protocol each word holds, so nothing is named.
@Test func aSignatureThatDisagreesWithTheBaseWordsNamesNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libInheritedWitnessPatched.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let views = try await inheritedWitnessViews(path)
    for member in ["bothOne", "bothOther"] {
        for text in try views(member) {
            #expect(text.contains("unresolved call"), "\(member): \(text)")
            #expect(!text.contains("requirement"), "\(member): \(text)")
        }
    }
    // The unpatched Child is still read: callTwo names Base requirement 1.
    for text in try views("callTwo") { #expect(text.contains("Base requirement 1 (method)"), "\(text)") }
}

/// A base protocol from another image is reached through an indirect
/// pointer in the requirement signature, which is not followed: callFar's
/// call through word 1 of its Near table names nothing.
@Test func anImportedBaseProtocolNamesNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libInheritedRemote.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("InheritedRemote.callFar<") })
    for text in [function.renderPseudo(), function.renderStructured()] {
        #expect(text.contains("unresolved call"), "\(text)")
        #expect(!text.contains("requirement"), "\(text)")
    }
}

/// A requirement names its protocol through a relative pointer whose bit 0
/// means indirect (another image's protocol, through a GOT slot) and bit 1
/// an Objective-C protocol; only a plain pointer is followed.
@Test func onlyADirectProtocolPointerIsFollowed() {
    #expect(Disassembler.ReferenceResolver.directProtocol(from: 0x1000, offset: 0x20) == 0x1020)
    #expect(Disassembler.ReferenceResolver.directProtocol(from: 0x1000, offset: -0x20) == 0xfe0)
    #expect(Disassembler.ReferenceResolver.directProtocol(from: 0x1000, offset: 0x21) == nil)
    #expect(Disassembler.ReferenceResolver.directProtocol(from: 0x1000, offset: 0x22) == nil)
    #expect(Disassembler.ReferenceResolver.directProtocol(from: 0x1000, offset: -0x1f) == nil)
}
