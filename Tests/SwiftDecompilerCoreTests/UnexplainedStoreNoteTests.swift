import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A store the pseudocode views show nothing for, and that no rule
/// explains hiding, is an omission. The function's text says how many it
/// has (decision 5 of docs/STABLE-1.0.md), so the omission is not silent.
/// The audit is the oracle: it counts the same stores from the probe
/// events of a streamed run, by address and function.

/// The count a line notes, or nil for any other line.
private func notedCount(_ line: Substring) -> Int? {
    line.wholeMatch(of: #/^\s*// (\d+) stores? not shown and not explained \(see swiftdc audit\)$/#).flatMap { Int($0.1) }
}

private func notedStores(in text: String) -> Int {
    text.split(separator: "\n").compactMap { notedCount($0) }.reduce(0, +)
}

@Test(arguments: [
    "libAsyncFns.dylib",          // frame above-passed-address, the full enrichment
    "libEmptyCauses.dylib",       // unresolved
    "libMemoryWrites.dylib",      // frame unclassified
    "libFrameReach.dylib",
    "libEnumStore.Onone.dylib",   // 63 in one image
    "libAsyncLoopCount.O.dylib",  // under an async funclet's header line
    "libObjCAggregateArgs.dylib", // under an Objective-C signature line
    "libTailValue.O.dylib",       // none: no note anywhere
])
func everyUnexplainedStoreIsCountedInItsFunctionsTextIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let report = try await withStableDependencies { try await AuditReport.audit(machO: try BinaryLoader.loadMachO(path: path)) }
    var expected: [String: Int] = [:]
    for finding in report.findings where finding.operation == "store" { expected[finding.function, default: 0] += 1 }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var found: [[String: Int]] = [[:], [:]]
    for function in functions {
        let views = [function.renderPseudo(), function.renderStructured()].map { $0.components(separatedBy: "\n") }
        var heads: [[String]] = []
        for (view, lines) in views.enumerated() {
            let notes = lines.indices.filter { notedCount(lines[$0][...]) != nil }
            // One note a function, spelled with its count.
            #expect(notes.count <= 1, "\(function.displayName)")
            guard let index = notes.first, let count = notedCount(lines[index][...]) else { continue }
            #expect(lines[index] == "    // \(count) \(count == 1 ? "store" : "stores") not shown and not explained (see swiftdc audit)")
            found[view][function.displayName, default: 0] += count
            heads.append(Array(lines[..<index]))
        }
        // Both views put it first under the header.
        for head in heads { #expect(head.count == 1, "\(function.displayName): \(head)") }
    }
    #expect(found[0] == expected, "\(image) pseudo: \(found[0]) against the audit's \(expected)")
    #expect(found[1] == expected, "\(image) structured: \(found[1]) against the audit's \(expected)")
    if image == "libTailValue.O.dylib" { #expect(expected.isEmpty) } else { #expect(!expected.isEmpty) }
}
