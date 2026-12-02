import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `rsum` in sideentry.swift is `for i in stride(from: a.count - 1,
/// through: 0, by: -1)`. At -O the loop is entered at two blocks: in the
/// middle with the counter at count - 1, and at the top with 0. It read
/// `var i = 0` and `i -= 1`, a loop that runs once.
@Test func aLoopEnteredAtTwoBlocksNamesNoCounterIfPresent() async throws {
    let path = "Fixtures/Sample/libSideEntry.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "rsum")
    }
    let text = try #require(functions.first { $0.displayName.contains("SideEntry.rsum") }).renderStructured()
    #expect(!text.contains("var i") && !text.contains("i -= 1") && !text.contains("(i >"), Comment(rawValue: text))
    // The jump into the middle is still shown.
    #expect(text.contains("goto loc_") && text.contains("while (true) {"), Comment(rawValue: text))
}

/// Blocks 1 (the header), 2 and 3 form the loop; 3 branches back to 1.
@Test func aLoopIsEnteredOnlyAtItsHeaderWhenNothingElseLeadsIn() {
    let body: Set<UInt64> = [1, 2, 3]
    // 0 enters at the header.
    #expect(ValueTracer.isEnteredOnlyAtHeader(
        body: body, header: 1, entry: 0, predecessors: [1: [0, 3], 2: [1], 3: [2]]))
    // 0 also jumps to block 3.
    #expect(!ValueTracer.isEnteredOnlyAtHeader(
        body: body, header: 1, entry: 0, predecessors: [1: [0, 3], 2: [1], 3: [2, 0]]))
    // The function starts at block 2, which no block outside the loop leads to.
    #expect(!ValueTracer.isEnteredOnlyAtHeader(
        body: body, header: 1, entry: 2, predecessors: [1: [3], 2: [1], 3: [2]]))
    // The function starts at the header.
    #expect(ValueTracer.isEnteredOnlyAtHeader(
        body: body, header: 1, entry: 1, predecessors: [1: [3], 2: [1], 3: [2]]))
}
