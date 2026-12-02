import Foundation
import Testing
@testable import SwiftDecompilerCore

private let images = [
    "Fixtures/Sample/libAwaitedIndirectBuffer.dylib",
    "Fixtures/Sample/libAwaitedIndirectBuffer.opt.dylib",
    "Fixtures/Sample/libAwaitedIndirectBuffer.size.dylib",
]

@Test(arguments: images)
func theIndirectAwaitRemainsUnboundWithoutStorageProofIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    for name in ["readWideSecond", "catchWide", "closureWide", "genericWide", "otherWide"] {
        let parts = functions.filter { $0.displayName.contains("AwaitedIndirectBuffer.\(name)") }
        try #require(parts.contains { $0.asyncFunclet?.isEntry == true }, "\(path) \(name)")
        for part in parts {
            for body in [part.renderStructured(), part.renderPseudo()] {
                #expect(!body.contains("let awaited1 = await"), "\(path) \(name):\n\(body)")
                #expect(!body.contains("awaited1."), "\(path) \(name):\n\(body)")
            }
        }
    }
}
