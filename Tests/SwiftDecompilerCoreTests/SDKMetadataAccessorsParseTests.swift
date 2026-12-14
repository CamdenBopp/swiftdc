import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The byte scan reads exactly what splitting on spaces read: the names,
/// spaces included, the counts and the kinds.
@Test func theAccessorTableParsesLikeItsFields() throws {
    func fields(_ data: String) -> [String: SDKMetadataAccessors.Entry] {
        var table: [String: SDKMetadataAccessors.Entry] = [:]
        for line in data.split(separator: "\n") {
            let fields = line.split(separator: " ")
            guard fields.count >= 3, let count = Int(fields[fields.count - 2]), let kind = fields.last?.first
            else { continue }
            table[fields.dropLast(2).joined(separator: " ")] = .init(keyArguments: count, kind: kind)
        }
        return table
    }
    let sample = """
    (extension in AVFAudio):__C.AVAudioSession.DeactivationResult 0 e
    Swift.Dictionary 12 s
    M.T 1 c
    no count here x

    """
    #expect(SDKMetadataAccessors.parse(sample) == fields(sample))
    #expect(SDKMetadataAccessors.parse(sample)["Swift.Dictionary"] == .init(keyArguments: 12, kind: "s"))
    #expect(SDKMetadataAccessors.parse(sample).count == 3)

    // The whole generated table, against the field split.
    let source = try String(contentsOfFile: "Sources/SwiftDecompilerCore/SDKMetadataAccessors.swift", encoding: .utf8)
    let open = try #require(source.range(of: "private static let data = \"\"\"\n"))
    let close = try #require(source.range(of: "\n\"\"\"", range: open.upperBound..<source.endIndex))
    let data = String(source[open.upperBound..<close.lowerBound])
    let parsed = SDKMetadataAccessors.parse(data)
    #expect(parsed.count > 10_000)
    #expect(parsed == fields(data))
    #expect(parsed == SDKMetadataAccessors.types)
}
