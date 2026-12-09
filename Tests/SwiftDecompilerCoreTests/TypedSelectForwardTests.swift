import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint E05-b. A function that hands a typed-throwing call's outcome on
/// keeps one `ret` when optimized: x21 is a flag, the error travels in
/// x0, and both outcomes leave through two selects on the flag
/// (`cmp x21, #0; csel x21, x21, x8, eq; csinc x0, x9, x0, ne`). Nothing
/// tied the two selects to the call, so the exit read
/// `machine_return() /* unresolved Swift success/error exit */`.
/// typedselectforward.swift and typedselectforward.s state what each
/// function does.
private let images = [
    "libTypedSelectForward.dylib", "libTypedSelectForward.opt.dylib", "libTypedSelectForward.size.dylib",
]
private let optimized = images.filter { $0 != "libTypedSelectForward.dylib" }
/// -O with library evolution: Fault and Side are resilient, so a typed
/// error goes through a buffer and x0 at a throw is not the error.
private let evolution = "libTypedSelectForward.evolution.dylib"

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// A function's structured body, one trimmed statement per element.
private func body(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let function = try #require(
        functions.first { $0.displayName.hasPrefix("TypedSelectForward.\(name)(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
}

private let unresolved = "machine_return() /* unresolved Swift success/error exit */"

@Test(arguments: optimized)
func aTypedOutcomeBehindTwoSelectsIsOneForwardIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try body("forward", in: functions) == ["return try (TypedSelectForward.pick(arg0) + 1)"])
    #expect(try body("forwardPlain", in: functions) == ["return try TypedSelectForward.pick(arg0)"])
    // The selects the other way round (`csel x0, x8, x10, eq`).
    #expect(try body("forwardSide", in: functions) == ["return try (TypedSelectForward.pickSide(arg0) ^ 5)"])
}

@Test(arguments: images)
func anAuthoredTypedForwardIsOneForwardIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    // x21 left as the callee set it.
    #expect(try body("rawFlag", in: functions) == ["return try (TypedSelectForward.pick(arg0) + 1)"])
    // The error's x0 handed on without the mask.
    #expect(try body("unmasked", in: functions) == ["return try (TypedSelectForward.pick(arg0) + 1)"])
    // One bit carries both tags of a two-case error.
    #expect(try body("sideBit", in: functions) == ["return try (TypedSelectForward.pickSide(arg0) + 1)"])
}

@Test func anUnoptimizedTypedForwardKeepsItsBranchIfPresent() async throws {
    guard let functions = try await functions(in: "libTypedSelectForward.dylib") else { return }
    // Two exits behind a branch on x21: nothing merged, nothing to prove.
    #expect(try body("forward", in: functions) == [
        "let r0 = TypedSelectForward.pick(arg0)", "if (error == nil) {", "return (r0 + 1)", "} else {", "throw ?",
    ])
}

/// Each breaks one half of the proof; typedselectforward.s says which.
private let controls: [(name: String, calls: [String])] = [
    ("mismatched", ["TypedSelectForward.pick(arg0)"]),
    ("staleFlags", ["TypedSelectForward.pick(arg0)"]),
    ("otherOrigin", ["TypedSelectForward.count(arg0)", "TypedSelectForward.pick(arg0)"]),
    ("narrowMask", ["TypedSelectForward.pick(arg0)"]),
    ("gappedMask", ["TypedSelectForward.pick(arg0)"]),
    ("otherType", ["TypedSelectForward.pickOther(arg0)"]),
    ("bigCallee", ["TypedSelectForward.pickBig(arg0)"]),
    ("unarmed", ["TypedSelectForward.pick(arg0)", "TypedSelectForward.pick(arg0)"]),
    ("asyncCallee", ["TypedSelectForward.pickAsync(?)"]),
    ("mergedCallee", ["merged ….pick(arg0)"]),
    ("doubleResult", ["TypedSelectForward.pick(arg0)"]),
    ("flagBothWays", ["TypedSelectForward.pick(arg0)"]),
    ("swallowed", ["TypedSelectForward.pick(arg0)"]),
]

@Test func aResilientErrorIsNotForwardedFromX0IfPresent() async throws {
    guard let functions = try await functions(in: evolution) else { return }
    // The authored bodies select on x0 as if the error were there.
    #expect(try body("rawFlag", in: functions) == ["TypedSelectForward.pick(arg0)", unresolved])
    #expect(try body("unmasked", in: functions) == ["TypedSelectForward.pick(arg0)", unresolved])
    #expect(try body("sideBit", in: functions) == ["TypedSelectForward.pickSide(arg0)", unresolved])
    // The compiler's own forward copies the error between two buffers.
    #expect(try !body("forward", in: functions).contains { $0.contains("return try") })
}

@Test(arguments: images + [evolution])
func aTypedOutcomeMissingOneProofStaysUnresolvedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    for control in controls {
        // In the evolution build the merged body (`b pick`) reaches a pick
        // that reads x1, where the resilient typed error's buffer is passed
        // (`strb w8, [x1]`): the call shows that register as an unknown
        // second argument, and pick's opaque call may read more.
        let calls = image == evolution && control.name == "mergedCallee"
            ? ["merged ….pick(arg0, ?, …)"] : control.calls
        #expect(try body(control.name, in: functions) == calls + [unresolved], "\(control.name)")
    }
    // A path that skips the call reaches the same selects.
    let joined = try body("joined", in: functions)
    #expect(joined.last == unresolved)
    #expect(!joined.contains { $0.contains("try") })
    // One path leaves through a register, which no error proof follows.
    let opaque = try body("opaqueExit", in: functions)
    #expect(opaque.contains(unresolved) && !opaque.contains { $0.contains("try") })
}

/// The flag picks between two values of a function that throws nothing.
/// It is no value itself, so nothing built on it renders.
@Test(arguments: optimized)
func aValueSelectedOnTheFlagIsNotRenderedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try body("caught", in: functions) == ["TypedSelectForward.pick(arg0)", "return ?"])
}

@Test(arguments: optimized)
func aTypedOutcomeWithNoResultOfTheCallStaysUnresolvedIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    // `_ = try pick(x); return 7`: the returned lane is not pick's value.
    #expect(try body("constant", in: functions) == ["TypedSelectForward.pick(arg0)", unresolved])
    // A Double result leaves in d0, apart from the error's x0.
    #expect(try !body("forwardDouble", in: functions).contains { $0.contains("return try") })
}

private func decoded(_ words: [UInt32], annotations: [UInt64: String]) -> DisassembledFunction? {
    guard let engine = CapstoneEngine() else { return nil }
    let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
    let instructions = engine.disassemble(Data(bytes), address: 0).map {
        Instruction(address: $0.address, text: $0.text, annotation: annotations[$0.address],
                    controlFlow: $0.controlFlow, branchTarget: $0.branchTarget, detail: $0.detail)
    }
    return DisassembledFunction(symbol: "_test", demangledName: "test", startAddress: 0,
                                instructions: instructions, source: .symbol)
}

private let typedCallee = "M.f() throws(M.E) -> ()"

/// The flag is the typed callee's own, and only over an x21 that may be
/// the zero a caller arms it with.
@Test func aTypedThrowingCalleeLeavesItsFlag() throws {
    func exit(_ first: UInt32, _ callee: String) throws -> AbstractValue? {
        //   mov x21, #n ; bl f ; mov x0, x21 ; ret
        let function = try #require(decoded([first, 0x9400000f, 0xaa1503e0, 0xd65f03c0], annotations: [0x04: callee]))
        return ValueTracer().analyze(function).exitValues[0x0c]
    }
    let zero: UInt32 = 0xd2800015, one: UInt32 = 0xd2800035
    #expect(try exit(zero, typedCallee) == .callThrew(0x04))
    // Over a set x21 a callee that returns leaves the 1 it found.
    #expect(try exit(one, typedCallee) == nil)
    // An untyped error is a value, not this flag; no error is neither.
    #expect(try exit(zero, "M.f() throws -> ()") == .callError(0x04))
    #expect(try exit(zero, "M.f() -> ()") == .immediate(0))
    // The flag names no call's error.
    let analysis = ValueTracer().analyze(
        try #require(decoded([zero, 0x9400000f, 0xaa1503e0, 0xd65f03c0], annotations: [0x04: typedCallee])))
    #expect(analysis.callErrorSites.isEmpty)
}

/// The helpers of the exit proof, on values no fixture produces.
@Test func theTypedOutcomeHelpers() {
    let flag = AbstractValue.callThrew(8)
    #expect(ValueTracer.mayBeArmed(flag))

    func select(_ op: AbstractBinaryOperator, _ lhs: AbstractValue, _ rhs: AbstractValue) -> AbstractValue {
        .select(condition: .binary(op, lhs, rhs), whenTrue: .argument(0), whenFalse: .argument(1))
    }
    // `!= 0` throws on its true lane, `== 0` on its false one.
    let threwFirst = Disassembler.typedOutcomeLanes(select(.notEqual, flag, .immediate(0)))
    #expect(threwFirst?.site == 8 && threwFirst?.threw == .argument(0) && threwFirst?.returned == .argument(1))
    let returnedFirst = Disassembler.typedOutcomeLanes(select(.equal, .immediate(0), flag))
    #expect(returnedFirst?.site == 8 && returnedFirst?.threw == .argument(1) && returnedFirst?.returned == .argument(0))
    // Not the flag against zero, and not a test of equality.
    #expect(Disassembler.typedOutcomeLanes(select(.notEqual, flag, .immediate(1))) == nil)
    #expect(Disassembler.typedOutcomeLanes(select(.notEqual, .callError(8), .immediate(0))) == nil)
    #expect(Disassembler.typedOutcomeLanes(select(.notEqual, .argument(2), .immediate(0))) == nil)
    #expect(Disassembler.typedOutcomeLanes(select(.subtract, flag, .immediate(0))) == nil)
    #expect(Disassembler.typedOutcomeLanes(flag) == nil)

    func flagSelect(threw: AbstractValue, returned: AbstractValue, site: UInt64 = 8) -> AbstractValue {
        .select(condition: .binary(.notEqual, .callThrew(site), .immediate(0)), whenTrue: threw, whenFalse: returned)
    }
    #expect(Disassembler.isTypedOutcomeFlag(flag, ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flag, ofCallAt: 4))
    #expect(Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(1), returned: flag), ofCallAt: 8))
    #expect(Disassembler.isTypedOutcomeFlag(flagSelect(threw: flag, returned: .immediate(0)), ofCallAt: 8))
    // Another call's flag: in the condition, or in a lane.
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(1), returned: flag), ofCallAt: 4))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(1), returned: .immediate(0), site: 4), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(1), returned: .callThrew(4)), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .callThrew(4), returned: .immediate(0)), ofCallAt: 8))
    // Zero where it threw, set where it returned, or anything unknown.
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(0), returned: flag), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: flag, returned: .immediate(1)), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .argument(0), returned: .immediate(0)), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(flagSelect(threw: .immediate(1), returned: .argument(0)), ofCallAt: 8))
    #expect(!Disassembler.isTypedOutcomeFlag(.immediate(1), ofCallAt: 8))
}

/// A catch that returns one of two values is a select on the flag at its
/// `ret`. It renders as none, so the calls inside it are not bound for
/// it: `let r0 = tOneInt(arg0)` over `return ?` named a value nothing
/// read. f3_errors.swift states what each returns.
@Test func aCallOnlyAFlagSelectReadsIsNotBoundIfPresent() async throws {
    let path = "Fixtures/Sample/libF3Errors.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("F3Errors.\(name)(") }, "\(name)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
    }
    // A result in x0.
    #expect(try body("catchTOne") == ["F3Errors.tOneInt(arg0)", "return ?"])
    // A five-word result read back by word.
    #expect(try body("optTWideFive") == ["F3Errors.tWideFive(arg0)", "return ?"])
}
