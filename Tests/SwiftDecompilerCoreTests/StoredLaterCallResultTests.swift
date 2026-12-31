import Foundation
import Testing
@testable import SwiftDecompilerCore

/// weakloadstore.m, -O0: `bl objc_loadWeakRetained; str x0, [sp, #0x18];
/// ldr x0, [sp, #0x18]; bl objc_msgSend$poke`. The store is of the call's
/// result, and the call is spelled inside the send below it. A raw `x0`
/// there named nothing above the store, and at entry x0 is the block.
@Test func aStoreOfAResultSpelledBelowItNamesNoRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libWeakLoadStore.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    // The whole-file path names the block's invoke `sub_…`: found by its send.
    let renders = functions.map { $0.renderStructured() }
    let render = try #require(renders.first(where: { $0.contains("[objc_loadWeakRetained(") }),
                              "\(renders.map { $0.prefix(60) })")
    let body = render.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(body.contains("mem64[local_28] = ?"), "\(body)")
    #expect(!body.contains { $0.hasPrefix("mem64[local_28] = x") }, "\(body)")
    #expect(body.contains("[objc_loadWeakRetained((arg0 + 32)) poke]"), "\(body)")
}
