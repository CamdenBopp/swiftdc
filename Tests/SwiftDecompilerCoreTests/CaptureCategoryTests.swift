import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C06-a, a guard. A closure specialization's clause prints a capture
/// by address with the type of the value it points at, so the rebuilt
/// signature calls the address an Int. capturecategory.swift states the
/// true behaviour. Nothing printed wrong at 8e4f401: these hold the renders
/// that keep the address an address.
private func functions(_ image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
}

private let images = ["libCaptureCategory.dylib", "libCaptureCategory.osize.dylib"]

@Test(arguments: images)
func aCaptureByAddressIsNotPassedAsTheValueItPointsAtIfPresent(image: String) async throws {
    guard let functions = try await functions(image) else { return }
    let caller = try #require(functions.first { $0.displayName.hasPrefix("CaptureCategory.byAddress(") })
    for text in [caller.renderStructured(), caller.renderPseudo()] {
        // The second argument is the local's address, not `k`.
        #expect(text.contains("CaptureCategory.run(arg1, local_"), Comment(rawValue: text))
        #expect(!text.contains("CaptureCategory.run(arg1, arg0)"), Comment(rawValue: text))
        // The callee wrote the local: what is read back is not `k`.
        #expect(text.contains("    return ?\n"), Comment(rawValue: text))
        #expect(!text.contains("arg0 ^"), Comment(rawValue: text))
        #expect(!text.contains("^ arg0"), Comment(rawValue: text))
    }
}

@Test(arguments: images)
func aSpecializationKeepsItsStoreThroughACapturedAddressIfPresent(image: String) async throws {
    guard let functions = try await functions(image) else { return }
    let body = try #require(functions.first {
        $0.displayName.contains("Closure Propagated") && $0.displayName.contains("byAddress")
    })
    for text in [body.renderStructured(), body.renderPseudo()] {
        #expect(text.contains("mem64[arg1] = "), Comment(rawValue: text))
        // The address is never compared or returned as an integer.
        #expect(!text.contains("arg1 <"), Comment(rawValue: text))
        #expect(!text.contains("return arg1"), Comment(rawValue: text))
    }
}

/// The control: a capture by value is the value, and is placed.
@Test(arguments: images)
func aCaptureByValueIsPassedAsItsValueIfPresent(image: String) async throws {
    guard let functions = try await functions(image) else { return }
    let caller = try #require(functions.first { $0.displayName.hasPrefix("CaptureCategory.byValue(") })
    for text in [caller.renderStructured(), caller.renderPseudo()] {
        #expect(text.contains("CaptureCategory.run(arg1, arg0)"), Comment(rawValue: text))
    }
}
