import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Only loads, stores and calls became statements, so a loop that keeps its
/// state in registers printed an empty body: `for x in a { s += x }` at -O
/// read `while (true) { if (x9 != 0) { continue } else { break } }` and
/// `return ?`. A straight-line lap now says what each register it carries
/// becomes, in terms of the registers at the top of the lap.

private func structured(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    return bodies
}

/// The lines of a body that assign registers.
private func updates(_ lines: [String]?) -> [String] {
    (lines ?? []).filter { $0.range(of: #"^[xqdsv]\d+ = "#, options: .regularExpression) != nil }
}

@Test func aStraightLapSaysWhatItsRegistersBecomeIfPresent() async throws {
    guard let bodies = try await structured("libLoopRegs.dylib") else { return }
    // The sum reads the pointer, so it is assigned before the pointer.
    #expect(updates(bodies["_lr_sum"]) == ["x1 = (x1 - 1); x5 = (x5 + mem64[x0]); x0 = (x0 + 8)"])
    // A Double sum and a 32-bit load are not traced, and say they change.
    #expect(updates(bodies["_lr_float"]) == ["d0 = ?; x0 = (x0 + 8); x1 = (x1 - 1)"])
    #expect(updates(bodies["_lr_wide"]) == ["x0 = (x0 + 4); x1 = (x1 - 1); x5 = ?"])
    // `cmp x9, #10; cinc x5, x5, lo`: an unsigned test. `udiv`: not shown.
    #expect(updates(bodies["_lr_below"]) == ["x1 = (x1 - 1); x5 = ((mem64[x0] <\u{1D41} 10) ? (x5 + 1) : x5); x0 = (x0 + 8)"])
    #expect(updates(bodies["_lr_quot"]) == ["x0 = (x0 + 8); x1 = (x1 - 1); x5 = ?"])
}

@Test func aLapThatIsNotStraightOrStoresOrCallsClaimsNothingIfPresent() async throws {
    guard let bodies = try await structured("libLoopRegs.dylib") else { return }
    for name in ["_lr_store", "_lr_call", "_lr_swap"] {
        #expect(updates(bodies[name]).isEmpty, "\(name): \(bodies[name] ?? [])")
    }
}

@Test func swiftLoopsAtOSayWhatTheyCarryIfPresent() async throws {
    guard let bodies = try await structured("libLoopBody.opt.dylib") else { return }
    func body(_ prefix: String) -> [String]? { bodies.first { $0.key.hasPrefix(prefix) }?.value }
    // The overflow trap of the checked add is a second way out of the lap.
    #expect(updates(body("LoopBody.sumAll(")) == ["x0 = (x0 + mem64[x8]); x8 = (x8 + 8); x9 = (x9 - 1)"])
    #expect(updates(body("LoopBody.collatz(")) == ["x0 = (((x0 & 1) == 0) ? (x0 >>ˢ 1) : ((x0 + (x0 << 1)) + 1)); x8 = (x8 + 1)"])
    // The vectorised loop keeps its sums in q registers.
    let psum = updates(body("LoopBody.psum("))
    #expect(psum.first?.hasPrefix("q0 = ?; q1 = ?; q2 = ?; q3 = ?; ") == true, "\(psum)")
    // The pass for counters named `i`, and owns the loop.
    #expect(updates(body("LoopBody.mix(")).isEmpty, "\(body("LoopBody.mix(") ?? [])")
}

@Test func aLapValueRendersInTheRegistersAtTheTopOfTheLap() {
    let registers = [100: 8, 101: 0]
    func text(_ value: AbstractValue) -> String? { ValueTracer.renderLapValue(value, registerOf: registers) }
    #expect(text(.binary(.add, .local(101), .loadedFrom(.local(100), offset: 0))) == "(x0 + mem64[x8])")
    #expect(text(.loadedFrom(.local(100), offset: 16)) == "mem64[x8 + 0x10]")
    #expect(text(.loadedFrom(.local(100), offset: -8)) == "mem64[x8 - 0x8]")
    #expect(text(.binary(.add, .local(101), .unknown)) == nil)
    #expect(text(.local(7)) == nil)
    for (op, spelled) in [(AbstractBinaryOperator.unsignedLess, "<\u{1D41}"), (.unsignedLessEqual, "<=\u{1D41}"),
                          (.unsignedGreater, ">\u{1D41}"), (.unsignedGreaterEqual, ">=\u{1D41}"), (.less, "<")] {
        #expect(text(.binary(op, .local(101), .immediate(9))) == "(x0 \(spelled) 9)")
    }
    for op in [AbstractBinaryOperator.divide, .unsignedDivide, .remainder, .unsignedRemainder] {
        #expect(text(.binary(op, .local(101), .local(100))) == nil)
    }
}

@Test func aRegisterReadBeforeItIsWrittenIsCarried() throws {
    let engine = try #require(CapstoneEngine())
    // ldr x9, [x0], #8; add x5, x5, x9; subs x1, x1, #1
    let words: [UInt32] = [0xf8408409, 0x8b0900a5, 0xf1000421]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let instructions = engine.disassemble(data, address: 0x1000).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    #expect(ValueTracer.upwardExposedRegisters(instructions) == [0, 1, 5])
}

@Test func aLeafWithNothingElseKnownKeepsItsLapIfPresent() async throws {
    guard let bodies = try await structured("libLapLeaf.opt.dylib") else { return }
    let spin = bodies.first { $0.key.hasPrefix("LapLeaf.spin(") }?.value
    #expect(updates(spin) == ["x0 = ((x0 + (x0 << 4)) ^ x8); x8 = (x8 - 1)"], "\(spin ?? [])")
}

@Test func aLapThatLeavesEarlySaysWhatEachPieceUpdatesIfPresent() async throws {
    guard let regs = try await structured("libLoopRegs.dylib") else { return }
    // x0 moves on before the way out, so the first piece says so, and x9,
    // which its test reads; the sum and the count change after it.
    #expect(updates(regs["_lr_early"]) == ["x9 = mem64[x0]; x0 = (x0 + 8)", "x1 = (x1 - 1); x5 = (x5 + x9)"])
    let early = regs["_lr_early"] ?? []
    #expect(early.firstIndex(of: "x9 = mem64[x0]; x0 = (x0 + 8)").map { early[$0 + 1] } == "if (x9 == 0) {", "\(early)")
    guard let bodies = try await structured("libLapEarly.dylib") else { return }
    // Each piece names the registers at its own start.
    #expect(updates(bodies["_ee_twice"]) == ["x5 = (x5 + 1); x9 = mem64[x0]; x0 = (x0 + 8)", "x1 = (x1 - 1); x5 = (x5 + x9)"])
    // A load nothing reads is not printed.
    #expect(updates(bodies["_ee_dead"]) == ["x10 = mem64[x0]; x0 = (x0 + 8)", "x1 = (x1 - 1); x5 = (x5 + mem64[x0])"])
    // A flags test's compare reads x10, which nothing else does.
    #expect(updates(bodies["_ee_flags"]) == ["x9 = mem64[x0]; x10 = (mem64[x0] ^ arg3); x0 = (x0 + 8)", "x1 = (x1 - 1); x5 = (x5 + x9)"])
    // x6 is written again before the next lap reads it.
    #expect(updates(bodies["_ee_over"]) == ["x5 = (x5 + x6); x9 = mem64[x0]; x0 = (x0 + 8)", "x1 = (x1 - 1); x6 = 3"])
    for name in ["_ee_vector", "_ee_store"] {
        #expect(updates(bodies[name]).isEmpty, "\(name): \(bodies[name] ?? [])")
    }
}

/// The lines of a body that return.
private func returns(_ lines: [String]?) -> [String] {
    (lines ?? []).filter { $0.hasPrefix("return") }
}

@Test func aRegisterTheLoopCarriesIsNamedAfterItIfPresent() async throws {
    guard let bodies = try await structured("libLapExit.dylib") else { return }
    #expect(returns(bodies["_le_ret"]) == ["return // x0 = x5"])
    #expect(returns(bodies["_le_plus"]) == ["return // x0 = (x5 + 1)"])
    // Through a block only the loop's way out enters.
    #expect(returns(bodies["_le_next"]) == ["return // x0 = x5"])
    guard let swift = try await structured("libLoopBody.opt.dylib") else { return }
    let sumAll = swift.first { $0.key.hasPrefix("LoopBody.sumAll(") }?.value
    #expect(returns(sumAll) == ["return 0", "return x0"], "\(sumAll ?? [])")
}

@Test func aRegisterNoLongerHoldingTheLoopsValueIsNotNamedIfPresent() async throws {
    guard let bodies = try await structured("libLapExit.dylib") else { return }
    // x5 changed after the loop, so `x5` no longer means the loop's sum;
    // a block another edge enters keeps what it knew; and a register each
    // lap writes before reading carries nothing.
    for name in ["_le_bump", "_le_after", "_le_joined", "_le_later", "_le_merge", "_le_scratch"] {
        #expect(returns(bodies[name]) == ["return // x0 = ?"], "\(name): \(bodies[name] ?? [])")
    }
    // x0 is the loop's pointer, left as the last lap left it: `x0 = x0`
    // says nothing of a result, which a Double sum leaves in d0.
    guard let regs = try await structured("libLoopRegs.dylib") else { return }
    #expect(returns(regs["_lr_float"]) == ["return // d0 = ?"])
}
