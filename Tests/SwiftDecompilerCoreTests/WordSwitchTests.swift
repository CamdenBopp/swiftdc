import Foundation
import Testing
@testable import SwiftDecompilerCore
import Ccapstone

private let wordSwitch = "Fixtures/Sample/libWordSwitch.dylib"

private func pickWord(in path: String) async throws -> DisassembledFunction? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "pickWord")
    }
    return functions.first { $0.symbol == "_pickWord" }
}

/// wordswitch.c: a switch on an `int`. The guard compares w0 and the table
/// load indexes by x8, its zero-extended copy, so the table has the
/// guard's ten entries and every case body renders.
@Test func aTableIndexedByACopiedWordIsRecoveredIfPresent() async throws {
    for path in [wordSwitch, "Fixtures/Sample/libWordSwitch.arm64e.dylib"] {
        guard let function = try await pickWord(in: path) else { continue }
        let table = try #require(function.switchTargets.values.first, "no table in \(path)")
        #expect(table.count == 10 && Set(table).count == 10, "\(path)")
        let text = function.renderStructured()
        #expect(text.contains("case 9:"), "\(path): \(text)")
        #expect(!text.contains("indirect_jump"), "\(path): \(text)")
    }
}

/// The copy proves the bound only as `mov wI, wS` of the guarded register
/// with wS unchanged since the compare.
@Test func aCopiedWordIndexNeedsItsGuardedSourceIfPresent() async throws {
    guard let function = try await pickWord(in: wordSwitch) else { return }
    let machO = try BinaryLoader.load(path: wordSwitch)
    #expect(JumpTables.recognize(in: function, machO: machO).values.first?.count == 10)
    let copyIndex = try #require(function.instructions.firstIndex { $0.text.hasPrefix("mov\tw8, w0") || $0.text == "mov w8, w0" })
    let copy = function.instructions[copyIndex]
    // `cmp w0, #9; b.hi; mov w8, w0`.
    #expect(function.instructions[copyIndex - 2].text.hasPrefix("cmp"))
    #expect(function.instructions[copyIndex - 1].text.hasPrefix("b.hi"))
    func decoded(_ word: UInt32, at address: UInt64) throws -> Instruction {
        let engine = try #require(CapstoneEngine())
        let insn = try #require(engine.disassemble(withUnsafeBytes(of: word.littleEndian) { Data($0) }, address: address).first)
        return Instruction(address: insn.address, text: insn.text, controlFlow: insn.controlFlow,
                           branchTarget: insn.branchTarget, detail: insn.detail)
    }
    func recognized(_ instructions: [Instruction]) -> Bool {
        !JumpTables.recognize(in: function.replacingInstructions(instructions), machO: machO).isEmpty
    }
    var edited = function.instructions
    // `mov x8, x0`: the high half of the index is whatever x0's is, and
    // the guard compared w0.
    edited[copyIndex] = try decoded(0xAA00_03E8, at: copy.address)
    #expect(!recognized(edited))
    // `mov w8, w1`: another register than the guard's.
    edited[copyIndex] = try decoded(0x2A01_03E8, at: copy.address)
    #expect(!recognized(edited))
    // `add w0, w0, #1` between the guard and the copy: the copied word is
    // no longer the compared one. Its address is no instruction's.
    edited = function.instructions
    edited.insert(try decoded(0x1100_0400, at: copy.address - 2), at: copyIndex)
    #expect(!recognized(edited))
    // The same write between the compare and its branch.
    edited = function.instructions
    edited.insert(try decoded(0x1100_0400, at: copy.address - 6), at: copyIndex - 1)
    #expect(!recognized(edited))
    // A call before the copy returns in w0 (`bl` to an address that is
    // no instruction's, so the block still begins after the branch).
    edited = function.instructions
    edited.insert(try decoded(0x97FF_FFFF, at: copy.address - 2), at: copyIndex)
    #expect(edited[copyIndex].controlFlow == .call)
    #expect(!recognized(edited))
    // `subs w0, w0, #9` for the compare: the copy is then the difference.
    edited = function.instructions
    edited[copyIndex - 2] = try decoded(0x7100_2400, at: function.instructions[copyIndex - 2].address)
    #expect(!recognized(edited))
    // The same write before the compare changes nothing.
    edited = function.instructions
    let compareIndex = try #require(function.instructions[..<copyIndex].lastIndex { $0.text.hasPrefix("cmp") })
    edited.insert(try decoded(0x1100_0400, at: function.instructions[compareIndex].address - 2), at: compareIndex)
    #expect(recognized(edited))
}
