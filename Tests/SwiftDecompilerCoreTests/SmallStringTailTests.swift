import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Two constants in adjacent registers of an untyped call were one quoted
/// string when the second had a small string's top byte, whatever the
/// rest held. `vs_two(0x4142434445464748, 0xE1 << 56)` read `vs_two("H")`
/// (valuesweep.swift): count 1, and seven bytes of x0 dropped. A small
/// string has no bits set past its count (SmallString.swift,
/// `_invariantCheck`).

@Test func aSmallStringHasNothingPastItsCount() {
    // "H" and seven more bytes: two integers.
    #expect(ValueTracer.decodeSmallString(lo: 0x4142_4344_4546_4748, hi: 0xE100_0000_0000_0000) == nil)
    // A count of 9 with a byte at index 10.
    #expect(ValueTracer.decodeSmallString(lo: 0x6867_6665_6463_6261, hi: 0xE900_0000_0041_0069) == nil)
    // The strings themselves still decode, across both words.
    #expect(ValueTracer.decodeSmallString(lo: 0x48, hi: 0xE100_0000_0000_0000) == "H")
    #expect(ValueTracer.decodeSmallString(lo: 0x6867_6665_6463_6261, hi: 0xE900_0000_0000_0069) == "abcdefghi")
    #expect(ValueTracer.decodeSmallString(lo: 0x6867_6665_6463_6261, hi: 0xEF6F_6E6D_6C6B_6A69) == "abcdefghijklmno")
}

@Test func twoIntegersWithBytesPastTheCountAreNotOneStringIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libValueSweep.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ValueSweep.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            let integers = try body("pairNotSmall(", flat: flat)
            #expect(!integers.contains("\"H\""), Comment(rawValue: integers))
            #expect(integers.contains("vs_two(0x4142434445464748, 0xe100000000000000)"), Comment(rawValue: integers))
            // (72, 0xE1 << 56) has the bits of the String "H", and an
            // untyped site still reads it as one.
            let string = try body("pairCouldBeSmall(", flat: flat)
            #expect(string.contains("vs_two(\"H\")"), Comment(rawValue: string))
        }
    }
}
