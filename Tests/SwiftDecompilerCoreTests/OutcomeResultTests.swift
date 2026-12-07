import Foundation
import Testing
@testable import SwiftDecompilerCore
import Ccapstone

private let outcomeResultImage = "Fixtures/Sample/libOutcomeResult.O.dylib"

/// outcomeresult.swift at -O. The success path copies into the result
/// buffer and the throw path leaves it alone, and both reach one shared
/// epilogue `ret`. The join over the two paths knew nothing of the buffer,
/// so the return read `return ?` after the copy. No throwing path
/// initializes the buffer and the caller reads it only on success, so the
/// normal paths alone say what is returned.
@Test func aResultCopiedOnTheSuccessPathIsReturnedThroughASharedRetIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: outcomeResultImage) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: outcomeResultImage) }
    for name in ["pick<", "guarded<", "afterCheck<"] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("OutcomeResult.\(name)") }, "no \(name)")
        for text in [function.renderStructured(), function.renderPseudo()] {
            #expect(text.contains("initializeWithCopy value witness for A(&result, arg0)"), Comment(rawValue: text))
            #expect(text.contains("throw ?") && text.contains("return result") && !text.contains("return ?"),
                    Comment(rawValue: text))
        }
    }
}

private func sharedRetBuffers(_ words: [UInt32]) throws -> [UInt64: IndirectResultExit] {
    let engine = try #require(CapstoneEngine())
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(bytes, address: 0x1000)
    try #require(decoded.count == words.count)
    let body = DisassembledFunction(symbol: "probe", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map { Instruction(address: $0.address, text: $0.text,
            controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail) }, source: .address)
    let result = ValueTracer(entryHasResultBuffer: true).analyze(
        body, entry: .swiftFunction(scalarArguments: ["x0": 0], genericMetadata: [:]))
    let ret = try #require(body.instructions.last).address
    return result.exitIndirectResultsByPredecessor[ret] ?? [:]
}

/// The tracer's record on its own: at a ret two paths reach, the path that
/// stored through x8 has an entry and the path that left the buffer alone
/// has none.
@Test func onlyAPathThatTouchedTheResultBufferHasAnEntryAtASharedRet() throws {
    // cbz w1, 0x100c; str x0, [x8]; b 0x1010; mov x21, x2; ret
    let buffers = try sharedRetBuffers([0x34000061, 0xf9000100, 0x14000002, 0xaa0203f5, 0xd65f03c0])
    #expect(buffers.count == 1, Comment(rawValue: "\(buffers)"))
    #expect(buffers.values.first?.stores.isEmpty == false)
    // Neither path writes it: no entry at all.
    let none = try sharedRetBuffers([0x34000061, 0xaa0003e9, 0x14000002, 0xaa0203f5, 0xd65f03c0])
    #expect(none.isEmpty, Comment(rawValue: "\(none)"))
}

/// The rule that adopts the normal paths' buffer: every normal path has
/// one, and all agree. A path with none, two that differ, or no path at
/// all leave the join standing.
@Test func onlyBuffersEveryNormalPathAgreesOnAreAdopted() {
    var copied = IndirectResultExit(); copied.copyInitialized = 0x1014
    var other = IndirectResultExit(); other.copyInitialized = 0x1020
    #expect(Disassembler.agreedResultBuffer([copied]) == copied)
    #expect(Disassembler.agreedResultBuffer([copied, copied]) == copied)
    #expect(Disassembler.agreedResultBuffer([copied, other]) == nil)
    #expect(Disassembler.agreedResultBuffer([copied, nil]) == nil)
    #expect(Disassembler.agreedResultBuffer([nil, copied]) == nil)
    #expect(Disassembler.agreedResultBuffer([]) == nil)
}
