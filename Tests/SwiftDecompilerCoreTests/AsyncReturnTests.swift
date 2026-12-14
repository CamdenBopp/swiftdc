import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint A05-a. An async function with no suspension point returns
/// through its context's ResumeParent with its result in x0:
/// `ldr x1, [x22, #8]; mov w0, #17; br x1`. The return and the 17 were
/// both proven, and it still rendered `return ?`: a branch meant for a
/// payload enum's byte pattern took every constant x0, named nothing, and
/// ended the chain before the async return was reached.
/// asyncreturn.swift states each function's true result.
private let images = ["libAsyncReturn.dylib", "libAsyncReturn.opt.dylib", "libAsyncReturn.size.dylib"]

private func body(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("AsyncReturn.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") }.joined(separator: "\n")
}

@Test(arguments: images)
func aSuspensionFreeAsyncFunctionReturnsItsConstantIfPresent(image: String) async throws {
    guard let constant = try await body("constant", in: image) else { return }
    #expect(constant == "return 17")
    #expect(try await body("yes", in: image) == "return true")
    // The float bank, which already worked.
    #expect(try await body("half", in: image) == "return (arg0 * 0.5)")
}

/// What is still not claimed: a result built from an unseeded formal, two
/// words, and a payload enum whose bytes name no case.
@Test(arguments: images)
func anAsyncResultThatIsNotOneProvenRegisterStaysUnknownIfPresent(image: String) async throws {
    guard let plus = try await body("plusOne", in: image) else { return }
    #expect(plus == "return ?")
    for name in ["name", "marked", "markedLater"] {
        let text = try #require(try await body(name, in: image))
        #expect(!text.contains("return 7") && !text.contains("return 0x") && !text.contains("return 1"), "\(name): \(text)")
    }
}
