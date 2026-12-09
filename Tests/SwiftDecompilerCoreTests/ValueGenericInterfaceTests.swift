import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function's value generic parameter prints with its `let` and type.
/// The value marker's children are the parameter and its type, each in a
/// `type` node; the printer read the type as the parameter node's second
/// child, found none, and printed `func vn<A>(_: V<A>)` for `vn<let A:
/// Int>`, a type parameter (valuegenerics.swift; found by the sprint #184
/// agent). Apple's demangler drops the `let` of a value parameter after a
/// type parameter; the interface keeps it.
@Test func aFunctionsValueGenericParameterPrintsAsAValueIfPresent() async throws {
    let path = "Fixtures/Sample/libValueGenerics.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let interface = try await withStableDependencies { try await InterfaceReconstructor().reconstruct(machO) }
    for declaration in ["func vn<let A: Swift.Int>(_: ValueGenerics.V<A>) -> Swift.Int",
                        "func tn<A, let B: Swift.Int>(_: A, _: ValueGenerics.V<B>) -> Swift.Int",
                        "func nt<let A: Swift.Int, B>(_: ValueGenerics.V<A>, _: B) -> Swift.Int"] {
        #expect(interface.contains(declaration), Comment(rawValue: "\(declaration)\n\(interface)"))
    }
    #expect(!interface.contains("func vn<A>"), Comment(rawValue: interface))
}
