import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A back-deployment thunk is emitted with its function's type, so a call
/// to it takes that function's arguments. Its name declined the signature
/// layout, the call fell to position, and `useTick(_ a:, _ b:)` read
/// `back deployment thunk for BackDeployLib.tick(arg0, arg1)` for a
/// function that takes nothing (sprint #166, `backdeploy.swift`, -Onone).
@Test func aBackDeploymentThunkTakesItsFunctionsArgumentsIfPresent() async throws {
    let path = "Fixtures/Sample/libBackDeploy.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("BackDeploy.\(name)(") }, Comment(rawValue: name)).renderStructured()
    }
    let tick = try render("useTick")
    #expect(tick.contains("back deployment thunk for BackDeployLib.tick() +"), "\(tick)")
    let bump = try render("useBump")
    #expect(bump.contains("back deployment thunk for BackDeployLib.bump(arg0) +"), "\(bump)")
    #expect(Disassembler.backDeployedEntity("back deployment fallback for M.f(Swift.Int) -> Swift.Int")
        == "M.f(Swift.Int) -> Swift.Int")
    #expect(Disassembler.backDeployedEntity("M.f(Swift.Int) -> Swift.Int") == nil)
}
