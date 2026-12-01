import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint E03-b. A typed throw whose path joins the return's own tail was
/// always `throw ?`: a function that returns nothing folds the throw's
/// `mov w0, #tag` into the shared tail (`mov w21, #1; b tail` … `tail:
/// mov w0, #1; ret`), and the case was looked for where the path ends,
/// never at the `ret` it reaches. -Onone, which keeps the throw's own
/// exit, named `throw Fault.mid` for the same source.
/// typedthrowtail.swift and typedthrowtail.s state what each throws.
private let images = ["libTypedThrowTail.dylib", "libTypedThrowTail.opt.dylib", "libTypedThrowTail.size.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// The `throw …` lines of a function's structured render, in order.
private func thrown(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let function = try #require(functions.first { $0.displayName.hasPrefix("TypedThrowTail.\(name)(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("throw ") }
}

@Test(arguments: images)
func aTypedThrowIntoTheReturnsTailNamesItsCaseIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    // The same at every level: unoptimized from the throw's own exit,
    // optimized from the tail it joins.
    #expect(try thrown("midOrNote", in: functions) == ["throw TypedThrowTail.Fault.mid"])
    #expect(try thrown("lowOrNote", in: functions) == ["throw TypedThrowTail.Fault.low"])
    #expect(try thrown("highOrNote", in: functions) == ["throw TypedThrowTail.Fault.high"])
    // A float and an integer result beside the error: it is in x0.
    #expect(try thrown("mixed", in: functions) == ["throw TypedThrowTail.Fault.high"])
    if image == "libTypedThrowTail.opt.dylib" {
        // Two paths into one tail, each with its own tag.
        #expect(try thrown("either", in: functions) == ["throw TypedThrowTail.Fault.low", "throw TypedThrowTail.Fault.high"])
    } else {
        #expect(try thrown("either", in: functions).allSatisfy {
            ["throw ?", "throw TypedThrowTail.Fault.low", "throw TypedThrowTail.Fault.high"].contains($0)
        })
    }
    // Beside a five-word result the error goes through its buffer: the
    // tag stored there is the case (sprint E04-a), and the tail's x0,
    // another case's tag, is not.
    #expect(try thrown("wideTail", in: functions) == ["throw TypedThrowTail.Fault.high"])
    // An untyped error is a box in x21, a payload is no tag, and a path
    // end that reaches two tails throws neither tail's tag for certain.
    for name in ["untyped", "coded", "forked"] {
        let throwLines = try thrown(name, in: functions)
        #expect(!throwLines.isEmpty && throwLines.allSatisfy { $0 == "throw ?" }, "\(image) \(name): \(throwLines)")
    }
}

/// The note and the fact say the same thing, and only a named error has
/// a value.
@Test func aMergedThrowCarriesItsErrorAsAFactIfPresent() async throws {
    guard let functions = try await functions(in: "libTypedThrowTail.opt.dylib") else { return }
    func merged(_ name: String) throws -> [Instruction] {
        try #require(functions.first { $0.displayName.hasPrefix("TypedThrowTail.\(name)(") }).instructions
            .filter(\.thenThrows)
    }
    let mid = try merged("midOrNote")
    #expect(mid.map(\.facts.thrownValue) == ["TypedThrowTail.Fault.mid"])
    #expect(mid.first?.annotation?.contains("then throw TypedThrowTail.Fault.mid") == true)
    let forked = try merged("forked")
    #expect(forked.map(\.facts.thrownValue) == [nil])
    #expect(forked.first?.annotation?.contains("then throw ?") == true)
    #expect(try merged("wideTail").map(\.facts.thrownValue) == ["TypedThrowTail.Fault.high"])
}

/// The flat statement of a path that throws after its instruction.
@Test func aThrowAfterAStatementSpellsItsError() {
    func statement(_ thrownValue: String?, note: String) -> String? {
        var facts = Instruction.Facts(thenThrows: true)
        facts.thrownValue = thrownValue
        let call = Instruction(address: 0x1000, text: "bl _work", annotation: "work  \(note)", controlFlow: .call,
                               callArguments: [], callee: .kept("work"), facts: facts)
        return DisassembledFunction.pseudoStatement(of: call, hideRuntime: true)
    }
    #expect(statement("M.E.b", note: "then throw M.E.b") == "work()\nthrow M.E.b")
    #expect(statement(nil, note: "then throw ?") == "work()\nthrow ?")
}
