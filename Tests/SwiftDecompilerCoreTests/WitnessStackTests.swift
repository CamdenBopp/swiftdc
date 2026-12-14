import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G01-e. A generic function's polymorphic arguments follow its
/// formals in order: each parameter's metadata, then a table for each
/// conformance requirement. A table that did not fit x0 to x7 was
/// dropped, so with six Ints and a T (address in x6, metadata in x7) the
/// witness call rendered `indirect_call(?)`: its table is the first eight
/// bytes above the entry sp. witnessstack.swift states each function's
/// registers and slots.
private let named = ["libWitnessStack.dylib", "libWitnessStack.opt.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// -Osize outlines these bodies; the other two levels keep the call.
@Test(arguments: named)
func aWitnessTableOnTheStackNamesItsCallIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    func body(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("WitnessStack.\(name)<") }, "\(name) in \(image)")
            .renderStructured()
    }
    // In registers, as before.
    #expect(try body("five").contains("WitnessStack.Weigh requirement 0 (method) witness for A(self: arg6, "))
    // The one table, at the entry sp.
    #expect(try body("six").contains("WitnessStack.Weigh requirement 0 (method) witness for A(self: arg7, "))
    // Two tables in signature order, Tag's and then Weigh's: the second
    // slot and the first.
    #expect(try body("sixTwo").contains("WitnessStack.Weigh requirement 0 (method) witness for A(self: arg7, "))
    #expect(try body("sixTwoTag").contains("WitnessStack.Tag requirement 0 (method) witness for A(self: arg7, "))
    // Tag's table in x7 and Weigh's on the stack.
    #expect(try body("fiveTwo").contains("WitnessStack.Weigh requirement 0 (method) witness for A(self: arg6, "))
    for name in ["five", "six", "sixTwo", "sixTwoTag", "fiveTwo"] {
        #expect(try !body(name).contains("indirect_call("), "\(image) \(name)")
    }
    // The metadata, or the value itself, on the stack: nothing is placed.
    for name in ["seven", "eight"] {
        let text = try body(name)
        #expect(text.contains("indirect_call(") && !text.contains(" witness for A("), "\(image) \(name): \(text)")
    }
}

/// The Float formal is in v0 whatever the general registers hold.
@Test func aFullGeneralBankLeavesTheFloatFormalInV0IfPresent() async throws {
    for image in named {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else { return }
        for (name, float) in [("WitnessStack.five<", 5), ("WitnessStack.six<", 6), ("WitnessStack.sixTwo<", 6)] {
            let report = try await withStableDependencies { try await LabReport.report(path: path, function: name) }
            let entry = try #require(report.components(separatedBy: "\n").first { $0.hasPrefix("  entry") })
            #expect(entry.contains("v0=float-result(arg\(float))"), "\(image) \(name): \(entry)")
            #expect(!entry.contains("v1="), "\(image) \(name): \(entry)")
        }
    }
}

/// Where each table is placed, from the symbol and the metadata's register.
@Test func aTablePastTheRegistersTakesTheNextStackSlot() {
    func tables(_ symbol: String, _ name: String, metadata: [String: String]) -> [String: Int] {
        let function = DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0x1000,
                                            instructions: [], source: .symbol)
        return Disassembler.genericWitnessTableRegisters(of: function, metadata: metadata)
    }
    let ints = { (count: Int) in Array(repeating: "Swift.Int", count: count).joined(separator: ", ") }
    let five = "WitnessStack.five<A where A: WitnessStack.Weigh>(\(ints(5)), Swift.Float, A) -> Swift.Int"
    let six = "WitnessStack.six<A where A: WitnessStack.Weigh>(\(ints(6)), Swift.Float, A) -> Swift.Int"
    let sixTwo = "WitnessStack.sixTwo<A where A: WitnessStack.Tag, A: WitnessStack.Weigh>(\(ints(6)), Swift.Float, A) -> Swift.Int"
    let fiveTwo = "WitnessStack.fiveTwo<A where A: WitnessStack.Tag, A: WitnessStack.Weigh>(\(ints(5)), Swift.Float, A) -> Swift.Int"
    #expect(tables("_$s12WitnessStack4fiveyS2i_S4iSfxtAA5WeighRzlF", five, metadata: ["x6": "A"]) == ["x7": 0])
    #expect(tables("_$s12WitnessStack3sixyS2i_S5iSfxtAA5WeighRzlF", six, metadata: ["x7": "A"]) == ["stack0": 0])
    #expect(tables("_$s12WitnessStack6sixTwoyS2i_S5iSfxtAA3TagRzAA5WeighRzlF", sixTwo, metadata: ["x7": "A"])
        == ["stack0": 0, "stack1": 1])
    #expect(tables("_$s12WitnessStack7fiveTwoyS2i_S4iSfxtAA3TagRzAA5WeighRzlF", fiveTwo, metadata: ["x6": "A"])
        == ["x7": 0, "stack0": 1])
    // No metadata in a register: no table anywhere.
    #expect(tables("_$s12WitnessStack3sixyS2i_S5iSfxtAA5WeighRzlF", six, metadata: [:]).isEmpty)

    #expect(ValueTracer.incomingStackKey(slot: 0) == "stack0")
    #expect(ValueTracer.incomingStackLocation(key: "stack0") == .stack(0))
    #expect(ValueTracer.incomingStackLocation(key: "stack2") == .stack(16))
    for key in ["x7", "stack", "stack-1", "stackx"] {
        #expect(ValueTracer.incomingStackLocation(key: key) == nil, "\(key)")
    }
}

/// `ldr x0, [sp, #offset]; ret` at an entry whose first stack slot is a
/// witness table.
@Test func anEntrysStackSlotHoldsItsWitnessTable() throws {
    let engine = try #require(CapstoneEngine())
    func exit(load: UInt32) -> AbstractValue? {
        let bytes = Data([load, 0xd65f03c0].flatMap { word in (0 ..< 4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let instructions = engine.disassemble(bytes, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail, callee: .kept(nil))
        }
        let function = DisassembledFunction(symbol: "f", demangledName: nil, startAddress: 0x1000,
                                            instructions: instructions, source: .address)
        return ValueTracer().analyze(function, entry: .swiftFunction(
            scalarArguments: [:], genericMetadata: ["x7": "A"], genericWitnessTables: ["stack0": 0, "stack1": 1])
        ).exitValues[0x1004]
    }
    #expect(exit(load: 0xf94003e0) == .genericWitnessTable(0))   // ldr x0, [sp]
    #expect(exit(load: 0xf94007e0) == .genericWitnessTable(1))   // ldr x0, [sp, #8]
    #expect(exit(load: 0xf9400be0) != .genericWitnessTable(0))   // ldr x0, [sp, #16]
    #expect(exit(load: 0xf9400be0) != .genericWitnessTable(1))
}
