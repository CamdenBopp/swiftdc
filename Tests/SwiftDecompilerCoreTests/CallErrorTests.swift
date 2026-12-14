import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint E02-a. An untyped-throwing callee leaves its error in x21, and
/// the catch passes that register on. Nothing named it, so a catch read
/// `note(?)` and `swift_errorRelease(?)`, and a result chosen by whether
/// the call threw read `return ?`. callerror.swift states each function's
/// true behaviour; its providers are compiled separately.
private let unoptimized = "libCallError.dylib"
private let images = [unoptimized, "libCallError.opt.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("CallError.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// One throwing call: its error is `error`, in the test and in the catch.
@Test(arguments: images)
func aCatchNamesItsCallsErrorIfPresent(image: String) async throws {
    guard let one = try await text("one", in: image) else { return }
    #expect(one.contains("""
        if (error != nil) {
        CallErrorKit.note(error)
        swift_errorRelease(error)
        }
        """), "\(one)")
    if image == unoptimized {
        #expect(one.hasSuffix("return ((error != nil) ? 100 : r0)"), "\(one)")
    }
}

/// Two throwing calls: each error is numbered by its call, so the second
/// catch names the second call's and the sum says which call added what.
@Test(arguments: images)
func eachCallsErrorIsItsOwnIfPresent(image: String) async throws {
    guard let both = try await text("both", in: image) else { return }
    #expect(both.hasPrefix("""
        let r0 = CallErrorKit.providerOne(arg0)
        if (error1 != nil) {
        CallErrorKit.note(error1)
        swift_errorRelease(error1)
        }
        let r1 = CallErrorKit.providerTwo(arg0)
        if (error2 != nil) {
        CallErrorKit.note(error2)
        swift_errorRelease(error2)
        }
        """), "\(both)")
    #expect(both.hasSuffix(image == unoptimized
        ? "return ((error2 != nil) ? (((error1 != nil) ? 100 : (0 + r0)) + 200) : (((error1 != nil) ? 100 : (0 + r0)) + r1))"
        : "return ((error2 == nil) ? (r1 + ((error1 == nil) ? r0 : 100)) : (((error1 == nil) ? r0 : 100) + 200))"),
        "\(both)")
    // The first error kept across the second call is still the first's.
    let kept = try #require(try await text("kept", in: image))
    #expect(kept.contains("CallErrorKit.note(error2)"), "\(kept)")
    #expect(kept.contains("CallErrorKit.note(((error1 != nil) ? error1 : 0))"), "\(kept)")
    #expect(!kept.contains("note(error)") && !kept.contains("note(?)"), "\(kept)")
}

/// A caught error thrown on is that call's error. A typed throw comes back
/// in x0 with x21 only a flag, so no error value is named for it.
@Test(arguments: images)
func aRethrowAndATypedThrowIfPresent(image: String) async throws {
    guard let rethrown = try await text("rethrown", in: image) else { return }
    #expect(rethrown.contains("CallErrorKit.note(error)\nswift_willThrow(error)"), "\(rethrown)")
    if image == unoptimized {
        #expect(rethrown.contains("throw error") && rethrown.contains("return r0"), "\(rethrown)")
    }
    let typed = try #require(try await text("typed", in: image))
    #expect(typed.contains("__derived_enum_equals(?, ?)"), "\(typed)")
    #expect(!typed.contains("error1") && !typed.contains("(error)") && !typed.contains("error,"), "\(typed)")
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

/// The token is the callee's own signature's: plain `throws`, not typed,
/// not async, not a throwing parameter's.
@Test func onlyAnUntypedThrowingCalleeLeavesAnErrorToken() throws {
    //   mov x21, #0 ; bl f ; mov x0, x21 ; ret
    let words: [UInt32] = [0xd2800015, 0x9400000f, 0xaa1503e0, 0xd65f03c0]
    func exit(_ callee: String) throws -> AbstractValue? {
        let function = try #require(decoded(words, annotations: [0x04: callee]))
        #expect(function.instructions.map(\.text) == ["mov\tx21, #0", "bl\t0x40", "mov\tx0, x21", "ret"])
        return ValueTracer().analyze(function).exitValues[0x0c]
    }
    #expect(try exit("M.f() throws -> ()") == .callError(0x04))
    #expect(try exit("M.f(Swift.Int) throws -> Swift.Int") == .callError(0x04))
    // A typed error leaves a flag, which is no error value (sprint E05-b).
    #expect(try exit("M.f() throws(M.E) -> ()") == .callThrew(0x04))
    #expect(try exit("M.f() async throws -> ()") == nil)
    #expect(try exit("M.f(() throws -> ()) -> ()") == .immediate(0))
    #expect(try exit("M.f() -> ()") == .immediate(0))
    // An accessor's printed type can say `throws` of the closure it
    // returns; the accessor's own effect is not printed at all.
    #expect(try exit("M.T.p.getter : () throws -> Swift.Int") == nil)
    let sites = ValueTracer().analyze(try #require(decoded(words, annotations: [0x04: "M.f() throws -> ()"]))).callErrorSites
    #expect(sites == [0x04])
    let none = ValueTracer().analyze(try #require(decoded(words, annotations: [0x04: "M.f() throws(M.E) -> ()"]))).callErrorSites
    #expect(none.isEmpty)
}

/// The helpers: what x21 may hold before the call, the spelling, the test
/// that is baked, and a token forgotten when its call runs again.
@Test func theCallErrorHelpers() {
    #expect(ValueTracer.mayBeArmed(nil) && ValueTracer.mayBeArmed(.unknown) && ValueTracer.mayBeArmed(.immediate(0)))
    #expect(ValueTracer.mayBeArmed(.callError(8)))
    #expect(ValueTracer.mayBeArmed(.select(condition: .argument(0), whenTrue: .immediate(0), whenFalse: .callError(8))))
    #expect(!ValueTracer.mayBeArmed(.select(condition: .argument(0), whenTrue: .immediate(0), whenFalse: .argument(1))))
    #expect(!ValueTracer.mayBeArmed(.select(condition: .argument(0), whenTrue: .callResult(4), whenFalse: .immediate(0))))
    #expect(!ValueTracer.mayBeArmed(.immediate(1)) && !ValueTracer.mayBeArmed(.callResult(4)) && !ValueTracer.mayBeArmed(.argument(0)))

    #expect(Disassembler.callErrorName(8, among: [8]) == "error")
    #expect(Disassembler.callErrorName(8, among: [8, 4]) == "error2")
    #expect(Disassembler.callErrorName(4, among: [8, 4]) == "error1")
    #expect(Disassembler.callErrorName(12, among: [8]) == "?")
    #expect(Disassembler.callErrorName(12, among: [8, 4]) == "?")

    #expect(Disassembler.isCallErrorTest(.binary(.notEqual, .callError(4), .immediate(0))))
    #expect(Disassembler.isCallErrorTest(.binary(.equal, .immediate(0), .callError(4))))
    #expect(!Disassembler.isCallErrorTest(.binary(.notEqual, .callError(4), .immediate(1))))
    #expect(!Disassembler.isCallErrorTest(.binary(.notEqual, .argument(0), .immediate(0))))
    #expect(!Disassembler.isCallErrorTest(.binary(.add, .callError(4), .immediate(0))))
    #expect(!Disassembler.isCallErrorTest(.callError(4)))

    let token = AbstractValue.callError(4)
    for nested in [token, .loadedFrom(token, offset: 8), .unary(.negate, token), .binary(.add, .argument(0), token),
                   .binary(.add, token, .argument(0)),
                   .select(condition: token, whenTrue: .immediate(1), whenFalse: .immediate(2)),
                   .select(condition: .argument(0), whenTrue: token, whenFalse: .immediate(2)),
                   .select(condition: .argument(0), whenTrue: .immediate(2), whenFalse: token),
                   .aggregate([.immediate(1), token])] {
        #expect(ValueTracer.mentionsCallError(nested, of: 4), "\(nested)")
        #expect(!ValueTracer.mentionsCallError(nested, of: 8), "\(nested)")
    }
    #expect(!ValueTracer.mentionsCallError(.callResult(4), of: 4))

    var state = ValueTracer.State()
    state[.x(19)] = .callError(4)
    state[.x(20)] = .binary(.add, .callError(4), .immediate(1))
    state[.x(22)] = .callError(8)
    state[.x(23)] = .argument(0)
    ValueTracer.forgetCallError(of: 4, in: &state)
    #expect(state[.x(19)] == .unknown && state[.x(20)] == .unknown)
    #expect(state[.x(22)] == .callError(8) && state[.x(23)] == .argument(0))
    #expect(TypeInference.typeOf(.callError(4), arguments: [:]).category == .optional)
}
