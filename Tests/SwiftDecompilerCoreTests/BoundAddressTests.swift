import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A reference to an imported C symbol loads its address from a slot the
/// loader binds. `return &extValue` read `return // x0 = extValue` and
/// `*out = &extValue` read `mem64[arg0] = extValue`: the variable's
/// value (boundaddress.c).
@Test func anImportedCSymbolsAddressIsSpelledAsOneIfPresent() async throws {
    let path = "Fixtures/Sample/libBoundAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try lines("_return_address").contains("return // x0 = &extValue"))
    #expect(try lines("_store_address").contains("mem64[arg0] = &extValue"))
    // A test of the address spells `&` once.
    #expect(try lines("_test_address").contains("return // x0 = ((&extValue == 0) ? 9 : 7)"))
    // The value read through the address is not the address.
    #expect(try !lines("_return_value").contains { $0.contains("&extValue") })
}

/// The zero test of a branch spells the address once too.
@Test func aBranchOnACSymbolsAddressSpellsItOnceIfPresent() async throws {
    let path = "Fixtures/Sample/libWeakAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let read = try #require(functions.first { $0.symbol == "_weak_read" }).renderStructured()
    #expect(read.contains("if (&weakValue == 0)"), "\(read)")
    #expect(!read.contains("&&"), "\(read)")
}

@Test func onlyASymbolNoDemanglerReadsHasACNameIfPresent() throws {
    #expect(Disassembler.ReferenceResolver.hasCName(demangled: nil))
    #expect(!Disassembler.ReferenceResolver.hasCName(demangled: "type metadata for Swift.Int"))
    let path = "Fixtures/Sample/libWeakAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let plain = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: machO, demangleSymbol: { _ in nil })
    #expect(plain.bindsACSymbolAddress(at: 0x4000))
    #expect(plain.bindsACSymbolAddress(at: 0x4008))
    // A symbol a demangler reads says what object it is.
    let swift = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: machO, demangleSymbol: { _ in "a name" })
    #expect(!swift.bindsACSymbolAddress(at: 0x4000))
    // A pointer the program can rewrite, and a slot that binds nothing.
    let pointer = try #require(machO.symbols.first { $0.name == "_valuePointer" }.flatMap { UInt64(exactly: $0.offset) })
    #expect(!plain.bindsACSymbolAddress(at: pointer))
    #expect(!plain.bindsACSymbolAddress(at: 0x4f00))
}

/// A class bound in a slot is named as the class it is, with no `&`.
@Test func aBoundClassIsNotSpelledAsAnAddressIfPresent() async throws {
    let path = "Fixtures/Sample/libWritableTables.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let defaults = try #require(functions.first { $0.displayName == "_makeDefaults" }).renderPseudo()
    #expect(defaults.contains("[NSUserDefaults standardUserDefaults]"), "\(defaults)")
    #expect(!defaults.contains("&"), "\(defaults)")
}
