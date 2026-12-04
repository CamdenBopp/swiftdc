import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Call argument layouts that must come from the callee's ABI, never from the
/// registers the caller happened to leave (`layoutsound.swift`, -O).
private func layoutSoundStructured(_ prefix: String) async throws -> String? {
    let path = "Fixtures/Sample/libLayoutSound.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "no \(prefix)").renderStructured()
}

/// `_Concurrency` is built with module ABI name `Swift`, so its frozen
/// `Task` demangles as `Swift.Task` while the frozen table spells it
/// `_Concurrency.Task`. Missed there, `Task` read as resilient and the
/// caller's x20 became the `self` of a static member.
@Test func aConcurrencyFrozenTypeIsFrozenUnderItsSwiftNameIfPresent() async throws {
    #expect(Disassembler.sdkFrozenMutatingMembers("Swift.Task") != nil)
    #expect(Disassembler.sdkFrozenMutatingMembers("Swift.TaskPriority") == nil)
    guard let check = try await layoutSoundStructured("LayoutSound.checkThenAdd(") else { return }
    #expect(!check.contains("checkCancellation(self:"), Comment(rawValue: check))
    let priority = try #require(try await layoutSoundStructured("LayoutSound.priorityRaw("))
    #expect(!priority.contains("currentPriority.getter(self:"), Comment(rawValue: priority))
}
