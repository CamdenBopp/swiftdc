import Foundation
import Testing
@testable import SwiftDecompilerCore

private let cPairImages = ["O0", "O1", "Os"].map { "Fixtures/Sample/libCPairResult.\($0).dylib" }

/// cpairresult.c at three levels. `cpair_make` returns two longs in x0 and
/// x1 and has no signature. `cpair_second` and `cpair_diff` read x1 after
/// calling it, so its x0 is one member: `bl _cpair_make; add x0, x0, x19`
/// read `let r0 = cpair_make(arg0)` and `x0 = (r0 + arg1)` for
/// `cpair_make(n).a + m`.
@Test(arguments: cPairImages)
func aCalleeWhoseCallersReadASecondWordIsNotItsFirstRegisterIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    for text in try views("_cpair_first") {
        #expect(text.contains("x0 = (? + arg1)"), Comment(rawValue: text))
        // The call is a statement, with no name nothing reads.
        #expect(!text.contains("let r0"), Comment(rawValue: text))
        #expect(text.contains("    cpair_make(arg0)\n"), Comment(rawValue: text))
    }
    // No caller reads x1 after `cpair_one`: x0 is its result.
    for text in try views("_cpair_one_use") {
        #expect(text.contains("let r0 = cpair_one(arg0)"), Comment(rawValue: text))
        #expect(text.contains("x0 = (r0 + arg1)"), Comment(rawValue: text))
    }
}

/// A Swift getter of a String leaves x1 too, and its two words together
/// are the String: `self.label.count` keeps its receiver.
@Test func aStringGetterReadThroughBothWordsKeepsItsValueIfPresent() async throws {
    let path = "Fixtures/Sample/sample.debug"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let ping = try #require(functions.first { $0.displayName == "sample.Widget.ping() -> Swift.Int" }).renderStructured()
    #expect(ping.contains("Swift.String.count.getter(self.label, ?)"), Comment(rawValue: ping))
}

/// The evidence on its own: x1 read after the call and before anything
/// writes it. x0 read alone, or x1 written first, is none.
@Test func onlyACallerReadingX1ProvesASecondWord() throws {
    func results(_ words: [UInt32]) throws -> Set<UInt64> {
        let engine = try #require(CapstoneEngine())
        let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let decoded = engine.disassemble(bytes, address: 0x1000)
        try #require(decoded.count == words.count)
        let instructions = decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
        let summary = CalleeRegisterSummary(
            argumentReads: [],
            resultReads: CalleeRegisterSummary.resultReads(instructions, blockStarts: [], isFunction: { _ in true }),
            clobberedCalleeSaved: [])
        return CalleeRegisterSummary.secondWordResults([0x1000: summary])
    }
    // bl 0x2000; sub x0, x0, x1; ret
    #expect(try results([0x94000400, 0xcb010000, 0xd65f03c0]) == [0x2000])
    // bl 0x2000; add x0, x0, #1; ret
    #expect(try results([0x94000400, 0x91000400, 0xd65f03c0]).isEmpty)
    // bl 0x2000; mov x1, #2; sub x0, x0, x1; ret
    #expect(try results([0x94000400, 0xd2800041, 0xcb010000, 0xd65f03c0]).isEmpty)
}
