import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A callee's body proves a floor on its arguments; a register it may read
/// through an opaque call, or a floating-point one, is a possible further
/// argument. The forwarder of a reabstraction thunk read `TR(?, ?, ?)`,
/// though the thunk passes x0 and d0 on through `blr x1` (blockthunk.swift;
/// found by the sprint #193 agent). The list now ends in `…`.
@Test func aBodyFloorWithAPossibleFurtherReadEndsInAnUnknownTailIfPresent() async throws {
    let path = "Fixtures/Sample/libBlockThunk.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let forwarders = functions.filter { $0.displayName.hasPrefix("partial apply forwarder for reabstraction thunk helper") }
    try #require(!forwarders.isEmpty)
    for forwarder in forwarders {
        let text = forwarder.renderStructured()
        #expect(text.contains("(?, ?, ?, …)\n"), "\(text)")
        #expect(!text.contains("(?, ?, ?)\n"), "\(text)")
    }
}
