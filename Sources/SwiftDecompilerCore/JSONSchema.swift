import Foundation

/// The versioned envelope of every `--json` output (decision 2 of
/// docs/STABLE-1.0.md).
///
/// Each output is one JSON object with a `schema` field,
/// `swiftdc-<kind>/<major>`, as the score and oracle reports already
/// carried. Within a major version a release only adds fields. A consumer
/// checks the kind and the major and ignores fields it does not know.
/// docs/JSON-SCHEMA.md lists each kind's fields.
public enum JSONSchema: String, Sendable, CaseIterable {
    case disasm = "swiftdc-disasm/1"
    case analyze = "swiftdc-analyze/1"
    case dump = "swiftdc-dump/1"
    case objc = "swiftdc-objc/1"
    case layout = "swiftdc-layout/1"
    case layoutSelfIndex = "swiftdc-layout-self-index/1"
    case xrefs = "swiftdc-xrefs/1"
    case xrefsUnreferenced = "swiftdc-xrefs-unreferenced/1"
    case xrefsData = "swiftdc-xrefs-data/1"
    case xrefsSelector = "swiftdc-xrefs-selector/1"
    case xrefsString = "swiftdc-xrefs-string/1"
    case swiftVersion = "swiftdc-swift-version/1"
    case audit = "swiftdc-audit/1"

    /// The document for a payload built as a dictionary: the payload's
    /// fields and `schema`. A payload that does not serialize is a
    /// programmer error, never an empty document.
    public func document(_ fields: [String: Any]) -> String {
        var object = fields
        precondition(object["schema"] == nil, "a payload names its own schema")
        object["schema"] = rawValue
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(
                withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        else { preconditionFailure("\(rawValue): the payload is not JSON") }
        return String(decoding: data, as: UTF8.self)
    }
}
