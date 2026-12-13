import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The cache answers a name it has seen without parsing it again, whether
/// the parse produced a signature or not. A failed parse was stored as
/// `.none` through an optional dictionary slot, which removes the key, so
/// every name that is no signature was parsed on each lookup. Found by a
/// review run of Codex's (2026-12-12).
@Test func aNameThatDoesNotParseIsParsedOnce() {
    let cache = SplitSignatureCache()
    var parses = 0
    for _ in 0 ..< 3 {
        let value = cache.value(for: "_not_a_signature") { parses += 1; return nil }
        #expect(value == nil)
    }
    #expect(parses == 1)
}

@Test func aNameThatParsesIsParsedOnce() throws {
    let name = "M.f(Swift.Int) -> Swift.Int"
    let parsed = try #require(DisassembledFunction.splitSignature(name))
    let cache = SplitSignatureCache()
    var parses = 0
    for _ in 0 ..< 3 {
        let value = cache.value(for: name) { parses += 1; return parsed }
        #expect(value?.head == parsed.head && value?.result == parsed.result)
    }
    #expect(parses == 1)
    // Another name is another entry.
    let other = cache.value(for: name + " ") { parses += 1; return nil }
    #expect(other == nil)
    #expect(parses == 2)
}
