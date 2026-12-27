import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The array under `key` of a `--json` document, after checking the
/// document is an object of the schema expected. Every `--json` output
/// is one (docs/JSON-SCHEMA.md).
func jsonPayload(_ text: String, _ key: String, schema: JSONSchema) throws -> [[String: Any]] {
    let document = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], "not an object")
    #expect(document["schema"] as? String == schema.rawValue)
    return try #require(document[key] as? [[String: Any]], "no \(key)")
}
