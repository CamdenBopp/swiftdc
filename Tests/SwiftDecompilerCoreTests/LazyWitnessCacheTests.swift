import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A lazy protocol witness table accessor tests its cache in x0 and, when
/// it is zero, fills it with `swift_getWitnessTable`'s result, also in x0.
/// That call is hidden, so the store's register named the zero it had just
/// tested: `if (x0 == 0) { mem64[cache] = x0 }`, and `--pseudo`, which
/// prints no condition, read as storing x0 unconditionally
/// (lazywitnesscache.swift, -O).
@Test func aHiddenCallsStoredResultIsNotItsRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libLazyWitnessCache.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let accessors = functions.filter { $0.displayName.hasPrefix("lazy protocol witness table accessor for type LazyWitnessCache.Key") }
    try #require(!accessors.isEmpty)
    for accessor in accessors {
        for text in [accessor.renderStructured(), accessor.renderPseudo()] {
            #expect(text.contains("] = ?"), Comment(rawValue: text))
            #expect(!text.contains("] = x0"), Comment(rawValue: text))
        }
    }
}

/// The call that last wrote a store's register is found only in
/// straight-line code, and only for a register a call does not preserve.
@Test func aStoredRegisterIsTracedToTheCallThatLastWroteIt() throws {
    let engine = try #require(CapstoneEngine())
    func instructions(_ words: [UInt32]) -> [Instruction] {
        let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
        return engine.disassemble(Data(bytes), address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
    }
    let bl: UInt32 = 0x9400_0040        // bl 0x1100
    let storeX0: UInt32 = 0xf900_0260   // str x0, [x19]
    let movX0: UInt32 = 0xaa01_03e0     // mov x0, x1
    let addX0: UInt32 = 0x9100_0400     // add x0, x0, #1
    let called = instructions([bl, storeX0])
    #expect(Disassembler.callLastWriting("x0", before: 1, in: called, blockStarts: []) == 0x1000)
    // A write after the call is the value's source.
    let computed = instructions([bl, addX0, storeX0])
    #expect(Disassembler.callLastWriting("x0", before: 2, in: computed, blockStarts: []) == nil)
    // A copy of x1 is what the call left in x1.
    let moved = instructions([bl, movX0, storeX0])
    #expect(Disassembler.callLastWriting("x0", before: 2, in: moved, blockStarts: []) == 0x1000)
    // A block entered at the store may come from elsewhere.
    #expect(Disassembler.callLastWriting("x0", before: 1, in: called, blockStarts: [0x1004]) == nil)
    // x19 and d8 survive a call.
    #expect(Disassembler.callLastWriting("x19", before: 1, in: called, blockStarts: []) == nil)
    #expect(Disassembler.callLastWriting("d8", before: 1, in: called, blockStarts: []) == nil)
    #expect(Disassembler.callLastWriting("d0", before: 1, in: called, blockStarts: []) == 0x1000)
    // `mov x8, x0; str x8, [x19]`: the copy carries the call's result.
    let storeX8: UInt32 = 0xf900_0268
    func copied(_ copy: UInt32) -> UInt64? {
        Disassembler.callLastWriting("x8", before: 2, in: instructions([bl, copy, storeX8]), blockStarts: [])
    }
    #expect(copied(0xaa00_03e8) == 0x1000)
    // Half a register (`mov w8, w0`), a register a call preserves (`mov
    // x8, x19`), a constant (`mov x8, #1`), a vector lane (`mov x8,
    // v0.d[1]`) and arithmetic (`add x8, x0, #1`) are other values.
    #expect(copied(0x2a00_03e8) == nil)
    #expect(copied(0xaa13_03e8) == nil)
    #expect(copied(0xd280_0028) == nil)
    #expect(copied(0x4e18_3c08) == nil)
    #expect(copied(0x9100_0408) == nil)
    // `neg x8, x0` has a copy's operands and is not one; `mov x8, sp`
    // and `mov x8, xzr` copy no argument register.
    #expect(copied(0xcb00_03e8) == nil)
    #expect(copied(0x9100_03e8) == nil)
    #expect(copied(0xaa1f_03e8) == nil)
    // Arithmetic on x0 between the call and the copy is the value's
    // source, and a second copy is followed like the first.
    #expect(Disassembler.callLastWriting("x8", before: 3, in: instructions([bl, addX0, 0xaa00_03e8, storeX8]),
                                         blockStarts: []) == nil)
    #expect(Disassembler.callLastWriting("x8", before: 3, in: instructions([bl, movX0, 0xaa00_03e8, storeX8]),
                                         blockStarts: []) == 0x1000)
}

/// At -Onone the accessor copies the hidden call's result before storing
/// it: `mov x8, x0; stlr x8, [x9]` read `if (x8 == 0) { mem64[cache] = x8
/// }`, the zero it had just tested (lazywitnesscache.swift, -Onone).
@Test func aCopiedHiddenResultIsNotItsRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libLazyWitnessCache.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let accessors = functions.filter { $0.displayName.hasPrefix("lazy protocol witness table accessor for type LazyWitnessCache.Key") }
    try #require(!accessors.isEmpty)
    for accessor in accessors {
        for text in [accessor.renderStructured(), accessor.renderPseudo()] {
            #expect(text.contains("] = ?"), Comment(rawValue: text))
            #expect(!text.contains("] = x8"), Comment(rawValue: text))
        }
    }
}
