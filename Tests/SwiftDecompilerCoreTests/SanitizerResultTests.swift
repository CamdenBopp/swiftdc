import Foundation
import Testing
@testable import SwiftDecompilerCore

/// asanresult.c. An AddressSanitizer build keeps its shadow base in a
/// callee-saved register and realigns its stack, so the image holds
/// evidence about each function's result that proves no one x0 result,
/// and x0 was not offered at the return. Two of the functions write
/// w0 after their last call (`mov w0, #0x2a`, `add w0, w20, #1`) and
/// ended in a bare `return`, as the one that returns nothing does.
@Test func aResultWrittenAfterTheLastCallIsNotABareReturnIfPresent() async throws {
    let path = "Fixtures/Sample/libAsanResult.O1.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func returns(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }).renderStructured()
            .components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("return") }
    }
    #expect(try returns("_sanKonst") == ["return // x0 = ?"])
    #expect(try returns("_sanPlusOne") == ["return // x0 = ?"])
    // x0 here is what the last sanitizer call left: no result.
    #expect(try returns("_sanNothing") == ["return"])
    // Its caller reads x1 too (`sub x8, x1, x0`): x0 alone is no result.
    #expect(try returns("_sanPair") == ["return"])
}

/// named_abi_calls.swift at -Onone. A function that can throw spills the
/// incoming x21 after its frame is set up (`str x21, [sp, #0x20]`) and
/// sets x21 on the throwing path. That spill is no prologue save, so the
/// return after `swift_willThrow` names no result register.
@Test func aThrowingBodysSpillOfTheErrorRegisterIsNoSaveIfPresent() async throws {
    let path = "Fixtures/Sample/libNamedABIProvider.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = try #require(functions.first { $0.symbol == "_getpid" }).renderStructured()
    #expect(text.contains("swift_willThrow"))
    #expect(!text.contains("= ?"), "\(text)")
}

/// x21 stored before it is written is a register the body means to
/// restore. Written first, or stored only after a call, it is not.
@Test func aBodySavesTheErrorRegisterOnlyBeforeWritingIt() throws {
    func saves(_ words: [UInt32]) throws -> Bool {
        let engine = try #require(CapstoneEngine())
        let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
        let decoded = engine.disassemble(Data(bytes), address: 0x1000)
        try #require(decoded.count == words.count)
        return Disassembler.savesErrorRegisterOnEntry(decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        })
    }
    let save: UInt32 = 0xa9be57f6      // stp x22, x21, [sp, #-0x20]!
    let write: UInt32 = 0xd2800035     // mov x21, #1
    let store: UInt32 = 0xf90003f5     // str x21, [sp]
    let call: UInt32 = 0x94000000      // bl .
    let ret: UInt32 = 0xd65f03c0
    #expect(try saves([save, write, ret]))
    #expect(try !saves([write, store, ret]))
    #expect(try !saves([call, store, ret]))
    #expect(try !saves([write, ret]))
    // After `mov x29, sp` the store is a spill, not a prologue save.
    #expect(try !saves([0x910003fd, store, ret]))
    // `mov x8, x21` reads it and saves nothing.
    #expect(try !saves([0xaa1503e8, write, ret]))
}
