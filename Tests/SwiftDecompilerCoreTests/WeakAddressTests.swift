import Foundation
import Testing
@testable import SwiftDecompilerCore

/// weakaddress.c tests a weak import by its address (`ldr x8, [got];
/// cbz x8`). The test read `if (weakValue == 0)`, which says the
/// variable's value is zero: the slot holds the symbol's address.

@Test func aWeakImportIsTestedByItsAddressIfPresent() async throws {
    let path = "Fixtures/Sample/libWeakAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ symbol: String) throws -> String {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
    }
    let read = try text("_weak_read")
    #expect(read.contains("if (&weakValue == 0) {"), "\(read)")
    #expect(!read.contains("(weakValue == 0)"), "\(read)")
    // A function's name is its address in C; the `&` says the same.
    let call = try text("_weak_call")
    #expect(call.contains("if (&weakFunction == 0) {"), "\(call)")
    // The call itself keeps the plain name.
    #expect(call.contains("weakFunction(") && !call.contains("&weakFunction("), "\(call)")
    // A variable of this image tested by value is no bound address.
    #expect(!(try text("_strong_zero")).contains("&"))
    // Nor is a pointer the program can rewrite, though it starts bound
    // to the same symbol.
    #expect(!(try text("_pointer_zero")).contains("weakValue"))
}

/// A class and a boxed boolean are named as the objects they are.
@Test func onlyAPlainBoundSymbolIsNamedAsAnAddress() {
    typealias R = Disassembler.ReferenceResolver
    #expect(R.namesAnAddress(boundSymbol: "_weakValue", boxed: false))
    #expect(!R.namesAnAddress(boundSymbol: nil, boxed: false))
    #expect(!R.namesAnAddress(boundSymbol: "_OBJC_CLASS_$_NSObject", boxed: false))
    #expect(!R.namesAnAddress(boundSymbol: "___kCFBooleanTrue", boxed: true))
}

@Test func onlyALoadFromABoundSlotIsAnAddressIfPresent() throws {
    let path = "Fixtures/Sample/libWeakAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: machO, demangleSymbol: { _ in nil })
    #expect(!Disassembler.isBoundAddress(.argument(0), resolver: resolver))
    #expect(!Disassembler.isBoundAddress(.immediate(0x4000), resolver: resolver))
    #expect(!Disassembler.isBoundAddress(.address(0x4000), resolver: resolver))
    #expect(Disassembler.isBoundAddress(.loaded(0x4000), resolver: resolver))
    #expect(Disassembler.isBoundAddress(.loaded(0x4008), resolver: resolver))
    // `valuePointer` starts bound to weakValue, in memory the program
    // can write: what it holds later is not known.
    let pointer = try #require(machO.symbols.first { $0.name == "_valuePointer" }.flatMap { UInt64(exactly: $0.offset) })
    #expect(!Disassembler.isBoundAddress(.loaded(pointer), resolver: resolver))
}

/// `weak_call` returns `weakFunction(x)` on one path and -1 on the other
/// (`bl; ret` and `mov w0, #-1; ret`). The first exit read a bare
/// `return` beside `return // x0 = 0xffffffff`.
@Test func aCallsLeftoverIsAResultWhereAnotherReturnWritesOneIfPresent() async throws {
    let path = "Fixtures/Sample/libWeakAddress.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    let call = try lines("_weak_call")
    let after = try #require(call.firstIndex { $0.hasPrefix("weakFunction(") }, "\(call)")
    #expect(call[after + 1] == "return // x0 = ?", "\(call)")
    #expect(call.contains("return // x0 = 0xffffffff"), "\(call)")
    // No return of `call_store` writes x0: the leftover is whatever
    // weakFunction left, named as unknown and never as a value.
    let store = try lines("_call_store")
    #expect(store.last { $0 != "}" } == "return // x0 = ?" && !store.contains { $0.hasPrefix("let r") }, "\(store)")
}

@Test func aLeftoverIsAResultOnlyBesideAWrittenOne() {
    let call = AbstractValue.callResult(0x10)
    // One return writes x0, the other leaves a call's.
    #expect(Disassembler.leftoverResultExits(written: [0x20: true, 0x30: false], exits: [0x20: .immediate(1), 0x30: call]) == [0x30])
    // No return writes x0.
    #expect(Disassembler.leftoverResultExits(written: [0x20: false, 0x30: false], exits: [0x20: call, 0x30: call]).isEmpty)
    #expect(Disassembler.leftoverResultExits(written: [:], exits: [0x30: call]).isEmpty)
    // The written return is not itself listed, and an x0 that is no
    // call's result (an argument left alone, nothing known) is not one.
    #expect(Disassembler.leftoverResultExits(
        written: [0x20: true, 0x30: false, 0x40: false, 0x50: false],
        exits: [0x20: call, 0x30: .argument(0), 0x40: .unknown]).isEmpty)
    // Ordered by address.
    #expect(Disassembler.leftoverResultExits(
        written: [0x20: true, 0x50: false, 0x30: false], exits: [0x50: call, 0x30: call]) == [0x30, 0x50])
}
