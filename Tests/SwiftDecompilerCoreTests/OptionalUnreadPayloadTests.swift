import Foundation
import Testing
@testable import SwiftDecompilerCore

private let unreadPayloadImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libOptionalUnreadPayload.\($0).dylib" }

private func views(_ name: String, in path: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("OptionalUnreadPayload.\(name)") }, "no \(name)")
    return [function.renderStructured(), function.renderPseudo()]
}

/// optionalunreadpayload.swift at three levels. `present` tests the tag of
/// its `Int?` and never reads the payload, so at -O and -Osize its callers
/// write only the tag: `mov w1, #0; mov x2, x0; b present`. The payload
/// register held the caller's own formal or an earlier call's result, and
/// `present(77, 22)` read `present(r0, 22)`, `present(y, x)` read
/// `present(arg0, arg0)`. At -Onone the callee spills x0 and the caller
/// writes it.
@Test(arguments: unreadPayloadImages)
func anOptionalPayloadItsCalleeNeverReadsIsNotNamedIfPresent(path: String) async throws {
    let written = path.hasSuffix("Onone.dylib")
    let expected: [(String, String)] = [
        ("afterCall(", written ? "present(77, 22)" : "present(?, 22)"),
        ("fromFormal(", written ? "present(77, (arg0 + 1))" : "present(?, (arg0 + 1))"),
        ("passedOn(", written ? "present(arg1, arg0)" : "present(?, arg0)"),
    ]
    for (name, call) in expected {
        guard let views = try await views(name, in: path) else { return }
        for text in views { #expect(text.contains("OptionalUnreadPayload.\(call)"), Comment(rawValue: text)) }
    }
}

/// What stays named: `nil` needs only the tag, a callee that reads the
/// payload is passed it, and a narrow payload shares the tag's register,
/// which the callee does read.
@Test(arguments: unreadPayloadImages)
func aNilAndAReadOptionalPayloadStayNamedIfPresent(path: String) async throws {
    var expected = [("absent(", "present(nil, arg0)"), ("readPayload(", "payloadRead(77, arg0)")]
    if !path.hasSuffix("Onone.dylib") { expected.append(("narrow(", "present32(77, arg0)")) }
    for (name, call) in expected {
        guard let views = try await views(name, in: path) else { return }
        for text in views { #expect(text.contains("OptionalUnreadPayload.\(call)"), Comment(rawValue: text)) }
    }
}
