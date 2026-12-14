import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call whose result feeds only a branch condition is inlined into the
/// condition and dropped from the body. When the condition then declines
/// (`adds x8, x0, x19; b.vs`, an overflow test, renders `?`), the call was
/// shown nowhere: frames2.c's `big_args` under -fsanitize=undefined lost
/// `use(a)`. condconsume.s reduces it.
@Test func aCallInADeclinedConditionStillRendersIfPresent() async throws {
    let path = "Fixtures/Sample/libCondConsume.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.symbol == "_cc_overflow" })
    let lines = function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
    let call = try #require(lines.firstIndex { $0.hasPrefix("cc_use(") }, "\(lines)")
    let test = try #require(lines.firstIndex { $0 == "if (?) {" }, "\(lines)")
    #expect(call < test)
}
