import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A caller arms x21 with zero, calls, and tests x21. Where the callee has
/// no signature the tracer can read (a vtable slot, a witness, a closure),
/// x21 afterwards is what that call left: zero where it returned, non-zero
/// where it threw. On the non-zero edge the callee made no result, typed
/// error or not, so the call's result name ends there. `viaClass(g, n) {
/// do { return try g.read(n) } catch { note(error) } }` read `let r0 =
/// Gauge.read(self: arg0, arg1)` then `note(r0)`: the thrown `Fault`
/// named as the Int `read` returned.

private func traced(_ words: [UInt32], callee: String?) throws -> (analysis: FunctionAnalysis, site: UInt64) {
    let engine = try #require(CapstoneEngine())
    let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(bytes, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
            branchTarget: item.branchTarget, detail: item.detail,
            callee: .kept(item.controlFlow == .call ? callee : nil))
    }
    let site = try #require(instructions.first { $0.controlFlow == .call }?.address)
    let function = DisassembledFunction(symbol: "_caller", demangledName: "M.caller(Swift.Int) -> Swift.Int",
        startAddress: 0x1000, instructions: instructions, source: .symbol)
    return (ValueTracer().analyze(function), site)
}

/// Whether `value` is, or is computed from, the result of the call at `site`.
private func mentions(_ site: UInt64, _ value: AbstractValue?) -> Bool {
    switch value {
    case .callResult(site)?, .callResultHigh(site)?: return true
    case .unary(_, let operand)?, .loadedFrom(let operand, _)?: return mentions(site, operand)
    case .binary(_, let lhs, let rhs)?: return mentions(site, lhs) || mentions(site, rhs)
    case .select(let condition, let yes, let no)?:
        return mentions(site, condition) || mentions(site, yes) || mentions(site, no)
    case .aggregate(let values)?: return values.contains { mentions(site, $0) }
    default: return false
    }
}

/// Each body arms x21, calls 0x2000, tests x21 and returns x0 on both
/// edges: (what, words, the `ret` reached with x21 zero, the `ret` reached
/// with it non-zero).
private let armedShapes: [(String, [UInt32], UInt64, UInt64)] = [
    // stp x29, x30, [sp, #-16]!; mov x21, #0; bl; cbnz x21, 1f; add x0, x0, #7; ldp; ret;
    // 1: add x0, x0, #9; ldp; ret
    ("cbnz x21, the error at the target",
     [0xa9bf7bfd, 0xd2800015, 0x940003fe, 0xb5000095, 0x91001c00, 0xa8c17bfd, 0xd65f03c0,
      0x91002400, 0xa8c17bfd, 0xd65f03c0],
     0x1018, 0x1024),
    // The same body with cbz: the error falls through.
    ("cbz x21, the error at the fallthrough",
     [0xa9bf7bfd, 0xd2800015, 0x940003fe, 0xb4000095, 0x91001c00, 0xa8c17bfd, 0xd65f03c0,
      0x91002400, 0xa8c17bfd, 0xd65f03c0],
     0x1024, 0x1018),
    // sub sp, #32; stp x29, x30, [sp, #16]; mov x21, #0; bl; str x0, [sp, #8]; cbnz x21, 1f;
    // ldr x0, [sp, #8]; ldp; add sp; ret; 1: ldr x0, [sp, #8]; ldp; add sp; ret
    ("the result spilled before the test, as -Onone does",
     [0xd10083ff, 0xa9017bfd, 0xd2800015, 0x940003fd, 0xf90007e0, 0xb50000b5,
      0xf94007e0, 0xa9417bfd, 0x910083ff, 0xd65f03c0,
      0xf94007e0, 0xa9417bfd, 0x910083ff, 0xd65f03c0],
     0x1024, 0x1034),
]

@Test(arguments: armedShapes)
func theResultOfAnArmedCallWithNoSignatureEndsAtItsErrorEdge(
    what: String, words: [UInt32], zero: UInt64, nonzero: UInt64
) throws {
    // No name at all (a `blr`), and a name that states no signature.
    for callee in [nil, "M.Gauge.read"] as [String?] {
        let (analysis, site) = try traced(words, callee: callee)
        let comment = Comment(rawValue: "\(what), \(callee ?? "no name")")
        #expect(!mentions(site, analysis.exitValues[nonzero]), comment)
        // The zero edge is the callee's normal return.
        #expect(mentions(site, analysis.exitValues[zero]), comment)
    }
}

/// x21 that nothing armed is not the call's flag: it is a callee-saved
/// register holding whatever it held, and its test says nothing about the
/// call. The result keeps its name on both edges.
@Test func aTestOfAnUnarmedRegisterAfterACallWithNoSignatureKeepsTheResult() throws {
    // stp; bl; cbnz x21, 1f; add x0, x0, #7; ldp; ret; 1: add x0, x0, #9; ldp; ret
    let words: [UInt32] = [0xa9bf7bfd, 0x940003ff, 0xb5000095, 0x91001c00, 0xa8c17bfd, 0xd65f03c0,
                           0x91002400, 0xa8c17bfd, 0xd65f03c0]
    let (analysis, site) = try traced(words, callee: nil)
    #expect(mentions(site, analysis.exitValues[0x1020]))
    #expect(mentions(site, analysis.exitValues[0x1014]))
}

/// A callee whose own signature is plain `throws` leaves its error in x21
/// as a token of that call (`callError`), which is not this rule's: its
/// result name is left as it was.
@Test(arguments: armedShapes)
func anArmedCallWithAnUntypedSignatureIsLeftAsItWas(
    what: String, words: [UInt32], zero: UInt64, nonzero: UInt64
) throws {
    let (analysis, site) = try traced(words, callee: "M.pick(Swift.Int) throws -> Swift.Int")
    #expect(mentions(site, analysis.exitValues[nonzero]), Comment(rawValue: what))
    #expect(mentions(site, analysis.exitValues[zero]), Comment(rawValue: what))
}

@Test func aConditionalErrorEdgeHoldsOnlyWhereItsOwnCallLeftTheRegister() {
    let typed = ValueTracer.ErrorEdge(result: .callResult(8), successor: 0x20)
    let conditional = ValueTracer.ErrorEdge(result: .callResult(8), successor: 0x20, armedCall: 8)
    // A typed callee's edge needs nothing of the state.
    #expect(ValueTracer.errorEdgeHolds(typed, in: [:]))
    #expect(ValueTracer.errorEdgeHolds(conditional, in: [.x(21): .callLeftError(8)]))
    // Another call's left-over, a named call's error, the armed zero
    // itself, and nothing known.
    #expect(!ValueTracer.errorEdgeHolds(conditional, in: [.x(21): .callLeftError(4)]))
    #expect(!ValueTracer.errorEdgeHolds(conditional, in: [.x(21): .callError(8)]))
    #expect(!ValueTracer.errorEdgeHolds(conditional, in: [.x(21): .immediate(0)]))
    #expect(!ValueTracer.errorEdgeHolds(conditional, in: [:]))
}

// MARK: - throwsites.swift

@Test func theErrorOfACallThroughASlotIsNotItsResultIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libThrowSites.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ThrowSites.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // A vtable slot, a witness, a closure: `note` is handed the
            // error, which nothing names, never the call's result.
            for name in ["viaClass(", "viaWitness(", "viaClosure("] {
                let text = try body(name, flat: flat)
                let comment = Comment(rawValue: "\(level) \(name)\n\(text)")
                #expect(text.contains("ThrowSites.note(?)"), comment)
                #expect(!text.contains("note(r0") && !text.contains("note((r0"), comment)
                #expect(!text.contains("note(/*") && !text.contains("note((/*"), comment)
            }
            // The calls themselves are still there.
            let viaClass = try body("viaClass(", flat: flat)
            #expect(viaClass.contains("ThrowSites.Gauge.read(self: arg0, arg1)"), Comment(rawValue: viaClass))
            let viaWitness = try body("viaWitness(", flat: flat)
            #expect(viaWitness.contains("witness for arg0(arg1, …)"), Comment(rawValue: viaWitness))
        }
    }
}
