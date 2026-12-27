import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Every `--json` output is one object with a `schema` field of its kind
/// (docs/JSON-SCHEMA.md, decision 2 of docs/STABLE-1.0.md). Through the
/// command line, so a command that builds its JSON by hand is held to it
/// too.
@Test func everyJSONOutputIsAnObjectOfItsSchemaIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    let sample = "Fixtures/Sample/libSample.dylib"
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: sample) else { return }
    func run(_ arguments: [String]) throws -> (status: Int32, out: String) {
        let process = Process(), out = Pipe()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text)
    }
    // An image with no Swift types and no class: the empty answers.
    let bare = "Fixtures/Sample/libCondTail.dylib"
    let cases: [(arguments: [String], schema: JSONSchema, fields: [String])] = [
        (["disasm", sample, "--json"], .disasm, ["functions"]),
        (["disasm", sample, "--json", "--cfg"], .disasm, ["functions"]),
        (["disasm", sample, "--json", "-f", "Point.x.getter"], .disasm, ["functions"]),
        (["disasm", sample, "--json", "-f", "no-such-function"], .disasm, ["functions"]),
        (["analyze", sample, "--json"], .analyze, ["declarations", "functions", "objc"]),
        (["dump", sample, "--json"], .dump, ["declarations"]),
        (["objc", sample, "--json"], .objc, ["headers"]),
        (["objc", sample, "--json", "--methods"], .objc, ["headers", "methods"]),
        (["layout", sample, "--json"], .layout, ["types"]),
        (["layout", bare, "--json"], .layout, ["types"]),
        (["layout", sample, "--json", "--self-index"], .layoutSelfIndex, ["bindings"]),
        (["layout", bare, "--json", "--self-index"], .layoutSelfIndex, ["bindings"]),
        (["xrefs", sample, "--json", "-f", "greet"], .xrefs, ["functions"]),
        (["xrefs", sample, "--json", "-f", "no-such-function"], .xrefs, ["functions"]),
        (["xrefs", sample, "--json", "--unreferenced"], .xrefsUnreferenced, ["functions"]),
        (["xrefs", sample, "--json", "--data", "x"], .xrefsData, ["symbols"]),
        (["xrefs", sample, "--json", "--selector", "count"], .xrefsSelector, ["loads", "referenced", "selector", "selrefs", "sends", "stubs"]),
        (["xrefs", sample, "--json", "--string", "a"], .xrefsString, ["strings"]),
        (["swift-version", sample, "--json"], .swiftVersion, ["confidence", "evidence", "hasSwiftMetadata", "summary"]),
        (["audit", sample, "--json"], .audit, ["analysed", "calls", "findings", "functions", "stores", "unexplained"]),
    ]
    var seen = Set<JSONSchema>()
    for (arguments, schema, fields) in cases where arguments.allSatisfy({ !$0.hasPrefix("Fixtures/") || FileManager.default.fileExists(atPath: $0) }) {
        let result = try run(arguments)
        #expect(result.status == 0, "\(arguments)")
        let document = try #require(
            try JSONSerialization.jsonObject(with: Data(result.out.utf8)) as? [String: Any], "\(arguments): not an object")
        #expect(document["schema"] as? String == schema.rawValue, "\(arguments): \(document["schema"] ?? "none")")
        for field in fields { #expect(document[field] != nil, "\(arguments): no \(field)") }
        seen.insert(schema)
    }
    // Each kind this declares is produced by some command above, and the
    // document names each one.
    #expect(seen == Set(JSONSchema.allCases))
    let text = try String(contentsOfFile: "docs/JSON-SCHEMA.md", encoding: .utf8)
    for schema in JSONSchema.allCases { #expect(text.contains("`\(schema.rawValue)`"), "\(schema.rawValue)") }
}

@Test func aSchemaIsItsKindAndMajorVersion() {
    for schema in JSONSchema.allCases {
        #expect(schema.rawValue.wholeMatch(of: #/swiftdc-[a-z]+(-[a-z]+)*/1/#) != nil, "\(schema.rawValue)")
    }
    // The document a payload makes carries its fields and the schema.
    let document = JSONSchema.xrefs.document(["functions": [["name": "f"]]])
    let parsed = try? JSONSerialization.jsonObject(with: Data(document.utf8)) as? [String: Any]
    #expect(parsed?["schema"] as? String == "swiftdc-xrefs/1")
    #expect((parsed?["functions"] as? [[String: String]]) == [["name": "f"]])
}
