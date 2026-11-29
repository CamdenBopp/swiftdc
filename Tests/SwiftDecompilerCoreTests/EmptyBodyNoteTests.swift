import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint X08. A body with instructions and no recovered statement printed
/// `// no non-runtime calls (leaf / pure computation)` whatever it held:
/// a bare return, two hidden releases, or a store to a global this view
/// has no statement for. The note now says what was seen and never that
/// the body is pure. emptycauses.swift and emptycauses.c state each body's
/// true behaviour.
private func views(_ name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libEmptyCauses.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix(name) },
                                "\(name) is not among \(functions.map(\.displayName))")
    return [function.renderStructured(), function.renderPseudo()]
}

@Test func aBareReturnIsCalledThatIfPresent() async throws {
    guard let views = try await views("EmptyCauses.empty(") else { return }
    for text in views {
        #expect(text.contains("    // nothing but a return\n"), Comment(rawValue: text))
        #expect(!text.contains("no statement recovered"), Comment(rawValue: text))
    }
}

@Test func aBodyOfHiddenRuntimeCallsCountsThemIfPresent() async throws {
    guard let views = try await views("EmptyCauses.drop(") else { return }
    for text in views {
        #expect(text.contains("// no statement recovered from 11 instructions: 2 runtime calls hidden"),
                Comment(rawValue: text))
        #expect(!text.contains("nothing but a return"), Comment(rawValue: text))
    }
}

@Test func aBodyWhoseStoreIsNotPrintedIsNotCalledPureIfPresent() async throws {
    guard let views = try await views("_empty_causes_set") else { return }
    for text in views {
        #expect(text.contains("    // no statement recovered from 4 instructions\n"), Comment(rawValue: text))
        #expect(!text.contains("hidden"), Comment(rawValue: text))
        #expect(!text.contains("pure"), Comment(rawValue: text))
        #expect(!text.contains("leaf"), Comment(rawValue: text))
    }
}

/// The control: a recovered statement leaves no note.
@Test func aBodyWithAStatementHasNoNoteIfPresent() async throws {
    guard let views = try await views("EmptyCauses.compute(") else { return }
    for text in views {
        #expect(text.contains("return "), Comment(rawValue: text))
        #expect(!text.contains("no statement recovered"), Comment(rawValue: text))
        #expect(!text.contains("nothing but a return"), Comment(rawValue: text))
    }
}

@Test func theNoStatementNoteSaysWhatWasSeen() {
    #expect(DisassembledFunction.noStatementNote(instructions: 1, hiddenCalls: 0)
        == "// no statement recovered from 1 instruction")
    #expect(DisassembledFunction.noStatementNote(instructions: 4, hiddenCalls: 0)
        == "// no statement recovered from 4 instructions")
    #expect(DisassembledFunction.noStatementNote(instructions: 3, hiddenCalls: 1)
        == "// no statement recovered from 3 instructions: 1 runtime call hidden")
    #expect(DisassembledFunction.noStatementNote(instructions: 11, hiddenCalls: 2)
        == "// no statement recovered from 11 instructions: 2 runtime calls hidden")
}

/// A hidden call is a named call or tail call with no statement of its own.
/// One whose result another statement prints is shown there, and a plain
/// instruction is no call.
@Test func aCallWhoseResultIsConsumedIsNotCountedHidden() {
    let named = Instruction(address: 0x1000, text: "bl 0x2000", annotation: "→ swift_release",
                            controlFlow: .call, branchTarget: 0x2000)
    #expect(DisassembledFunction.isHiddenCall(named))
    let consumed = Instruction(address: 0x1000, text: "bl 0x2000", annotation: "→ swift_retain",
                               controlFlow: .call, branchTarget: 0x2000, resultConsumed: true)
    #expect(!DisassembledFunction.isHiddenCall(consumed))
    let plain = Instruction(address: 0x1000, text: "mov x0, x1", controlFlow: .sequential)
    #expect(!DisassembledFunction.isHiddenCall(plain))
    // A branch inside the body names no callee.
    let jump = Instruction(address: 0x1000, text: "b 0x1008", controlFlow: .branch, branchTarget: 0x1008)
    #expect(!DisassembledFunction.isHiddenCall(jump))
}

/// One instruction that is not a return is not "nothing but a return".
@Test func aSingleInstructionThatDoesNotReturnIsNotABareReturn() {
    let function = DisassembledFunction(
        symbol: "_fragment", demangledName: nil, startAddress: 0x1000,
        instructions: [Instruction(address: 0x1000, text: "mov x0, x1", controlFlow: .sequential)],
        source: .symbol
    )
    let text = function.renderPseudo()
    #expect(text.contains("// no statement recovered from 1 instruction\n"), Comment(rawValue: text))
    #expect(!text.contains("nothing but a return"), Comment(rawValue: text))
}
