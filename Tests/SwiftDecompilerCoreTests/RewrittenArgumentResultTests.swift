import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function with no signature that puts its first argument back in x0
/// after its last call returns it, as far as the code says. An x0 it
/// never wrote is no evidence of a result.

private func body(_ path: String, _ name: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name || $0.symbol == name }, "\(name)")
    return function.renderStructured()
}

/// `Owned::Owned(long)` ends `mov x0, x19; ret`: the Apple arm64 C++ ABI
/// returns the object from a constructor. It read `return // x0 = ?`.
@Test func aConstructorReturnsItsObjectIfPresent() async throws {
    let path = "Fixtures/Sample/libCxxLifeUse.O.dylib"
    guard let constructor = try await body(path, "__ZN5OwnedC2El") else { return }
    #expect(constructor.contains("return // x0 = arg0"), "\(constructor)")
    #expect(!constructor.contains("x0 = ?"), "\(constructor)")
    // `cxxLog(long)` stores its argument and never writes x0.
    let log = try #require(try await body(path, "__Z6cxxLogl"))
    #expect(!log.contains("x0 ="), "\(log)")
}

/// Where the function wrote d0 as well, the two registers stay unsaid
/// together: naming x0 alone would drop the d0.
@Test func aRewrittenArgumentBesideAFloatStaysUnsaidIfPresent() async throws {
    guard let witness = try await body("Fixtures/Sample/libContextResultUse.opt.dylib",
                                       "assignWithTake value witness for SelfUse.SelfUseHolder") else { return }
    #expect(witness.contains("return // x0 = ?, d0 = ?"), "\(witness)")
    #expect(!witness.contains("x0 = arg0"), "\(witness)")
}
