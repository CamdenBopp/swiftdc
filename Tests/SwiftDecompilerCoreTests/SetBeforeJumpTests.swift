import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A block that leaves through a register whose target is not recovered
/// printed `indirect_jump(?)` alone. In a threaded interpreter that is
/// every handler: `add w0, w0, #1` and the dispatch read as a jump that
/// changes nothing (comparison corpus, switch csw -O2 and -Os `interp`).

private func lines(_ name: String, pseudo: Bool) async throws -> [String]? {
    let path = "Fixtures/Sample/libSetBeforeJump.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name })
    return (pseudo ? function.renderPseudo() : function.renderStructured()).components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
}

/// setbeforejump.c: the entry sets the accumulator, the cursor and the
/// table; `inc` the accumulator and the cursor; `call` only the cursor
/// after its call. x8, the register jumped through, is in none.
@Test func aHandlerNamesTheRegistersItSetsBeforeItsJumpIfPresent() async throws {
    guard let body = try await lines("_sbj_run", pseudo: false) else { return }
    #expect(body == [
        "_sbj_run {",
        "// set before the jump: x0, x19, x20",
        "/* unresolved indirect branch @ 0x58c */ indirect_jump(?)",
        "loc_590:",
        "// set before the jump: x0, x19",
        "/* unresolved indirect branch @ 0x59c */ indirect_jump(?)",
        "loc_5a0:",
        "sbj_ext(…)",
        "// set before the jump: x19",
        "/* unresolved indirect branch @ 0x5ac */ indirect_jump(?)",
        "loc_5b0:",
        "return // x0 = ?",
        "}",
    ])
}

@Test func theFlatViewNamesThemTooIfPresent() async throws {
    guard let body = try await lines("_sbj_run", pseudo: true) else { return }
    #expect(body.filter { $0.hasPrefix("// set before the jump") }
        == ["// set before the jump: x0, x19, x20", "// set before the jump: x0, x19", "// set before the jump: x19"])
}

/// A jump whose target is named needs no such line: what runs next is
/// in the text.
@Test func aJumpWithAKnownTargetNamesNoRegisters() {
    func statement(target: String) -> String? {
        var facts = Instruction.Facts()
        facts.indirectJumpTarget = target
        facts.setBeforeJump = ["x0", "x19"]
        let insn = Instruction(address: 0x1000, text: "br x8", controlFlow: .branch, branchTarget: nil, detail: nil, facts: facts)
        return DisassembledFunction.callStatement(of: insn, hideRuntime: true)
    }
    #expect(statement(target: "handler") == "indirect_jump(handler)")
    #expect(statement(target: "?")
        == "// set before the jump: x0, x19\n/* unresolved indirect branch @ 0x1000 */ indirect_jump(?)")
}

private func registers(_ words: [UInt32]) throws -> [String] {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    return Disassembler.registersSetBeforeJump(in: decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail)
    })
}

private let jump: UInt32 = 0xd61f0100       // br x8
private let setCursor: UInt32 = 0xaa0003f3  // mov x19, x0
private let setOne: UInt32 = 0x52800020     // mov w0, #1
private let call: UInt32 = 0x940003ff       // bl
private let step: UInt32 = 0x91000694       // add x20, x20, #1
private let loadTarget: UInt32 = 0xf8687a88 // ldr x8, [x20, x8, lsl #3]

@Test func aBlockNamesWhatItSetsInNumberOrder() throws {
    #expect(try registers([step, setOne, setCursor, loadTarget, jump]) == ["x0", "x19", "x20"])
    // The register jumped through is the jump's own.
    #expect(try registers([loadTarget, jump]) == [])
}

/// What a call leaves in x0 to x18 is the call statement's to say; a
/// register the callee preserves keeps what the block set.
@Test func aCallKeepsOnlyTheRegistersItPreserves() throws {
    #expect(try registers([setCursor, setOne, call, step, loadTarget, jump]) == ["x19", "x20"])
    #expect(try registers([setOne, call, loadTarget, jump]) == [])
}

/// A block that ends in a direct branch, a return or a call names none.
@Test func onlyAJumpThroughARegisterNamesRegisters() throws {
    #expect(try registers([setOne, 0x14000004]) == [])   // b +16
    #expect(try registers([setOne, 0xd65f03c0]) == [])   // ret
    #expect(try registers([setOne, call]) == [])
}
