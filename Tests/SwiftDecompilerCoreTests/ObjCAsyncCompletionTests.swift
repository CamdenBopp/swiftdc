import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test func preindexedBlockHeaderKeepsExactAsyncContextOffset() throws {
    // The block header store itself advances x3 from x22 to x22+0x50.
    // A subsequent x0=x3 is the exact block address handed to a send.
    let words: [UInt32] = [0xaa1603e3, 0xf8050c68, 0xaa0303e0, 0xd65f03c0]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let function = DisassembledFunction(symbol: "blockHeader", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .address)
    let analysis = ValueTracer().analyze(function, entry: .asyncFunclet(base: nil,
        seededRegisters: ["x22": .asyncContext]))
    #expect(analysis.exitValues[0x100c] == .binary(.add, .asyncContext, .immediate(0x50)))
}

@Test func preindexedResultBufferKeepsAsyncReturnIfPresent() async throws {
    // AwaitResults.stringResult stores into x20=[x22+0x10]!, then calls a
    // dynamic getter before returning through the context's ResumeParent.
    // Treating x20 as an outgoing block argument made that return disappear.
    let path = "Fixtures/Sample/libAwaitResults.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "stringResult")
    }
    let view = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(view.contains("return ?"), "\(view)")
    #expect(!view.contains("indirect_jump(?)"), "\(view)")
}

/// `str x8, [x3, #-0x10]!` moves the copy below the context: no block
/// header is there, and the register is left unknown.
@Test func aPreindexedStoreBelowTheContextNamesNoAddress() throws {
    let words: [UInt32] = [0xaa1603e3, 0xf81f0c68, 0xaa0303e0, 0xd65f03c0]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    try #require(decoded[1].text.contains("#-0x10]!"), "\(decoded[1].text)")
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let function = DisassembledFunction(symbol: "below", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .address)
    let analysis = ValueTracer().analyze(function, entry: .asyncFunclet(base: nil,
        seededRegisters: ["x22": .asyncContext]))
    let exit = analysis.exitValues[0x100c]
    #expect(exit == nil || exit == .unknown, "\(String(describing: exit))")
}
