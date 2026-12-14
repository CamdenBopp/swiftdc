import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A block that branches back to itself is tested at the bottom: its work
/// runs before the test on every pass, the first included. Its test was
/// lifted into a `while`, which runs one pass fewer. `s155_loop_down` in
/// cfa.swift is `while i > 0 { acc = acc &* 5 ^ i; i &-= 1 }`, compiled to
/// `…; subs x0, x0, #1; b.hi`, and rendered `while (i >ᵁ 1) { i -= 1 }`:
/// two passes for a count of three. The step is written for the value the
/// test read, so it stays after the test, inside a `while (true)`. A loop
/// with no named step renders `do { } while (…)`: `_sum` in
/// WrittenFlagsTests.
@Test func aSelfLoopIsNotRotatedIntoAWhileIfPresent() async throws {
    let path = "Fixtures/Sample/libCFA.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "s155_loop_down")
    }
    let function = try #require(functions.first { $0.displayName.contains("s155_loop_down") })
    for text in [function.renderStructured()] {
        #expect(!text.contains("while (i >ᵁ 1)"), Comment(rawValue: text))
        // The pass that ends the loop still runs: the test is inside.
        #expect(text.contains("while (true) {") && text.contains("if (i >ᵁ 1) {\n                i -= 1\n                continue\n")
                && text.contains("break"), Comment(rawValue: text))
        #expect(!text.contains("do {"), Comment(rawValue: text))
    }
}

/// Eight elements are eight passes: `for v in table163` at -Osize tests
/// `i + 8 != 64` at the bottom, and read `while ((i + 8) != 64)`, seven.
@Test func aTableLoopKeepsItsLastPassIfPresent() async throws {
    let path = "Fixtures/Sample/libCFA.Osize.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "s163_loop_array")
    }
    let text = try #require(functions.first { $0.displayName.contains("s163_loop_array") }).renderStructured()
    #expect(!text.contains("while ((i + 8) != 64)"), Comment(rawValue: text))
    #expect(text.contains("if ((i + 8) != 64) {"), Comment(rawValue: text))
    // Both arms of that `if` leave, so no second `break` follows it.
    #expect(text.components(separatedBy: "break").count == 2, Comment(rawValue: text))
}

/// `repeat { tick(i); i &+= 1 } while i < a` at -O is one block: the call,
/// then the test. The call stays inside the loop, ahead of the test.
@Test func aCallInAOneBlockLoopRunsBeforeItsTestIfPresent() async throws {
    let path = "Fixtures/Sample/libCFA.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "s171_loop_calls_repeat")
    }
    let text = try #require(functions.first { $0.displayName.contains("s171_loop_calls_repeat") }).renderStructured()
    #expect(text.contains("    do {\n        CFA.tick(?)\n    } while (x20 != x19)\n"), Comment(rawValue: text))
}
