import Testing
import Foundation
@testable import SwiftDecompilerCore

/// A return where the function wrote d0 after its last call, and x0 is
/// only what that call left, comments d0 (staleresultregister.c).
/// `staleSink` provably leaves x0 alone, so x0 after it is the buffer the
/// caller passed: `keepFP`, which returns a double, read
/// `return // x0 = local_60`.
private func staleBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

@Test(arguments: ["libStaleResultRegister.O0.dylib", "libStaleResultRegister.dylib"])
func aCallsLeftoverArgumentIsNoResultCommentIfPresent(image: String) async throws {
    guard let bodies = try await staleBodies(image) else { return }
    let fp = try #require(bodies["_keepFP"], "\(bodies.keys.sorted())")
    #expect(fp.contains("return // d0 = ?"), "\(fp)")
    #expect(!fp.contains { $0.contains("x0 =") }, "\(fp)")
    let int = try #require(bodies["_keepInt"])
    #expect(int.contains("return // x0 = ?"), "\(int)")
}

/// With no d0 written, what x0 still holds after the call is shown, as
/// `aStackBufferLeftInX0IsTheUnprovenResultIfPresent` pins.
@Test(arguments: ["libStaleResultRegister.O0.dylib", "libStaleResultRegister.dylib"])
func aLeftoverX0WithNoWrittenD0IsStillShownIfPresent(image: String) async throws {
    guard let bodies = try await staleBodies(image) else { return }
    let none = try #require(bodies["_noResult"])
    #expect(none.contains { $0.hasPrefix("return // x0 = local_") }, "\(none)")
}

/// A value the function writes to x0 after the call is still shown.
@Test(arguments: ["libStaleResultRegister.O0.dylib", "libStaleResultRegister.dylib"])
func aResultWrittenAfterTheCallIsStillCommentedIfPresent(image: String) async throws {
    guard let bodies = try await staleBodies(image) else { return }
    let konst = try #require(bodies["_konst"], "\(bodies.keys.sorted())")
    #expect(konst.contains("return // x0 = 42"), "\(konst)")
}

/// Both registers written after the call: the known x0 is kept.
@Test(arguments: ["libStaleResultRegister.O0.dylib", "libStaleResultRegister.dylib"])
func aWrittenX0BesideAWrittenD0IsStillShownIfPresent(image: String) async throws {
    guard let bodies = try await staleBodies(image) else { return }
    let both = try #require(bodies["_bothWritten"], "\(bodies.keys.sorted())")
    #expect(both.contains("return // x0 = 7"), "\(both)")
}
