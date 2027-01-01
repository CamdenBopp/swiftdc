import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `sdiv` on an operand typed UInt printed the bare `/`, the text `udiv`
/// on a UInt prints: `UInt(bitPattern: Int(bitPattern: a) / 7)` and
/// `a / 7` both read `return (arg0 / 7)` (valuesweep.swift). For a =
/// UInt.max the first is 0 and the second 0x2492492492492492.

@Test func aSignedDivisionWithAnUnsignedOperandNeedsItsMark() {
    let unsigned: [Int: ValueType] = [0: .unsignedInteger(64), 1: .unsignedInteger(64)]
    let signed: [Int: ValueType] = [0: .signedInteger(64), 1: .signedInteger(64)]
    #expect(Disassembler.signedDivisionNeedsMark(.argument(0), .immediate(7), arguments: unsigned))
    #expect(Disassembler.signedDivisionNeedsMark(.argument(0), .argument(1), arguments: unsigned))
    // Either side decides: `Int(bitPattern: b)` as the divisor.
    #expect(Disassembler.signedDivisionNeedsMark(.argument(0), .argument(1), arguments: [1: .unsignedInteger(64)]))
    #expect(Disassembler.signedDivisionNeedsMark(.immediate(100), .argument(1), arguments: [1: .unsignedInteger(64)]))
    // Signed or untyped operands read as the signed operation already.
    #expect(!Disassembler.signedDivisionNeedsMark(.argument(0), .argument(1), arguments: signed))
    #expect(!Disassembler.signedDivisionNeedsMark(.argument(0), .immediate(7), arguments: [:]))
    #expect(!Disassembler.signedDivisionNeedsMark(.immediate(9), .immediate(7), arguments: unsigned))
}

@Test func signedDivisionOfUnsignedOperandsShowsTheSignedOperatorIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libValueSweep.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ValueSweep.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // `sdiv x0, x0, x8` with x8 = 7, or the signed magic division.
            let constant = try body("sdivK(", flat: flat)
            #expect(constant.contains("return (arg0 /\u{02E2} 7)"), Comment(rawValue: constant))
            // `sdiv x9, x0, x8; msub x0, x9, x8, x0`.
            let remainder = try body("sremOnUInts(", flat: flat)
            #expect(remainder.contains("return (arg0 %\u{02E2} (arg1 | 1))"), Comment(rawValue: remainder))
            // At -O and -Osize `sdivOnUInts` is a branch to `sdivOnInts`,
            // the same code: only -Onone has its own `sdiv`.
            if level == "Onone" {
                let register = try body("sdivOnUInts(", flat: flat)
                #expect(register.contains("return (arg0 /\u{02E2} (arg1 | 1))"), Comment(rawValue: register))
                // `udiv` on UInt operands stays the bare operator.
                let unsigned = try body("udivOnUInts(", flat: flat)
                #expect(unsigned.contains("return (arg0 / (arg1 | 1))"), Comment(rawValue: unsigned))
            }
            // `sdiv` on Int operands stays bare, and `udiv` on Int keeps
            // the unsigned mark.
            let signed = try body("sdivOnInts(", flat: flat)
            #expect(signed.contains("return (arg0 / (arg1 | 1))"), Comment(rawValue: signed))
            let marked = try body("udivOnInts(", flat: flat)
            #expect(marked.contains("return (arg0 /\u{1D41} (arg1 | 1))"), Comment(rawValue: marked))
        }
    }
}
