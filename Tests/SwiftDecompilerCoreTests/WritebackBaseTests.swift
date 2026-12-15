import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A pre- or post-indexed access moves its base register, so a later
/// statement that names that register does not say which of its values
/// it means. `mem64[x21 + 0x10] = 1; mem64[x21] = arg0` read as arg0
/// stored at the object's isa, though both stores hit r0 + 0x10
/// (libCoroAccessors.opt `make`, found by the sprint #201 agent); in a
/// leaf, `mem64[arg0 + 0x8] = arg1; mem64[x0] = arg2` (writeback.s). The
/// moved register now reads `?`.
@Test(arguments: [
    ("libCoroAccessors.opt.dylib", "CoroAccessors.make(", "mem64[?] = arg0", "mem64[x21] ="),
    ("libWriteback.dylib", "_preIndexed", "mem64[?] = arg2", "mem64[x0] ="),
    ("libWriteback.dylib", "_postIndexed", "mem64[?] = arg2", "mem64[x0] ="),
])
func aRegisterMovedByWritebackIsNotNamedIfPresent(image: String, name: String, expected: String, wrong: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(name) })
    let text = function.renderStructured()
    #expect(text.contains(expected), "\(text)")
    #expect(!text.contains(wrong), "\(text)")
}

/// The writeback access itself addresses through the register before it
/// moves, so it keeps the name: only the other accesses lose it.
@Test func theWritebackAccessKeepsItsBaseIfPresent() async throws {
    let path = "Fixtures/Sample/libCoroAccessors.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let make = try #require(functions.first { $0.displayName.hasPrefix("CoroAccessors.make(") })
    #expect(make.renderStructured().contains("mem64[r0 + 0x10] = 1"), "\(make.renderStructured())")
}

/// Only a store a writeback reaches loses the name. A register written
/// again after it (`ldr x0, [x3]`) names its new value, and a store no
/// writeback of the register reaches keeps it: `mem64[r1 + 0x20] = x8`
/// in `spanningFieldOracle` (x24, the bound allocation), whose x24
/// writebacks come later.
@Test(arguments: [
    ("libWriteback.dylib", "_redefined", "mem64[x0] = arg2"),
    ("libImportedReceiver.opt.dylib", "ImportedSelf.spanningFieldOracle(", "mem64[r1 + 0x20] = x8"),
])
func aRegisterNoWritebackReachesKeepsItsNameIfPresent(image: String, name: String, expected: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(name) })
    #expect(function.renderStructured().contains(expected), "\(function.renderStructured())")
}
