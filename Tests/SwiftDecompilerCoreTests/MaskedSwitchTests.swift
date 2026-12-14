import Foundation
import Testing
@testable import SwiftDecompilerCore
import Ccapstone

private let enumFamily = "Fixtures/Sample/libEnumFam.Onone.dylib"

/// enumfam_big.swift at -Onone: `E255.rawValue` switches over every value
/// of a byte, so there is no guard. The index is `(w0 - 0x80) & 0xff`,
/// spilled and loaded back before the table:
///
///     and x8, x8, #0xff; str x8, [sp, #16]; ldr x11, [sp, #16]
///     adrp/add x10; adr x8; ldrsw x9, [x10, x11, lsl #2]; add x8, x8, x9; br x8
///
/// The mask is the bound: 256 entries.
private func rawValueGetter() async throws -> DisassembledFunction? {
    guard FileManager.default.fileExists(atPath: enumFamily) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(enumFamily)")
        return nil
    }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: enumFamily, functionFilter: "EnumFam.E255.rawValue.getter")
    }
    return try #require(functions.first { ($0.demangledName ?? "").hasPrefix("EnumFam.E255.rawValue.getter") })
}

private func decoded(_ word: UInt32, at address: UInt64) throws -> Instruction {
    let engine = try #require(CapstoneEngine())
    let insn = try #require(engine.disassemble(withUnsafeBytes(of: word.littleEndian) { Data($0) }, address: address).first)
    return Instruction(address: insn.address, text: insn.text, controlFlow: insn.controlFlow,
                       branchTarget: insn.branchTarget, detail: insn.detail)
}

@Test func aTableIndexedByAMaskedByteIsRecoveredIfPresent() async throws {
    guard let function = try await rawValueGetter() else { return }
    let table = try #require(function.switchTargets.values.first, "no table")
    #expect(function.switchTargets.count == 1)
    #expect(table.count == 256)
    let text = function.renderStructured()
    #expect(text.contains("case 255:") && !text.contains("case 256:"), "\(text.prefix(400))")
    #expect(!text.contains("indirect_jump") && !text.contains("unresolved indirect branch"))
}

/// The mask bounds the index only as a low-bit mask that is the index's
/// last write, reaching the load directly or through one adjacent spill
/// and reload of the same 64-bit slot.
@Test func aMaskedIndexNeedsEveryLinkOfItsProofIfPresent() async throws {
    guard let function = try await rawValueGetter() else { return }
    let machO = try BinaryLoader.load(path: enumFamily)
    let original = function.instructions
    let maskIndex = try #require(original.firstIndex { $0.detail?.id == AARCH64_INS_AND })
    let (mask, store, reload) = (original[maskIndex], original[maskIndex + 1], original[maskIndex + 2])
    #expect(mask.text.replacingOccurrences(of: "\t", with: " ") == "and x8, x8, #0xff")
    #expect(store.text.replacingOccurrences(of: "\t", with: " ") == "str x8, [sp, #0x10]")
    #expect(reload.text.replacingOccurrences(of: "\t", with: " ") == "ldr x11, [sp, #0x10]")
    func cases(_ instructions: [Instruction]) -> Int? {
        JumpTables.recognize(in: function.replacingInstructions(instructions), machO: machO).values.first?.count
    }
    func replacing(_ index: Int, _ word: UInt32) throws -> [Instruction] {
        var edited = original
        edited[index] = try decoded(word, at: original[index].address)
        return edited
    }
    /// `word` as an extra instruction before `index`, at an address that
    /// is no instruction's, so the block's start does not move.
    func inserting(_ word: UInt32, before index: Int) throws -> [Instruction] {
        var edited = original
        edited.insert(try decoded(word, at: original[index].address - 2), at: index)
        return edited
    }
    #expect(cases(original) == 256)
    // A narrower mask is a smaller table: `and x8, x8, #0x7f`.
    #expect(cases(try replacing(maskIndex, 0x9240_1908)) == 128)
    // A 32-bit mask zero-extends: `and w8, w8, #0xff`.
    #expect(cases(try replacing(maskIndex, 0x1200_1D08)) == 256)
    // `and x8, x8, #0xfe` bounds the index too, but only a mask of
    // contiguous low bits is accepted.
    #expect(cases(try replacing(maskIndex, 0x927F_1908)) == nil)
    // `orr x8, x8, #0xff` bounds nothing.
    #expect(cases(try replacing(maskIndex, 0xB240_1D08)) == nil)
    // `ands` is not the shape (and it would set the flags a guard reads).
    #expect(cases(try replacing(maskIndex, 0xF240_1D08)) == nil)
    // The store goes to another slot: `str x8, [sp, #0x18]`.
    #expect(cases(try replacing(maskIndex + 1, 0xF900_0FE8)) == nil)
    // The store goes through another base: `str x8, [x0, #0x10]`.
    #expect(cases(try replacing(maskIndex + 1, 0xF900_0808)) == nil)
    // A 32-bit store leaves the slot's high half: `str w8, [sp, #0x10]`.
    #expect(cases(try replacing(maskIndex + 1, 0xB900_13E8)) == nil)
    // A store that moves sp: `str x8, [sp, #0x10]!`.
    #expect(cases(try replacing(maskIndex + 1, 0xF801_0FE8)) == nil)
    // A 32-bit reload is another shape: `ldr w11, [sp, #0x10]`.
    #expect(cases(try replacing(maskIndex + 2, 0xB940_13EB)) == nil)
    // Through a pointer on one side only it is no reload:
    // `ldr x11, [x0, #0x10]`. On both sides it is the same address,
    // whatever the base: `str x8, [x0, #0x10]; ldr x11, [x0, #0x10]`.
    #expect(cases(try replacing(maskIndex + 2, 0xF940_080B)) == nil)
    var pointed = original
    pointed[maskIndex + 1] = try decoded(0xF900_0808, at: store.address)
    pointed[maskIndex + 2] = try decoded(0xF940_080B, at: reload.address)
    #expect(cases(pointed) == 256)
    // Anything between the store and the reload: `strb w0, [sp, #0x10]`
    // rewrites the slot, and a `nop` is refused all the same.
    #expect(cases(try inserting(0x3900_43E0, before: maskIndex + 2)) == nil)
    #expect(cases(try inserting(0xD503_201F, before: maskIndex + 2)) == nil)
    // The masked register written after the mask: `add x8, x8, #1`.
    #expect(cases(try inserting(0x9100_0508, before: maskIndex + 1)) == nil)
    // A call after the mask returns in x8's neighbours and may write x8.
    let called = try inserting(0x97FF_FFFF, before: maskIndex + 1)
    #expect(called[maskIndex + 1].controlFlow == .call)
    #expect(cases(called) == nil)
    // The reloaded index written before the table load: `add x11, x11, #1`.
    #expect(cases(try inserting(0x9100_056B, before: maskIndex + 3)) == nil)
    // With no spill, the mask's register is the index only if the load
    // reads it: `mov x11, x8` for the reload is a copy, not followed.
    var copied = original
    copied[maskIndex + 2] = try decoded(0xAA08_03EB, at: reload.address)
    #expect(cases(copied) == nil)
    // The frame-pointer form: `stur x8, [x29, #-8]; ldur x11, [x29, #-8]`.
    var framed = original
    framed[maskIndex + 1] = try decoded(0xF81F_83A8, at: store.address)
    framed[maskIndex + 2] = try decoded(0xF85F_83AB, at: reload.address)
    #expect(cases(framed) == 256)
    // The mask written straight into the index, no spill: remove the
    // store and reload and mask into x11 (`and x11, x8, #0xff`).
    var direct = original
    direct.removeSubrange(maskIndex + 1 ... maskIndex + 2)
    direct[maskIndex] = try decoded(0x9240_1D0B, at: mask.address)
    #expect(cases(direct) == 256)
}
