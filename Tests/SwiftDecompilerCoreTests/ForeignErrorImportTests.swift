import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 204 (F10-c), decline only. An Objective-C method imported as
/// throwing (foreignerror.swift) takes the address of a zeroed stack slot
/// as its error parameter; the caller tests the method's own result and,
/// on failure, bridges what the method stored in the slot. Nothing proves
/// what the callee wrote through the pointer, so the bridged value is
/// `?`, and the failure edge is never rendered as a value return.
private func foreignErrorLines(_ image: String, _ name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("ForeignError.\(name)(") })
    return function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

@Test(arguments: ["libForeignError.dylib", "libForeignError.O.dylib"], ["callPerform", "callProduce"])
func anImportedThrowingSendDeclinesItsErrorSlotIfPresent(image: String, name: String) async throws {
    guard let lines = try await foreignErrorLines(image, name) else { return }
    let selector = name == "callPerform" ? "perform" : "produce"
    // The send passes a stack slot's address as the error parameter.
    let send = try #require(lines.first { $0.contains("[arg0 \(selector):arg1 error:") }, "\(lines)")
    #expect(send.range(of: #"error:local_[0-9a-f]+\]$"#, options: .regularExpression) != nil, "\(send)")
    // What it stored there is not proved: the bridged error is `?`, never
    // the send's own result or the slot's address.
    let bridge = try #require(lines.first { $0.contains("_convertNSErrorToError(") }, "\(lines)")
    #expect(bridge.hasSuffix("Foundation._convertNSErrorToError(?)"), "\(bridge)")
    // The bridged error is what is thrown.
    let bound = try #require(bridge.split(separator: " ").dropFirst().first.map(String.init))
    #expect(lines.contains("swift_willThrow(\(bound))"), "\(lines)")
    // No path returns a value it did not prove: the exits are a throw of
    // the bridged error or the unresolved exit.
    #expect(!lines.contains { $0.hasPrefix("return") }, "\(lines)")
    #expect(lines.contains(DisassembledFunction.unresolvedSwiftExitStatement), "\(lines)")
    #expect(!lines.contains { $0.hasPrefix("throw ") && $0 != "throw \(bound)" }, "\(lines)")
}

/// An `NSError **` that is data (`NS_SWIFT_NOTHROW`): no bridge, no
/// throw, and the method's result is the function's.
@Test(arguments: ["libForeignError.dylib", "libForeignError.O.dylib"])
func anNSErrorDataParameterIsNoErrorConventionIfPresent(image: String) async throws {
    guard let lines = try await foreignErrorLines(image, "callInspect") else { return }
    #expect(lines.contains { $0.hasPrefix("let r0 = [arg0 inspect:local_") }, "\(lines)")
    #expect(!lines.contains { $0.contains("_convertNSErrorToError") || $0.contains("swift_willThrow") || $0.hasPrefix("throw") }, "\(lines)")
    #expect(lines.contains { $0 == "return r0" || $0 == "return (r0 & 0xffffffff)" }, "\(lines)")
}
