import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 213 (O08-c). A caller completes a `yielding mutate` access by
/// calling the continuation its ramp returned with the ramp's frame and
/// the allocator still in x23, and no abort flag (corofinish.swift). A
/// throwing caller does so on both arms.
private func coroFinishBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

private let completion = "resume CoroFinish.Cell.value.yielding_mutate()"

@Test(arguments: ["libCoroFinish.dylib", "libCoroFinish.O.dylib"])
func aCallerCompletesItsYieldingAccessIfPresent(image: String) async throws {
    guard let bodies = try await coroFinishBodies(image) else { return }
    let bump = try #require(bodies["CoroFinish.bump(inout CoroFinish.Cell) -> ()"])
    #expect(bump.filter { $0 == completion }.count == 1, "\(bump)")
    #expect(!bump.contains { $0.contains("indirect_call") || $0.contains("abort:") }, "\(bump)")
    let resume = try #require(bump.firstIndex(of: completion))
    let after = try #require(bump.firstIndex(of: "CoroFinish.log(3)"))
    #expect(resume < after, "\(bump)")
}

/// Both arms of the error test complete the access; neither carries an
/// abort flag, and only the returning arm goes on to `log(3)`.
@Test(arguments: ["libCoroFinish.dylib", "libCoroFinish.O.dylib"])
func aThrowingCallerCompletesItsYieldingAccessOnBothArmsIfPresent(image: String) async throws {
    guard let bodies = try await coroFinishBodies(image) else { return }
    let body = try #require(bodies["CoroFinish.bumpThrowing(inout CoroFinish.Cell) throws -> ()"])
    #expect(body.filter { $0 == completion }.count == 2, "\(body)")
    #expect(!body.contains { $0.contains("indirect_call") || $0.contains("abort:") }, "\(body)")
    let text = body.joined(separator: "\n")
    #expect(text.contains("\(completion)\nCoroFinish.log(3)"), "\(body)")
    #expect(body.filter { $0 == "CoroFinish.log(3)" }.count == 1, "\(body)")
}

/// Nothing is named for another frame, an allocator that is unknown or
/// changed, a legacy ramp completed with no flag, or a yielding ramp
/// completed the legacy way (corofinishfake.s).
@Test(arguments: ["libCoroFinish.dylib", "libCoroFinish.O.dylib"],
      ["_other_frame", "_no_allocator", "_changed_allocator", "_legacy_no_flag", "_yielding_with_flag"])
func aCallThatIsNoCompletionStaysUnresolvedIfPresent(image: String, name: String) async throws {
    guard let bodies = try await coroFinishBodies(image) else { return }
    let body = try #require(bodies[name], "\(bodies.keys.sorted())")
    #expect(!body.contains { $0.hasPrefix("resume ") }, "\(body)")
    #expect(body.contains { $0.contains("indirect_call(") }, "\(body)")
}
