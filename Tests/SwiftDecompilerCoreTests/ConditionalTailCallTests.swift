import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A conditional branch to another function is a tail call on the path it
/// is taken on (condtail.s). `cmp x0, #10; b.gt ct_high; b ct_low` read
/// `ct_low(arg0)` alone in both views: a call that runs unconditionally,
/// where the listing says `x > 10 ? ct_high(…) : ct_low(…)`.

private func views(_ name: String) async throws -> [[String]]? {
    let path = "Fixtures/Sample/libCondTail.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name || $0.displayName.hasPrefix(name + "(") }, "\(name)")
    return [function.renderStructured(), function.renderPseudo()].map {
        $0.components(separatedBy: "\n").dropFirst().dropLast().map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

@Test func aConditionalBranchToAnotherFunctionIsACallOnItsPathIfPresent() async throws {
    guard let pick = try await views("_ct_pick") else { return }
    for body in pick {
        #expect(body == ["if (arg0 > 10) {", "ct_high(…)", "return // x0 = ?", "}", "ct_low(arg0)", "return // x0 = ?"], "\(body)")
    }
    // `cbz` carries no baked condition: the call is still there, its
    // condition unknown.
    for body in try #require(try await views("_ct_zero")) {
        #expect(body == ["if (?) {", "ct_high(…)", "return // x0 = ?", "}", "ct_low(arg0)", "return // x0 = ?"], "\(body)")
    }
    // Under a signature that returns a value, each path's result is the
    // callee's, which nothing proves: `return ?`.
    for body in try #require(try await views("CondTail.pick")) {
        #expect(body == ["if (arg0 > 10) {", "ct_high(…)", "return ?", "}", "ct_low(arg0)", "return ?"], "\(body)")
    }
}

/// A target with no name is a jump out of the function, not a call of
/// whatever note the branch carries.
@Test func aConditionalBranchToAnUnnamedAddressIsAJumpIfPresent() async throws {
    guard let into = try await views("_ct_into") else { return }
    for body in into {
        #expect(body == ["if (arg0 > 10) {", "goto 0x294", "}", "ct_low(arg0)", "return // x0 = ?"], "\(body)")
    }
}

/// A named target inside the function is no call out: a branch back to the
/// function's own entry is its loop, and a local branch an ordinary `if`.
@Test func aConditionalBranchInsideTheFunctionIsNoCallIfPresent() async throws {
    guard let again = try await views("_ct_again") else { return }
    #expect(again[0] == ["// carried between passes, updates not shown: x0", "do {", "} while (x0 != 0)",
                         "return // x0 = ?"], "\(again[0])")
    #expect(again[1] == ["return // x0 = ?"], "\(again[1])")
    let local = try #require(try await views("_ct_local"))
    #expect(local[0] == ["if (arg0 > 10) {", "return // x0 = 9", "} else {", "return // x0 = 7", "}"], "\(local[0])")
    #expect(local[1] == ["return // x0 = 7", "return // x0 = 9"], "\(local[1])")
}
