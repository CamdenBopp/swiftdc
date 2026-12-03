import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An async function returns its error in x20. Where a rethrow and the
/// success return share one `br` through ResumeParent, x20 there is the
/// error on one path and zero on the other, and the exit read
/// `machine_return() /* unresolved Swift success/error exit */`.
/// asyncthrow.swift's `checkCancel` is `try Task.checkCancellation();
/// return x`.

@Test func anErrorIsSetOnTheEdgeItsTestSaysItIs() {
    let error = AbstractValue.callError(0x5cc)
    let isNil = AbstractValue.binary(.equal, error, .immediate(0))        // cbz x21: taken where nil
    let isSet = AbstractValue.binary(.notEqual, error, .immediate(0))     // cbnz x21: taken where set
    #expect(Disassembler.errorIsSet(error, where: isNil, holds: false))
    #expect(!Disassembler.errorIsSet(error, where: isNil, holds: true))
    #expect(Disassembler.errorIsSet(error, where: isSet, holds: true))
    #expect(!Disassembler.errorIsSet(error, where: isSet, holds: false))
    // The operands in the other order.
    #expect(Disassembler.errorIsSet(error, where: .binary(.notEqual, .immediate(0), error), holds: true))
    // A test of another call's error, of another constant, or by another relation.
    #expect(!Disassembler.errorIsSet(error, where: .binary(.notEqual, .callError(0x100), .immediate(0)), holds: true))
    #expect(!Disassembler.errorIsSet(error, where: .binary(.notEqual, error, .immediate(1)), holds: true))
    #expect(!Disassembler.errorIsSet(error, where: .binary(.unsignedLess, error, .immediate(0)), holds: true))
}

@Test func aRethrowAndTheReturnThroughOneAsyncExitAreSplitIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncThrow.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let resume = try #require(functions.first {
        $0.displayName.contains("resume partial function for AsyncThrow.checkCancel(")
    })
    let lines = resume.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(Array(lines.suffix(6)) == ["if (error != nil) {", "throw error", "}", "return arg0", "}", ""]
        || Array(lines.suffix(5)) == ["if (error != nil) {", "throw error", "}", "return arg0", "}"], "\(lines)")
    #expect(!lines.contains { $0.contains("machine_return") }, "\(lines)")
    // The path that rethrows ends in the throw, and the exit is a return.
    #expect(resume.instructions.filter { $0.thenThrows }.count == 1)
}

/// asyncexitshapes.s has the accepted shape and four that must stay
/// unresolved: work in the shared block, a path whose x20 is not shown to
/// be zero, an x20 set before any test of the error, and a typed throw.
@Test func onlyAProvenRethrowIsSplitFromTheReturnIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncExitShapes.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ prefix: String) throws -> [String] {
        try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix)").renderStructured()
            .components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") && !$0.isEmpty }
    }
    #expect(try body("M.plain(") == ["M.fail()", "if (error != nil) {", "throw error", "}", "return 7"])
    let unresolved = ["M.fail()", "machine_return() /* unresolved Swift success/error exit */"]
    // The shared block stores before the branch.
    #expect(try body("M.work(") == unresolved)
    // The other path loads x20 from memory.
    #expect(try body("M.loose(") == unresolved)
    // One path keeps the error in x20, entered by a comparison with one
    // and not by a test against nil.
    #expect(try body("M.early(") == unresolved)
    // A typed error is not in x20.
    #expect(try body("M.typed(") == unresolved)
}
