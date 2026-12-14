import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C++ function that returns a nontrivial value builds it at the
/// address in x8. cxxlifeuse.swift's `owned` passes a stack slot there
/// (`add x8, sp, #8; bl makeOwned`), and the call read `makeOwned(arg0)`,
/// the same as `makePair(arg0)`, whose two longs come back in x0 and x1.

@Test func aCxxResultDestinationNeedsACalleeThatReadsX8() {
    let slot = AbstractValue.frame(-0x28)
    #expect(Disassembler.cxxResultDestination(callee: "_Z9makeOwnedl", convention: .indirect(sizeBytes: nil), buffer: slot) == slot)
    // A callee whose body never reads x8, or whose use is unknown.
    #expect(Disassembler.cxxResultDestination(callee: "_Z8makePairl", convention: .direct, buffer: slot) == nil)
    #expect(Disassembler.cxxResultDestination(callee: "_Z9makeOwnedl", convention: nil, buffer: slot) == nil)
    // Not a C++ function: a Swift indirect result has its own model.
    #expect(Disassembler.cxxResultDestination(callee: "M.make() -> M.Big", convention: .indirect(sizeBytes: nil), buffer: slot) == nil)
    #expect(Disassembler.cxxResultDestination(callee: "make_owned", convention: .indirect(sizeBytes: nil), buffer: slot) == nil)
    // An x8 that is not a slot of this frame.
    #expect(Disassembler.cxxResultDestination(callee: "_Z9makeOwnedl", convention: .indirect(sizeBytes: nil), buffer: .unknown) == nil)
    #expect(Disassembler.cxxResultDestination(callee: "_Z9makeOwnedl", convention: .indirect(sizeBytes: nil), buffer: .argument(0)) == nil)
    #expect(Disassembler.cxxResultDestination(callee: "_Z9makeOwnedl", convention: .indirect(sizeBytes: nil), buffer: nil) == nil)
}

@Test(arguments: ["libCxxLifeUse.O.dylib", "libCxxLifeUse.Onone.dylib"])
func aCxxCallSaysWhereItsResultIsBuiltIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("CxxLifeUse.\(name)(") }, "\(name)").renderStructured()
    }
    let owned = try text("owned")
    #expect(owned.contains("makeOwned(result: local_"), "\(owned)")
    #expect(!owned.contains("makeOwned(arg0)"), "\(owned)")
    // Two longs come back in registers: no destination.
    let pair = try text("pair")
    #expect(pair.contains("makePair(") && !pair.contains("result:"), "\(pair)")
    // A constructor's object is its first argument, not a result buffer.
    let construct = try text("construct")
    #expect(construct.contains("Made::Made(local_") && !construct.contains("result:"), "\(construct)")
}
