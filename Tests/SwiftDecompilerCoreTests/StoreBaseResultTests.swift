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

private func structuredLines(_ path: String, function prefix: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) })
    return function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
}

/// A store through an allocation nothing else bound said `mem64[? +
/// 0x38] = …` once another call's statement sat between them. The
/// runtime returns the allocation in x0, so the call is bound and the
/// store names it.
@Test func aStoreThroughAnAllocationBindsItIfPresent() async throws {
    guard let lines = try await structuredLines(
        "Fixtures/Sample/typed-error-inactive-Osize-oracle", function: "static WrappedClientV2.Main.main()")
    else { return }
    #expect(lines.contains("let r1 = swift_allocObject(type metadata for Swift._ContiguousArrayStorage<Any>, 256, 7)"))
    #expect(lines.contains("mem64[r1 + 0x38] = type metadata for Swift.String; mem64[r1 + 0x40] = x22"))
    #expect(!lines.contains { $0.hasPrefix("mem64[? + 0x38]") })
}

/// A Swift callee whose signature returns one word in x0 is bound the
/// same way: `F6.makeWatched(arg0)` then `mem64[x21 + 0x10] = …`.
@Test func aStoreThroughASwiftCalleesWordResultBindsItIfPresent() async throws {
    guard let lines = try await structuredLines("Fixtures/Sample/libF6Classes.O.dylib", function: "F6.observers(")
    else { return }
    #expect(lines.contains("let r0 = F6.makeWatched(arg0)"))
    #expect(lines.contains("mem64[r0 + 0x10] = x20; mem64[r0 + 0x18] = arg2"))
}

/// A global's addressor returns its address.
@Test func aStoreThroughAnAddressorBindsItIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncIsolation.Onone.concurrent.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("    let r0 = AsyncIsolation.effectCount.unsafeMutableAddressor()\n    mem64[r0] = 0\n"))
    // Where nothing is stored through it the call stays bare.
    #expect(text.contains("    AsyncIsolation.effectCount.unsafeMutableAddressor()\n    return ?\n"))
}

/// A callee nothing proves returns a pointer stays a bare call, and the
/// store keeps the register: `complete_frame_return_self` has no
/// signature. Its body is `mov x0, x20; ret`: it reads the x20 it is
/// entered with, so its list is left open.
@Test func aStoreThroughAnUnprovenCalleesResultStaysARegisterIfPresent() async throws {
    guard let lines = try await structuredLines(
        "Fixtures/Sample/libCallerFrameAlias.dylib", function: "FrameSelf.Cell.cachedAlias()")
    else { return }
    #expect(lines.contains("complete_frame_return_self(…)"))
    #expect(lines.contains("mem64[x0] = 99"))
}

/// Where a join chose between two results the store's address is neither
/// one: `mem64[((c) ? r0 : r1) + 0x20]` named r1 outside the branch that
/// bound it. Neither is bound for that store.
@Test func aStoreThroughAJoinOfResultsBindsNeitherIfPresent() async throws {
    guard let lines = try await structuredLines(
        "Fixtures/Sample/libF6Classes.O.dylib", function: "F6.make(Swift.Int, Swift.Int, Swift.Int)")
    else { return }
    #expect(lines.contains("swift_allocObject(type metadata accessor for F6.Mid(), 40, 7)"))
    #expect(lines.contains("mem64[x0 + 0x20] = ((arg1 + (arg1 << 1)) + arg2)"))
}

/// An async callee's context is allocated by `swift_task_alloc`, whose
/// header stores are hidden: binding it printed `let r0 =
/// swift_task_alloc(?)` with nothing reading the name.
@Test func aTaskAllocationIsNotBoundIfPresent() async throws {
    let path = "Fixtures/Sample/async-isolation-Onone-concurrent-oracle"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(!text.contains("swift_task_alloc("))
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
    // The coroutine frame is bound now, and its field store names it.
    #expect(text.contains("    mem64[r0 + 0x48] = self.v"))
    #expect(!text.contains("mem64[? + 0x48] = self.v"))
}

/// An unbound result in x0 with another call above it is `?`: the
/// register would read as that call's result.
@Test func anUnboundResultBesideAnotherCallIsDeclinedIfPresent() async throws {
    guard let lines = try await structuredLines(
        "Fixtures/Sample/libKeyPathOps.dylib",
        function: "key path getter for KeyPathOps.Root.subscript(Swift.Int) -> Swift.Int")
    else { return }
    #expect(lines.contains("mem64[&result] = ?"))
    #expect(!lines.contains("mem64[&result] = x0"))
}

/// In a register no call returns in, the unbound result keeps the
/// register's name under any call: `mem64[0x8000 + 0x160] = x19`.
@Test func anUnboundResultInACalleeSavedRegisterIsNamedIfPresent() async throws {
    guard let lines = try await structuredLines(
        "Fixtures/Sample/libAsyncGA.opt.dylib", function: "one-time initialization function for shared")
    else { return }
    #expect(lines.contains("mem64[0x8000 + 0x160] = x19"))
}
