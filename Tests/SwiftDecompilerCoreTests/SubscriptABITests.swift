import Foundation
import Testing
@testable import SwiftDecompilerCore

private func subscriptAccessors(_ path: String) async throws -> [String: String] {
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    var views: [String: String] = [:]
    for function in functions where function.displayName.contains(".subscript.") {
        views[function.displayName] = function.renderStructured()
    }
    return views
}

/// A subscript setter is `(newValue, indices…) -> ()` with self's address
/// in x20, whatever its printed `(Swift.Int) -> Swift.Int` says. Read as
/// its printed type it returned the value it stored, `self.a = arg0;
/// return self.a` after `str x0, [x20]; ret` (subscriptabi.swift, -O).
@Test func aSubscriptSetterReturnsNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libSubscriptABI.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let views = try await subscriptAccessors(path)
    for name in ["SubscriptABI.Pair.subscript.setter : (Swift.Int) -> Swift.Int",
                 "SubscriptABI.Store.subscript.setter : (Swift.Int) -> Swift.Int"] {
        let text = try #require(views[name], "\(name)")
        #expect(!text.contains("return "), Comment(rawValue: text))
        #expect(!text.contains("return ?"), Comment(rawValue: text))
    }
    let pair = try #require(views["SubscriptABI.Pair.subscript.setter : (Swift.Int) -> Swift.Int"])
    #expect(pair.contains("self.a = arg0") && pair.contains("self.b = arg0"), Comment(rawValue: pair))
}

/// A modify coroutine's x0 is its frame buffer, not the first index.
@Test func aSubscriptModifyBufferIsNoArgumentIfPresent() async throws {
    let path = "Fixtures/Sample/libSubscriptABI.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let views = try await subscriptAccessors(path)
    let text = try #require(views["SubscriptABI.Pair.subscript.modify : (Swift.Int) -> Swift.Int"])
    #expect(!text.contains("arg0"), Comment(rawValue: text))
}
