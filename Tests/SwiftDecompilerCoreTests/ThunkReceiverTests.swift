import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A dispatch thunk is entered with `self` in x20, and a caller that set
/// x20 before an earlier call does not set it again. Only an x20 written
/// for the call itself was read, so `sink(n); x.hashValue` rendered
/// `hashValue.getter()`, a getter with no receiver. thunkreceiver.swift
/// states each body's behaviour.
private let images = ["libThunkReceiver.dylib", "libThunkReceiver.opt.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("ThunkReceiver.") {
        let name = function.displayName.dropFirst("ThunkReceiver.".count).prefix { $0 != "(" && $0 != "<" }
        bodies[String(name)] = [function.renderStructured(), function.renderPseudo()]
    }
    return bodies
}

@Test(arguments: images)
func aDispatchThunkKeepsTheReceiverSetBeforeAnEarlierCallIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let getter = "dispatch thunk of Swift.Hashable.hashValue.getter"
    for body in try #require(bodies["after"]) {
        #expect(body.contains("\(getter)(self: arg0) + r0)"), "\(image):\n\(body)")
    }
    for body in try #require(bodies["twice"]) {
        #expect(body.components(separatedBy: "\(getter)(self: arg0)").count == 3, "\(image):\n\(body)")
    }
    for body in try #require(bodies["both"]) {
        #expect(body.contains("\(getter)(self: arg0)") && body.contains("\(getter)(self: arg1)"), "\(image):\n\(body)")
    }
    // A static requirement's x20 is the Self metatype, for both calls.
    for body in try #require(bodies["differ"]) {
        #expect(body.components(separatedBy: "== infix(self: type metadata for A, ").count == 3, "\(image):\n\(body)")
    }
    // No body renders a thunk call without a receiver.
    for (name, renders) in bodies {
        for body in renders {
            #expect(!body.contains("getter()") && !body.contains("makeIterator()") && !body.contains("next()"),
                    "\(image) \(name):\n\(body)")
        }
    }
}

/// A receiver that is no named value is still a receiver: the call
/// shows the slot, unknown, never a call that takes none.
@Test(arguments: images)
func aDispatchThunkWithAnUnnamedReceiverShowsTheSlotIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["count"]) {
        #expect(body.contains("dispatch thunk of Swift.Sequence.makeIterator(self: "), "\(image):\n\(body)")
        #expect(body.contains("dispatch thunk of Swift.IteratorProtocol.next(self: "), "\(image):\n\(body)")
    }
    // A function that is no thunk keeps the rule it had: sink takes none.
    for body in try #require(bodies["after"]) {
        #expect(body.contains("ThunkReceiver.sink(arg1)") || body.contains("ThunkReceiver.sink("), "\(image):\n\(body)")
        #expect(!body.contains("sink(self:"), "\(image):\n\(body)")
    }
}

/// The rule is a dispatch thunk's alone. Any other callee keeps the
/// freshness rule: a one-word struct's getter takes `self` in x0, and an
/// x20 left over from an earlier call is the caller's own.
@Test func aCalleeThatIsNoThunkTakesNoStaleReceiverIfPresent() async throws {
    // `_main` reads `ABIOneWord.a.getter(abiMakeOne(10))` after other calls.
    let path = "Fixtures/Sample/abi-source-resilient-oracle"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "main")
    }
    let renders = functions.map { $0.renderStructured() }
    #expect(renders.contains { $0.contains("ABIOneWord.a.getter(") })
    #expect(!renders.contains { $0.contains("ABIOneWord.a.getter(self: ") })
}
