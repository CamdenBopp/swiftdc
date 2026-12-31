import Foundation
import Testing
@testable import SwiftDecompilerCore

private func ramp(_ words: [UInt32], demangled: String, callee: String, exit: Instruction.Exit? = nil) throws -> DisassembledFunction {
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    return DisassembledFunction(symbol: "_f", demangledName: demangled, startAddress: 0x1000,
        instructions: decoded.map {
            let leaves = $0.controlFlow == .branch || $0.controlFlow == .conditionalBranch
            return Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                               branchTarget: $0.branchTarget, detail: $0.detail,
                               callee: .kept(leaves ? callee : nil), facts: Instruction.Facts(exit: leaves ? exit : nil))
        }, source: .symbol)
}

/// A `modify` ramp built -Osize can leave by a branch to its outlined
/// epilogue: `str x0, [x21, #0x20]; b OUTLINED_FUNCTION_12` (comparison
/// corpus, wrappers pw -Osize `Store.first.modify`, scored wrong on
/// 2026-12-30). It printed the call and no `yield`.
@Test func aRampThatLeavesByABranchYields() throws {
    // str x0, [x21, #0x20]; b 0x2000
    let words: [UInt32] = [0xf90012a0, 0x14000400]
    let modify = try ramp(words, demangled: "M.Store.first.modify : Swift.Int", callee: "OUTLINED_FUNCTION_12")
    for text in [modify.renderPseudo(), modify.renderStructured()] {
        #expect(text.contains("OUTLINED_FUNCTION_12()\n    yield ?\n}"), Comment(rawValue: text))
    }
    // The resume half and a function that is no ramp do not yield.
    for name in ["M.Store.first.modify : Swift.Int with unmangled suffix \".resume.0\"", "M.Store.first.getter : Swift.Int"] {
        let text = try ramp(words, demangled: name, callee: "OUTLINED_FUNCTION_12").renderPseudo()
        #expect(!text.contains("yield"), Comment(rawValue: text))
    }
    // An exit enrichment already recovered is printed as it is, once.
    let known = try ramp(words, demangled: "M.Store.first.modify : Swift.Int", callee: "OUTLINED_FUNCTION_12",
                         exit: .normal("arg0")).renderPseudo()
    #expect(!known.contains("yield ?"), Comment(rawValue: known))
    // A conditional branch out yields on the path it is taken on, where
    // a bare `return` said the accessor ends. cbz x0, 0x2000; ret
    let conditional = try ramp([0xb4008000, 0xd65f03c0], demangled: "M.Store.first.modify : Swift.Int",
                               callee: "OUTLINED_FUNCTION_12").renderPseudo()
    #expect(conditional.contains("        OUTLINED_FUNCTION_12(…)\n        yield ?\n    }"), Comment(rawValue: conditional))
    #expect(!conditional.contains("return"), Comment(rawValue: conditional))
}
