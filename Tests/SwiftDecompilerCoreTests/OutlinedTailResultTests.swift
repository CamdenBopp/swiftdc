import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function with no signature that ends in a branch to an outlined
/// fragment printed the call and no exit: corpus globals sglob -Osize
/// `modeName` read `OUTLINED_FUNCTION_4()` where the fragment builds the
/// string "fast" and returns it. A fragment has no name that says what it
/// returns, so its body answers: it writes x0 itself and neither calls nor
/// branches out.

private func summary(_ words: [UInt32]) throws -> CalleeRegisterSummary {
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    let function = DisassembledFunction(symbol: "_fragment", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }, source: .symbol)
    return try #require(CalleeRegisterSummary.of(function))
}

private let movW0 = UInt32(0x5280_0020), ret = UInt32(0xd65f_03c0)

@Test func aBodyThatWritesX0AndReturnsWritesItsResultItself() throws {
    // mov w0, #1; ret
    #expect(try summary([movW0, ret]).writesResultItself)
}

@Test func aBodyThatWritesNoX0DoesNotWriteItsResult() throws {
    // str xzr, [x0]; mov x1, #0; ret
    #expect(try !summary([0xf900_001f, 0xd280_0001, ret]).writesResultItself)
}

@Test func aBodyThatBranchesOutDoesNotWriteItsResultItself() throws {
    // mov x0, x19; b 0x1104: x0 at the exit is the callee's.
    let branched = try summary([0xaa13_03e0, 0x1400_0040])
    #expect(!branched.writesResultItself)
    #expect(branched.mayWriteResult)
}

@Test func aBodyThatCallsDoesNotWriteItsResultItself() throws {
    // mov w0, #1; bl 0x1104; ret
    let called = try summary([movW0, 0x9400_0040, ret])
    #expect(!called.writesResultItself)
    #expect(called.mayWriteResult)
}

@Test func aBodyThatTrapsDoesNotWriteItsResultItself() throws {
    // mov w0, #1; brk #1
    #expect(try !summary([movW0, 0xd420_0020]).writesResultItself)
}

@Test func aDeclarationWinsOverTheBody() {
    #expect(ControlFlowStructure.resultMayBeAValue("OUTLINED_FUNCTION_4", bodyWritesResult: true))
    #expect(!ControlFlowStructure.resultMayBeAValue("OUTLINED_FUNCTION_4"))
    // `free` is declared void, and `Mod.store(Int) -> ()` says so itself.
    #expect(!ControlFlowStructure.resultMayBeAValue("free", bodyWritesResult: true))
    #expect(!ControlFlowStructure.resultMayBeAValue("Mod.store(Swift.Int) -> ()", bodyWritesResult: true))
}

/// outlinedtail.s, in both pseudocode views.
@Test(arguments: [false, true])
func aTailBranchToAFragmentThatWritesX0ReturnsItIfPresent(pseudo: Bool) async throws {
    let path = "Fixtures/Sample/libOutlinedTail.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func lines(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix(name) })
        return (pseudo ? function.renderPseudo() : function.renderStructured()).components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try lines("_ot_value") == ["_ot_value {", "OUTLINED_FUNCTION_0()", "return // x0 = ?", "}"])
    #expect(try lines("_ot_void") == ["_ot_void {", "OUTLINED_FUNCTION_1(arg0)", "}"])
    // The fragment is read through to the  it branches to.
    #expect(try lines("_ot_released") == ["_ot_released {", "free(?)", "}"])
    #expect(try lines("_ot_declared") == ["_ot_declared {", "Mod.store(?)", "}"])
    #expect(try lines("_ot_trapped") == ["_ot_trapped {", "OUTLINED_FUNCTION_4()", "}"])
    #expect(try lines("_ot_called") == ["_ot_called {", "OUTLINED_FUNCTION_3()", "}"])
    #expect(try lines("_ot_worked").suffix(3) == ["OUTLINED_FUNCTION_0()", "return // x0 = ?", "}"])
    // Two names folded onto one address: the function prints as 
    // and is the one shape the short enrichment pass would take.
    #expect(try lines("sub_").suffix(3) == ["OUTLINED_FUNCTION_0()", "return // x0 = ?", "}"])
    // Two blocks, which only the structured view renders as blocks.
    if !pseudo {
        #expect(try lines("_ot_either") == [
            "_ot_either {", "if (arg0 == 0) {", "OUTLINED_FUNCTION_1(arg0)", "return", "} else {",
            "OUTLINED_FUNCTION_0()", "return // x0 = ?", "}", "}",
        ])
    }
}
