import Foundation
import Testing

/// docs/FORKS.md is the list of forked dependencies the 1.0 contract asks
/// for. A pin that moves in Package.swift without the list is a stale
/// document the day it lands: every revision pinned there is in the list,
/// and the list names no other.
@Test func theForkListNamesEveryPinnedRevision() throws {
    let manifest = try String(contentsOfFile: "Package.swift", encoding: .utf8)
    let list = try String(contentsOfFile: "docs/FORKS.md", encoding: .utf8)
    func revisions(in text: String) -> Set<String> {
        var found: Set<String> = []
        var run = ""
        for character in text + " " {
            if character.isHexDigit, character.isLowercase || character.isNumber {
                run.append(character)
            } else {
                if run.count == 40 { found.insert(run) }
                run = ""
            }
        }
        return found
    }
    let pinned = revisions(in: manifest.components(separatedBy: "\n")
        .filter { $0.contains("revision:") }.joined(separator: "\n"))
    #expect(pinned.count == 7, "\(pinned.sorted())")
    #expect(revisions(in: list) == pinned, "listed \(revisions(in: list).sorted()), pinned \(pinned.sorted())")
}
