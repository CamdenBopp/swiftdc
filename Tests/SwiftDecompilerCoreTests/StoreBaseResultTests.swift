import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A store through a call's result named the register even where the
/// result was bound: `let r0 = F6.makeWidths(0, 0, 0)` then `mem8[x20 +
/// 0x10] = …`, x20 being `mov x20, x0` after the call. A bound result has
/// a name, and the name is no second call.
@Test func aStoreThroughABoundCallResultNamesItIfPresent() async throws {
    let path = "Fixtures/Sample/libF6Classes.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("F6.widthsWrite(") })
    let lines = function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(lines.contains("let r0 = F6.makeWidths(0, 0, 0)"))
    #expect(lines.contains("mem8[r0 + 0x10] = (((arg0 & 0xffffffff) + 1) & 255)"))
    #expect(lines.contains("mem64[r0 + 0x28] = (arg2 ^ arg0)"))
    // An unbound result keeps its register: spelled out it would read as
    // a second call.
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(!text.contains("mem64[swift_allocObject("))
}

/// An unbound result in a register no call returns in keeps the
/// register's name whatever call is above it: only x0...x7 name the call
/// above them.
@Test func anUnboundResultInAPreservedRegisterKeepsItsNameIfPresent() async throws {
    let path = "Fixtures/Sample/libF6Classes.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("    mem64[x21 + 0x48] = self.v"))
    #expect(!text.contains("mem64[? + 0x48] = self.v"))
}
