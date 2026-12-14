import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function whose signature throws is entered with x21 armed by its
/// caller, and it keeps that register in a callee-saved one across its
/// calls (`mov x19, x21` … `mov x21, x19`). The tracer follows the armed
/// register from the entry, through a call that leaves an error in it, and
/// through a join of paths that hold different error register values.

private func body(_ words: [UInt32], callees: [String] = []) throws -> DisassembledFunction {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    var names = callees[...]
    let instructions = decoded.map { item in
        Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
            branchTarget: item.branchTarget, detail: item.detail,
            callee: .kept(item.controlFlow == .call ? names.popFirst() : nil))
    }
    return DisassembledFunction(symbol: "_armed", demangledName: nil, startAddress: 0x1000,
                                instructions: instructions, source: .address)
}

private func armedTracer() -> ValueTracer {
    var tracer = ValueTracer()
    tracer.entryArmsErrorRegister = true
    return tracer
}

private let call: UInt32 = 0x940003ff          // bl
private let movX0X21: UInt32 = 0xaa1503e0      // mov x0, x21
private let movX0X19: UInt32 = 0xaa1303e0      // mov x0, x19
private let movX19X21: UInt32 = 0xaa1503f3     // mov x19, x21
private let movX19X1: UInt32 = 0xaa0103f3      // mov x19, x1
private let ret: UInt32 = 0xd65f03c0

/// `bl sub; mov x0, x21; ret`. Entered armed, x21 after the call is what
/// that call left. Entered with nothing known of x21, it is not.
@Test func aCallEnteredFromAnArmedEntryLeavesItsError() throws {
    let function = try body([call, movX0X21, ret], callees: ["sub_2000"])
    #expect(armedTracer().analyze(function).exitValues[0x1008] == .callLeftError(0x1000))
    #expect(ValueTracer().analyze(function).exitValues[0x1008] == nil)
}

/// `bl thrower; mov x0, x21; ret`, where the callee's signature throws:
/// the armed entry is an armed register for it, so x21 is its error.
@Test func anArmedEntryIsArmedForANamedThrowingCall() throws {
    let function = try body([call, movX0X21, ret], callees: ["Kit.thrower() throws -> ()"])
    #expect(armedTracer().analyze(function).exitValues[0x1008] == .callError(0x1000))
}

/// `mov x19, x21; cbz x0, L; bl sub; mov x19, x21; L: mov x0, x19; ret`.
/// x19 holds the armed entry on one path and what the call left on the
/// other: still an error register, of no one call.
@Test func aSavedErrorRegisterKeepsItsMeaningWherePathsMeet() throws {
    let cbzX0Skip2: UInt32 = 0xb4000060          // cbz x0, +12
    let function = try body([movX19X21, cbzX0Skip2, call, movX19X21, movX0X19, ret], callees: ["sub_2000"])
    #expect(armedTracer().analyze(function).exitValues[0x1014] == .armedErrorRegister)
}

/// The same join where one path wrote an argument into x19: nothing is
/// claimed of it.
@Test func aJoinWithAnOrdinaryValueIsNoErrorRegister() throws {
    let cbzX0Skip1: UInt32 = 0xb4000040          // cbz x0, +8
    let function = try body([movX19X21, cbzX0Skip1, movX19X1, movX0X19, ret])
    #expect(armedTracer().analyze(function).exitValues[0x1010] == nil)
}

/// `cbz x0, L; bl thrower; L: mov x0, x21; ret`. One path holds the
/// armed entry and the other the named error of a call: where they meet,
/// x21 is an error register of no one call.
@Test func aNamedErrorMeetingAnArmedRegisterIsAnErrorRegister() throws {
    let cbzX0Skip1: UInt32 = 0xb4000040          // cbz x0, +8
    let function = try body([cbzX0Skip1, call, movX0X21, ret], callees: ["Kit.thrower() throws -> ()"])
    #expect(armedTracer().analyze(function).exitValues[0x100c] == .armedErrorRegister)
}

private func named(_ symbol: String, _ name: String) -> DisassembledFunction {
    DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol)
}

/// Only a Swift function whose own signature throws is entered armed.
@Test func onlyAThrowingSwiftFunctionIsEnteredArmed() {
    #expect(Disassembler.entryArmsErrorRegister(named("_$s3Kit4workyyKF", "Kit.work() throws -> ()")))
    #expect(!Disassembler.entryArmsErrorRegister(named("_$s3Kit4workyyF", "Kit.work() -> ()")))
    #expect(!Disassembler.entryArmsErrorRegister(named("_$s3Kit4workyyYaKF", "Kit.work() async throws -> ()")))
    // A C symbol whose text happens to read like a throwing signature.
    #expect(!Disassembler.entryArmsErrorRegister(named("_kit_work", "Kit.work() throws -> ()")))
}

/// A specialization whose thrown type is `Never` throws nothing and keeps
/// the convention. `transform<Never>` in libTypedThrowsNever is `blr x8;
/// str x21, [sp]; cbz x21, …; brk #1` with no write of x21 before the
/// call: it relies on the caller's zero, so it is entered armed and its
/// test is an error check by proof.
@Test func aNeverThrowingSpecializationIsEnteredArmedIfPresent() async throws {
    let path = "Fixtures/Sample/libTypedThrowsNever.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let never = try #require(functions.first {
        $0.displayName.hasPrefix("generic specialization <serialized, Swift.Never> of TypedThrowsNeverLib.transform") })
    #expect(never.specializationBindsThrownTypeToNever)
    #expect(Disassembler.entryArmsErrorRegister(never))
    let tests = never.instructions.filter { $0.controlFlow == .conditionalBranch && $0.text.contains("x21") }
        .map { $0.facts.condition ?? "unproven" }
    #expect(tests == ["error == nil"], "\(tests)")
}

/// `mov x21, #0; bl a; bl b`. x21 at the second call is what the first
/// left, which names no error: the site records none.
@Test func anUnnamedErrorRegisterIsNoSiteState() throws {
    let function = try body([0xd2800015, call, call, ret], callees: ["sub_2000", "sub_3000"])
    let analysis = ValueTracer().analyze(function)
    #expect(analysis.callSites[0x1008]?.errorValue == .unknown)
    let entered = try body([call, ret], callees: ["sub_2000"])
    #expect(armedTracer().analyze(entered).callSites[0x1000]?.errorValue ?? .unknown == .unknown)
}

/// A test of the armed register against zero is an error check, and a
/// value chosen on it counts no use of a call's result.
@Test func aTestOfTheArmedRegisterIsAnErrorCheck() {
    #expect(Disassembler.callOutcomeTest(.binary(.notEqual, .armedErrorRegister, .immediate(0))) == true)
    #expect(Disassembler.callOutcomeTest(.binary(.equal, .immediate(0), .armedErrorRegister)) == false)
    #expect(Disassembler.mentionsTypedFlag(
        .select(condition: .binary(.equal, .armedErrorRegister, .immediate(0)), whenTrue: .callResult(4), whenFalse: .immediate(1))))
}

private func errorTests(_ prefix: String, in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix) in \(image)")
    return function.instructions.filter { $0.controlFlow == .conditionalBranch && $0.text.contains("x21") }
        .map { $0.facts.condition ?? "unproven" }
}

/// `F4.invokeThrowing` and `F3Errors.applyTyped` throw, call their closure
/// argument through a pointer without zeroing x21, and test x21 after it.
/// The condition is the tracer's, written on the branch.
@Test func aThrowingFunctionsClosureCallIsCheckedByProofIfPresent() async throws {
    if let tests = try await errorTests("F4.invokeThrowing(", in: "libF4.Onone.dylib") {
        #expect(!tests.isEmpty && tests.allSatisfy { $0.hasPrefix("error ") }, "\(tests)")
    }
    if let tests = try await errorTests("F3Errors.applyTyped<", in: "libF3Errors.O.dylib") {
        #expect(!tests.isEmpty && tests.allSatisfy { $0.hasPrefix("error ") }, "\(tests)")
    }
}
