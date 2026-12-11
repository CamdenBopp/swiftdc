import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 211 (O08-a). A caller ends a legacy `_modify` access by calling
/// the continuation the ramp returned, with the ramp's frame buffer and a
/// false abort flag (cororesume.swift). That `blr` rendered
/// `indirect_call(?, recovered_args: [local_40, 0, …])`.
private func coroResumeBodies(_ image: String) async throws -> [String: [String]]? {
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

private let valueResume = "resume CoroResume.Cell.value.modify(abort: false)"

@Test(arguments: ["libCoroResume.dylib", "libCoroResume.O.dylib"])
func aCallerResumesItsModifyAccessIfPresent(image: String) async throws {
    guard let bodies = try await coroResumeBodies(image) else { return }
    let bump = try #require(bodies["CoroResume.bump(inout CoroResume.Cell) -> ()"])
    #expect(bump.filter { $0 == valueResume }.count == 1, "\(bump)")
    #expect(!bump.contains { $0.contains("indirect_call") }, "\(bump)")
    // The ramp call comes first, the resume after it and before `log(3)`.
    let ramp = try #require(bump.firstIndex { $0.hasPrefix("CoroResume.Cell.value.modify(") })
    let resume = try #require(bump.firstIndex(of: valueResume))
    let after = try #require(bump.firstIndex(of: "CoroResume.log(3)"))
    #expect(ramp < resume && resume < after, "\(bump)")
    // No line and no callee is the note itself.
    #expect(!bodies.values.contains { $0.contains { $0.contains("resume=") } })
}

/// Only the normal completion is named: the arm that passes a true abort
/// flag stays an unresolved call.
@Test(arguments: ["libCoroResume.dylib", "libCoroResume.O.dylib"])
func aThrowingCallerNamesOnlyItsNormalResumeIfPresent(image: String) async throws {
    guard let bodies = try await coroResumeBodies(image) else { return }
    let body = try #require(bodies["CoroResume.bumpThrowing(inout CoroResume.Cell) throws -> ()"])
    #expect(body.filter { $0 == valueResume }.count == 1, "\(body)")
    #expect(body.filter { $0.contains("indirect_call(?, recovered_args: [") && $0.contains(", 1, …])") }.count == 1, "\(body)")
}

/// Two accesses held at once end innermost first, each by its own
/// continuation and buffer.
@Test func nestedAccessesResumeInnermostFirstIfPresent() async throws {
    guard let bodies = try await coroResumeBodies("libCoroResume.dylib") else { return }
    let body = try #require(bodies["CoroResume.bumpTwo(inout CoroResume.Cell, inout CoroResume.Cell) -> ()"])
    let resumes = body.filter { $0.hasPrefix("resume ") }
    #expect(resumes == ["resume CoroResume.Cell.other.modify(abort: false)", valueResume], "\(body)")
}

/// No resume is named for another buffer, an unknown abort flag, a
/// getter's result, an authenticated call, a buffer nothing proves or
/// the result of a `.resume.0` continuation (cororesumefake.s).
@Test(arguments: ["libCoroResume.dylib", "libCoroResume.O.dylib"],
      ["_stale_frame", "_unknown_flag", "_getter_result", "_signed_resume", "_unknown_frame", "_funclet_result"])
func aCallThatIsNoResumeStaysUnresolvedIfPresent(image: String, name: String) async throws {
    guard let bodies = try await coroResumeBodies(image) else { return }
    let body = try #require(bodies[name], "\(bodies.keys.sorted())")
    #expect(!body.contains { $0.hasPrefix("resume ") }, "\(body)")
    #expect(body.contains { $0.contains("indirect_call(") }, "\(body)")
}
