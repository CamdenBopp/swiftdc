import Foundation
import Testing
@testable import SwiftDecompilerCore

/// superclient.swift (sprint #136): a super call into a resilient class
/// calls what `method lookup function for SuperKit.Base` returns for
/// Base's metadata and the method's descriptor. That is the declared
/// method, entered with self in x20.
@Test(arguments: ["Onone", "O", "Osize"])
func aResilientSuperCallNamesItsDescriptorsMethodIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libSuperClient.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let f = try #require(functions.first { $0.displayName == "SuperClient.Derived.f() -> Swift.Int" })
        .renderStructured()
    #expect(f.contains("let r0 = SuperKit.Base.f(self: self)"), Comment(rawValue: f))
    #expect(f.contains("return (r0 + 1)"), Comment(rawValue: f))
    let g = try #require(functions.first { $0.displayName == "SuperClient.Derived.g(Swift.Int) -> Swift.Int" })
        .renderStructured()
    #expect(g.contains("let r0 = SuperKit.Base.g(self: self, arg0)"), Comment(rawValue: g))
    #expect(!f.contains("unresolved") && !g.contains("unresolved"), Comment(rawValue: f + g))
}

/// superneg.s: the lookup names a method only when the metadata, the
/// lookup function and the descriptor are all one class's. Another
/// class's metadata, descriptor or lookup leaves the call unresolved.
@Test func aMethodLookupOfAnotherClassNamesNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libSuperNeg.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == "SuperNeg.\(name)() -> Swift.Int" }).renderStructured()
    }
    let same = try render("same")
    #expect(same.contains("return SuperKit.Base.f(self: ?)"), Comment(rawValue: same))
    for name in ["wrongMeta", "wrongDesc", "wrongLookup"] {
        let text = try render(name)
        #expect(text.contains("unresolved call") && !text.contains("Base.f(self"), Comment(rawValue: text))
    }
}
