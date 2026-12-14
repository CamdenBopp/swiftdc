import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 207 (C09-c). A distributed actor method's local implementation
/// and its distributed thunk are two code entries (distributedlocal.swift)
/// and each call names the one it reaches: a caller isolated to the actor
/// the implementation, a caller outside the thunk, and the thunk the
/// implementation on its local path and `remoteCall` on its remote one.
private func structuredBodies(_ image: String) async throws -> [(name: String, lines: [String])]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return functions.map { function in
        (function.displayName, function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }
}

@Test(arguments: ["libDistributedLocal.dylib", "libDistributedLocal.O.dylib"])
func aDistributedMethodsCallersNameTheEntryTheyReachIfPresent(image: String) async throws {
    guard let bodies = try await structuredBodies(image) else { return }
    let local = "DistributedLocal.Greeter.greet(Swift.Int) -> Swift.Int"
    let thunk = "distributed thunk DistributedLocal.Greeter.greet(Swift.Int) async throws -> Swift.Int"
    // Both entries exist, apart.
    #expect(bodies.contains { $0.name == local } && bodies.contains { $0.name == thunk })

    // Isolated to the actor: the implementation, twice, with its receiver.
    let twice = try #require(bodies.first { $0.name.hasPrefix("DistributedLocal.Greeter.twice(") }).lines
    #expect(twice.contains("let r0 = DistributedLocal.Greeter.greet(self: self, arg0)"), "\(twice)")
    #expect(twice.contains("let r1 = DistributedLocal.Greeter.greet(self: self, (arg0 + 1))"), "\(twice)")
    #expect(twice.contains("return (r0 + r1)"), "\(twice)")
    #expect(!twice.contains { $0.contains("distributed thunk") }, "\(twice)")

    // Outside the actor: the thunk, never the implementation.
    let outside = bodies.filter { $0.name.contains("DistributedLocal.callGreet(") }.flatMap(\.lines)
    #expect(outside.contains { $0.hasPrefix("await distributed thunk DistributedLocal.Greeter.greet(") }, "\(outside)")
    #expect(!outside.contains { $0.contains("DistributedLocal.Greeter.greet(self:") || $0.hasPrefix("DistributedLocal.Greeter.greet(") }, "\(outside)")

    // The thunk: the remote test, then one path to each.
    let inside = bodies.filter { $0.name.hasSuffix(thunk) }.flatMap(\.lines)
    #expect(inside.contains { $0.contains("swift_distributed_actor_is_remote(") }, "\(inside)")
    #expect(inside.contains { $0.hasPrefix("DistributedLocal.Greeter.greet(") }, "\(inside)")
    #expect(inside.contains { $0.hasPrefix("await Distributed.LocalTestingDistributedActorSystem.remoteCall<") }, "\(inside)")
    #expect(inside.contains { $0.hasPrefix("Distributed.RemoteCallTarget.init(") && $0.contains("\"$s16DistributedLocal7GreeterC5greetyS2iYaKFTE\"") }, "\(inside)")

    // The implementation's own effect: it returns n + 7.
    let body = try #require(bodies.first { $0.name == local }).lines
    #expect(body.contains("return (arg0 + 7)"), "\(body)")
}
