import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 206 (F10-d). A throwing Swift method exported to Objective-C
/// (exportedthrows.swift): the @objc thunk stores the bridged NSError
/// through its `NSError **` on the failure edge only, and only when the
/// pointer is not null, then returns the failure sentinel.
private func exportedThunkLines(_ image: String, _ selector: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasSuffix("EXWorker \(selector)]") })
    return function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

/// -O: the store through the error parameter is the bridged error, on
/// the failure edge, under the null test; the BOOL thunk returns YES
/// unless it failed.
@Test(arguments: ["work:error:", "check:error:"])
func anExportedThrowingThunkStoresItsErrorOnTheFailureEdgeIfPresent(selector: String) async throws {
    guard let lines = try await exportedThunkLines("libExportedThrows.O.dylib", selector) else { return }
    let thrown = try #require(lines.firstIndex { $0.hasPrefix("swift_willThrow(") }, "\(lines)")
    let bridge = try #require(lines.firstIndex { $0.hasPrefix("let r1 = Foundation._convertErrorToNSError(r0)") }, "\(lines)")
    let store = try #require(lines.firstIndex(of: "mem64[arg1] = r1"), "\(lines)")
    #expect(thrown < bridge && bridge < store, "\(lines)")
    // One store, and it sits in the else arm of the pointer's null test.
    #expect(lines.filter { $0.hasPrefix("mem64[arg1]") }.count == 1, "\(lines)")
    let nullTest = try #require(lines[thrown...].firstIndex(of: "if (arg1 == 0) {"), "\(lines)")
    let otherwise = try #require(lines[nullTest...].firstIndex(of: "} else {"), "\(lines)")
    #expect(nullTest < otherwise && otherwise < bridge, "\(lines)")
    // The native error register is not the foreign result.
    #expect(!lines.contains { $0.hasPrefix("return r0") || $0.hasPrefix("return r1") || $0.hasPrefix("throw") }, "\(lines)")
    #expect(lines.last == "}" && lines.dropLast().last == (selector == "check:error:" ? "return !arg0" : "return ?"), "\(lines)")
}

/// -Onone: the thunk writes through `AutoreleasingUnsafeMutablePointer
/// .pointee.setter`, whose operands are not proved. Nothing is claimed
/// about the slot or the result.
@Test(arguments: ["work:error:", "check:error:"])
func anUnoptimizedExportedThrowingThunkDeclinesIfPresent(selector: String) async throws {
    guard let lines = try await exportedThunkLines("libExportedThrows.dylib", selector) else { return }
    #expect(lines.contains("if (error != nil) {"), "\(lines)")
    #expect(lines.contains("Foundation._convertErrorToNSError(error)"), "\(lines)")
    #expect(lines.contains("Swift.AutoreleasingUnsafeMutablePointer.pointee.setter(self: ?, ?)"), "\(lines)")
    // The converted error is stored where the setter is told to read
    // it. It was reloaded from a spill under `swift_errorRelease`, so its
    // register names nothing (ResultRegisterNameTests).
    #expect(lines.filter { $0.hasPrefix("mem64[") } == ["mem64[local_38] = ?"], "\(lines)")
    #expect(lines.dropLast().last == "return ?", "\(lines)")
}
