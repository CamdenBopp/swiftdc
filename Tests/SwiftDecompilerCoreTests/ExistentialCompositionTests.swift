import Foundation
import Testing
@testable import SwiftDecompilerCore

private func existCompStructured(_ level: String, _ name: String) async throws -> String? {
    let path = "Fixtures/Sample/libExistComp.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix("ExistComp.\(name)(") }).renderStructured()
}

/// existcomp.swift (sprint #142): a composition's container holds one
/// table per protocol after its metadata, in the order the mangling
/// prints. `any Zed & Alpha` prints `Alpha & Zed`: the call through
/// +0x28 is Zed's, the one through +0x20 Alpha's.
@Test(arguments: ["Onone", "O"])
func aCompositionsTablesNameTheirOwnProtocolsIfPresent(level: String) async throws {
    guard let za = try await existCompStructured(level, "za") else { return }
    #expect(za.contains("let r0 = ExistComp.Zed requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: za))
    #expect(za.contains("ExistComp.Alpha requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: za))
    let qp = try #require(try await existCompStructured(level, "qp"))
    #expect(qp.contains("let r0 = ExistComp.Q requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: qp))
    #expect(qp.contains("ExistComp.P requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: qp))
    let pq = try #require(try await existCompStructured(level, "pq"))
    #expect(pq.contains("let r0 = ExistComp.P requirement 0 (method) witness for arg0(self: ?)"), Comment(rawValue: pq))
    let onlyZed = try #require(try await existCompStructured(level, "onlyZed"))
    #expect(onlyZed.contains("return (ExistComp.Zed requirement 0 (method) witness for arg0(self: ?) + 11)"),
            Comment(rawValue: onlyZed))
}

/// A class-bound composition and one with an `@objc` protocol take the
/// object and their tables in registers: another layout, named nothing.
@Test(arguments: ["Onone", "O", "Osize"])
func aClassBoundCompositionNamesNoRequirementIfPresent(level: String) async throws {
    for name in ["classBound", "objcMix"] {
        guard let text = try await existCompStructured(level, name) else { return }
        #expect(!text.contains("requirement") && text.contains("unresolved call"), Comment(rawValue: text))
    }
}

/// A member whose protocol descriptor is in another image leaves every
/// table's place unknown: in `any AAKit.Ant & P` Ant's table is at +0x20,
/// and read without it P's would be taken for the first, naming the call
/// to `ant()` as P's requirement.
@Test(arguments: ["Onone", "O", "Osize"])
func aCompositionWithAnImportedMemberNamesNoRequirementIfPresent(level: String) async throws {
    guard let text = try await existCompStructured(level, "antP") else { return }
    #expect(!text.contains("requirement"), Comment(rawValue: text))
}
