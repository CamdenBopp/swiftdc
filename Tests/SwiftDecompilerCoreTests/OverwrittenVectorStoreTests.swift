import Foundation
import Testing
@testable import SwiftDecompilerCore

/// fpstore.c: a stored floating-point register prints its name only while
/// it still holds what arrived in it. Written and unproven, it is `?`.
@Test func aStoredVectorRegisterIsNamedOnlyUntilItIsWrittenIfPresent() async throws {
    let path = "Fixtures/Sample/libFPStore.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let expected = [
        "_keep": "mem64[&g_double] = d0",
        // `fcvtzs d0, d0` first: the converted integer, not the argument.
        "_convert": "mem64[&g_long] = ?",
        // `fmul d0, d0, d1` first.
        "_scale": "mem64[&g_double] = ?",
        "_second": "mem64[&g_double] = d1",
        "_convert_second": "mem64[&g_long] = ?",
        // `fcvtzs d17, d0` first, in a function the leaf path renders.
        "_scratch": "mem64[arg1] = ?",
        // The same two with a call, down the full enrichment.
        "_keep_call": "mem64[&g_double] = d0",
        "_convert_call": "mem64[&g_long] = ?",
    ]
    for (symbol, statement) in expected.sorted(by: { $0.key < $1.key }) {
        let function = try #require(functions.first { $0.symbol == symbol }, "\(symbol)")
        for text in [function.renderPseudo(), function.renderStructured()] {
            let stores = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("mem") }
            #expect(stores == [statement], "\(symbol): \(text)")
        }
    }
}

@Test func onlyAWrittenVectorRegisterLosesItsName() {
    let firstWrites = ["v0": 3, "x0": 1, "v9": 0]
    func overwritten(_ register: String, before index: Int) -> Bool {
        Disassembler.isOverwrittenVectorRegister(register, before: index, firstWrites: firstWrites)
    }
    // Written by instruction 3: named up to and at it, not after.
    #expect(!overwritten("d0", before: 3))
    #expect(overwritten("d0", before: 4))
    // Every width of the register is the same register.
    for name in ["q0", "s0", "h0", "b0", "v0"] { #expect(overwritten(name, before: 4), "\(name)") }
    #expect(overwritten("d9", before: 1))
    // Never written.
    #expect(!overwritten("d1", before: 100))
    // A general register is not this rule's: its entry value has its own
    // name, so the raw register never reads as the argument.
    #expect(!overwritten("x0", before: 4) && !overwritten("w0", before: 4))
    #expect(!overwritten("sp", before: 4) && !overwritten("d", before: 4) && !overwritten("", before: 4))
}

/// The short leaf path spells its own stores, and holds the same rule:
/// `fcvtzs d17, d0; str d17, [x1]` against `str d0, [x1]`.
@Test func theLeafPathNamesAVectorRegisterOnlyUntilItIsWritten() throws {
    func stores(_ words: [UInt32]) throws -> [String] {
        let data = words.reduce(into: Data()) { data, word in withUnsafeBytes(of: word.littleEndian) { data.append(contentsOf: $0) } }
        let decoded = try #require(CapstoneEngine()).disassemble(data, address: 0x1000)
        let function = DisassembledFunction(symbol: "_leaf", demangledName: nil, startAddress: 0x1000, instructions: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow, branchTarget: $0.branchTarget,
                        detail: $0.detail)
        }, source: .address)
        let cfg = FunctionCFG(function)
        let analysis = ValueTracer().analyze(function, entry: .swiftFunction(scalarArguments: ["x1": 1]), cfg: cfg)
        return Disassembler.leafMemoryWrites(function, analysis: analysis, blocks: cfg.basicBlocks(of: function, consumer: "test"))
            .values.sorted()
    }
    // fcvtzs d17, d0; str d17, [x1]; ret
    #expect(try stores([0x5EE1_B811, 0xFD00_0031, 0xD65F_03C0]) == ["mem64[arg1] = ?"])
    // str d0, [x1]; ret
    #expect(try stores([0xFD00_0020, 0xD65F_03C0]) == ["mem64[arg1] = d0"])
    // str d17, [x1]; fcvtzs d17, d0; ret: written only after the store.
    #expect(try stores([0xFD00_0031, 0x5EE1_B811, 0xD65F_03C0]) == ["mem64[arg1] = d17"])
}
