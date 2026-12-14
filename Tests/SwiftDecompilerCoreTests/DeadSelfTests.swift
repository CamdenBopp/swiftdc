import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F02-b. `function signature specialization <Arg[1] = Dead> of
/// DeadSelf.Pair.none(Swift.Int) -> Swift.Int` is the method with its
/// unread `self` dropped. `Arg[n]` counts the formals first, so the dead
/// argument is past them and each formal is where the name prints it. Any
/// clause but an ownership change declined the whole entry, and its body,
/// `n &* 3`, rendered `return ?`. deadself.swift states the true results.
private func functions() async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/libDeadSelf.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

private func body(_ prefix: String, in functions: [DisassembledFunction]) throws -> String {
    let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

@Test func aSpecializationThatDropsItsSelfKeepsItsFormalsIfPresent() async throws {
    guard let functions = try await functions() else { return }
    let dead = "function signature specialization <Arg[1] = Dead> of "
    #expect(try body(dead + "DeadSelf.Pair.none(", in: functions) == "return (arg0 + (arg0 << 1))")
    // Under it, a generic specialization: T is Double, 8 bytes.
    #expect(try body(dead + "generic specialization <Swift.Double> of DeadSelf.Wrap.size(", in: functions) == "return (arg0 + 8)")
}

/// The call to it passes its formal and no receiver: the printed method
/// has one, the specialization does not.
@Test func aCallToADeadSelfSpecializationPassesNoReceiverIfPresent() async throws {
    guard let functions = try await functions() else { return }
    let thunk = try body("DeadSelf.Pair.none(", in: functions)
    #expect(thunk == "return function signature specialization <Arg[1] = Dead> of DeadSelf.Pair.none(arg0)")
    #expect(!thunk.contains("self"))
}

/// A dead formal moves the ones after it. A free function's clone is
/// placed without it (sprint C07-b): `helper(a, b)` returns b * 23, and b
/// is still arg1. A method's clone, whose `self` is among the arguments
/// counted, stays declined.
@Test func aSpecializationThatDropsAFormalKeepsTheSourceNumbersIfPresent() async throws {
    guard let functions = try await functions() else { return }
    #expect(try body("function signature specialization <Arg[0] = Dead, Arg[2] = Dead> of DeadSelf.Pair.skip(", in: functions) == "return ?")
    #expect(try body("function signature specialization <Arg[0] = Dead> of DeadSelf.helper(", in: functions) == "return (arg1 * 23)")
}

/// The rule on the names themselves.
@Test func aDeadArgumentKeepsTheLayoutOnlyPastTheFormals() {
    func keeps(_ name: String) -> Bool { Disassembler.signatureSpecializationKeepsLayout(name) }
    let spec = "function signature specialization "
    #expect(keeps(spec + "<Arg[1] = Dead> of M.P.none(Swift.Int) -> Swift.Int"))
    #expect(keeps(spec + "<Arg[0] = Owned To Guaranteed, Arg[2] = Dead> of M.P.two(M.C, Swift.Int) -> Swift.Int"))
    // Among the formals.
    #expect(!keeps(spec + "<Arg[0] = Dead> of M.P.none(Swift.Int) -> Swift.Int"))
    #expect(!keeps(spec + "<Arg[0] = Dead, Arg[2] = Dead> of M.P.skip(Swift.Int, Swift.Int) -> Swift.Int"))
    // Another kind of change, past the formals or not.
    #expect(!keeps(spec + "<Arg[1] = Exploded> of M.P.none(Swift.Int) -> Swift.Int"))
    #expect(!keeps(spec + "<Arg[1] = Dead and Owned To Guaranteed> of M.P.none(Swift.Int) -> Swift.Int"))
    // An `@out` result is argument 0: index 1 is then the formal.
    #expect(!keeps(spec + "<Arg[1] = Dead> of M.P.big(Swift.Int) -> M.Unknown"))
    // Async, a typed error and a tuple formal each move the count.
    #expect(!keeps(spec + "<Arg[1] = Dead> of M.P.none(Swift.Int) async -> Swift.Int"))
    #expect(!keeps(spec + "<Arg[1] = Dead> of M.P.none(Swift.Int) throws(M.E) -> Swift.Int"))
    #expect(!keeps(spec + "<Arg[1] = Dead> of M.P.pair((Swift.Int, Swift.Int)) -> Swift.Int"))
    // Only a dead argument is a dropped one: an ownership change of self
    // is not, and a call to it still follows the printed signature.
    #expect(Disassembler.signatureSpecializationDropsAnArgument(spec + "<Arg[1] = Dead> of M.P.none(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.signatureSpecializationDropsAnArgument(spec + "<Arg[1] = Owned To Guaranteed> of M.P.none(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.signatureSpecializationDropsAnArgument("M.P.dead(Swift.Int) -> Swift.Int"))
    #expect(Disassembler.formalCountWhenArgumentsAreItsFormals("M.P.two(M.C, Swift.Int) -> Swift.Int") == 2)
    #expect(Disassembler.formalCountWhenArgumentsAreItsFormals("generic specialization <Swift.Double> of M.W.size(Swift.Int) -> Swift.Int") == 1)
    #expect(Disassembler.formalCountWhenArgumentsAreItsFormals("M.P.big(Swift.Int) -> M.Unknown") == nil)
}
