import Testing
import Foundation
@testable import SwiftDecompilerCore

/// llvm-objdump given no CPU or features decodes a plain arm64 slice as
/// ARMv8.0, so the LSE and RCpc atomics clang emits by default printed as
/// `.long` data in the unfiltered listing, while Capstone, which decodes
/// every feature, gave the analysis the instruction. `atomics.c` (-O2):
/// `.long 0xf8e80000` was `ldaddal x8, x0, [x0]`.
@Test func anUnfilteredListingDecodesEveryArchitectureExtensionIfPresent() async throws {
    let path = "Fixtures/Sample/libAtomics.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let mnemonics = functions.flatMap(\.instructions).map { String($0.text.prefix { !$0.isWhitespace }) }
    #expect(!mnemonics.contains(".long"))
    #expect(mnemonics.contains("ldaddal"))
    #expect(mnemonics.contains("casal"))
    #expect(mnemonics.contains("ldapr"))
}

/// Capstone 6.0.102 decodes four instructions macOS 27's dyld, libobjc and
/// kernel use (`tchangef`, `tchangeb`, `tenter`, `texit`). 6.0.101 decoded
/// none of them: the word was skipped and the listing went on at the next
/// instruction with nothing in its place. The encodings are Capstone's own
/// (tests/MC/AArch64/arm-poe2.s.yaml, arm-tev.s.yaml).
@Test(arguments: [
    ([0x20, 0x00, 0x80, 0xd5], "tchangef x0, x1"), ([0x61, 0x00, 0x92, 0xd5], "tchangef x1, #3, nb"),
    ([0x20, 0x00, 0x84, 0xd5], "tchangeb x0, x1"), ([0x21, 0x01, 0x94, 0xd5], "tchangeb x1, #9"),
    ([0x00, 0x04, 0xe0, 0xd4], "tenter #0x20"), ([0xe0, 0x03, 0xff, 0xd6], "texit"),
] as [([UInt8], String)])
func theDecoderKnowsTheThreadContextInstructions(bytes: [UInt8], text: String) throws {
    // The instruction, then a nop: both decode, in order.
    let decoded = try #require(CapstoneEngine()).disassemble(Data(bytes + [0x1f, 0x20, 0x03, 0xd5]), address: 0x1000)
    #expect(decoded.map { ($0.mnemonic + " " + $0.operands).trimmingCharacters(in: .whitespaces) } == [text, "nop"])
    #expect(decoded.map(\.address) == [0x1000, 0x1004])
}

/// Decoding one is not knowing what it does. `tchangef x0, x1` writes x0
/// with a value the tracer has no model for, so what x0 held before is
/// gone: `mov x0, #7; tchangef x0, x1; ret` does not return 7.
@Test func aThreadContextChangeLeavesItsDestinationUnknown() throws {
    func returned(_ middle: UInt32) throws -> AbstractValue {
        let words: [UInt32] = [0xd28000e0, middle, 0xd65f03c0]
        let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let instructions = try #require(CapstoneEngine()).disassemble(bytes, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail)
        }
        #expect(instructions.count == 3)
        let function = DisassembledFunction(symbol: "f", demangledName: nil, startAddress: 0x1000, instructions: instructions, source: .address)
        return ValueTracer().analyze(function, entry: nil).exitValues[0x1008] ?? .unknown
    }
    #expect(try returned(0xd5800020) == .unknown)
    // The control: with a nop in its place the 7 is returned.
    #expect(try returned(0xd503201f) == .immediate(7))
}
