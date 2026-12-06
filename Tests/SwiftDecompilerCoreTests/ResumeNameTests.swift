import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A symbol's unmangled suffix names a different function, whatever the
/// rest of the name is cut down to. A property of function type has an
/// arrow of its own, and the cut there took the suffix with it.
@Test func aCalleeKeepsItsUnmangledSuffix() {
    let suffix = " with unmangled suffix \".resume.0\""
    #expect(DisassembledFunction.strippedCallee("M.T.f.modify : @convention(c) (Swift.Int32) -> Swift.Int32" + suffix)
        == "M.T.f.modify" + suffix)
    #expect(DisassembledFunction.strippedCallee("M.T.g.modify : (Swift.Int) -> Swift.Int" + suffix) == "M.T.g.modify" + suffix)
    #expect(DisassembledFunction.strippedCallee("M.T.a.modify : Swift.Int" + suffix) == "M.T.a.modify" + suffix)
    #expect(DisassembledFunction.strippedCallee("M.f(Swift.Int) -> Swift.Int with unmangled suffix \".cold.1\"")
        == "M.f with unmangled suffix \".cold.1\"")
    // No suffix, nothing added; a quoted clause that does not end the name is no suffix.
    #expect(DisassembledFunction.strippedCallee("M.T.f.modify : @convention(c) (Swift.Int32) -> Swift.Int32") == "M.T.f.modify")
    #expect(DisassembledFunction.strippedCallee("M.f(Swift.Int) -> Swift.Int") == "M.f")
}

/// resumename.swift at -O: `Second.g.modify`'s resume half is `b
/// <First.f.modify's resume half>`, which ends an access. It read
/// `ResumeName.First.f.modify(…)`, a call of the ramp.
@Test func aBranchIntoAResumeHalfIsNotACallOfTheRampIfPresent() async throws {
    let path = "Fixtures/Sample/libResumeName.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let thunk = try #require(functions.first {
        $0.displayName.hasPrefix("ResumeName.Second.g.modify") && $0.displayName.hasSuffix("with unmangled suffix \".resume.0\"")
    })
    let target = try #require(functions.first {
        $0.displayName.hasPrefix("ResumeName.First.f.modify") && $0.displayName.hasSuffix("with unmangled suffix \".resume.0\"")
    })
    #expect(thunk.instructions.count == 1 && thunk.instructions[0].branchTarget == target.startAddress)
    for text in [thunk.renderStructured(), thunk.renderPseudo()] {
        #expect(text.contains("ResumeName.First.f.modify with unmangled suffix \".resume.0\"("), Comment(rawValue: text))
        #expect(!text.contains("ResumeName.First.f.modify("), Comment(rawValue: text))
    }
}
