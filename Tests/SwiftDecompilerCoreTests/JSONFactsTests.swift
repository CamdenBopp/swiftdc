import Foundation
import Testing
@testable import SwiftDecompilerCore

/// F6 of docs/STABLE-1.0.md: `--json` carries the typed facts the text
/// views read, as fields, not only inside `annotation` and `statement`.
/// Each is absent where it does not apply.

private func functions(_ image: String) async throws -> [[String: Any]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return try jsonPayload(functions.jsonString(), "functions", schema: .disasm)
}

private func instructions(_ functions: [[String: Any]], _ name: String) throws -> [[String: Any]] {
    let function = try #require(functions.first { ($0["name"] as? String)?.hasPrefix(name) == true }, "\(name)")
    return try #require(function["instructions"] as? [[String: Any]])
}

@Test func aCallsCalleeAndReceiverAreFieldsIfPresent() async throws {
    guard let functions = try await functions("libUnplacedSelf.Onone.dylib") else { return }
    // `a[i]`: the callee by name, and a receiver no layout placed.
    let subscripted = try #require(try instructions(functions, "UnplacedSelf.at(").first { $0["controlFlow"] as? String == "call" })
    #expect(subscripted["callee"] as? String == "Swift.Array.subscript.getter : (Swift.Int) -> A")
    #expect(subscripted["receiverUnplaced"] as? Bool == true && subscripted["receiver"] == nil)
    #expect(subscripted["statement"] as? String == "Swift.Array.subscript.getter(self: ?, arg1)")
    // A class method's receiver is placed: the value, and no flag.
    let bumped = try #require(try instructions(functions, "UnplacedSelf.viaBox(").first {
        ($0["callee"] as? String)?.contains("Box.bump") == true
    })
    #expect(bumped["receiver"] as? String == "arg0" && bumped["receiverUnplaced"] == nil)
    // An instruction that is no call has none of them.
    let plain = try #require(try instructions(functions, "UnplacedSelf.at(").first { $0["controlFlow"] == nil })
    for field in ["callee", "receiver", "receiverUnplaced", "condition", "storeUnexplained"] { #expect(plain[field] == nil, "\(field)") }
}

@Test func aBranchsConditionIsAFieldIfPresent() async throws {
    guard let functions = try await functions("libCondTail.dylib") else { return }
    let branch = try #require(try instructions(functions, "_ct_local").first { $0["controlFlow"] as? String == "conditionalBranch" })
    #expect(branch["condition"] as? String == "(arg0 > 10)")
    // A `cbz` carries no baked condition, and a branch out names its callee.
    let zero = try #require(try instructions(functions, "_ct_zero").first { $0["controlFlow"] as? String == "conditionalBranch" })
    #expect(zero["condition"] == nil && zero["callee"] as? String == "ct_high")
}

/// The count is the audit's: what the pseudocode views' note says.
@Test func aFunctionsUnshownStoresAreCountedIfPresent() async throws {
    let image = "libAsyncFns.dylib"
    guard let functions = try await functions(image) else { return }
    let report = try await withStableDependencies {
        try await AuditReport.audit(machO: try BinaryLoader.loadMachO(path: "Fixtures/Sample/\(image)"))
    }
    var expected: [String: Int] = [:]
    for finding in report.findings where finding.operation == "store" { expected[finding.function, default: 0] += 1 }
    #expect(!expected.isEmpty)
    var counted: [String: Int] = [:], flagged: [String: Int] = [:]
    for function in functions {
        let name = try #require(function["name"] as? String)
        if let count = function["unexplainedStores"] as? Int { counted[name, default: 0] += count }
        let flags = (function["instructions"] as? [[String: Any]] ?? []).filter { $0["storeUnexplained"] as? Bool == true }.count
        if flags > 0 { flagged[name, default: 0] += flags }
        // Absent for none, never zero.
        #expect(function["unexplainedStores"] as? Int != 0, "\(name)")
    }
    #expect(counted == expected && flagged == expected, "\(counted), \(flagged) against the audit's \(expected)")
}
