import Foundation
import Testing
@testable import SwiftDecompilerCore

/// One store over several enum fields holds all their tags in one number.
/// `a = .e; b = .n` is merged at -O and -Osize into `mov w8, #1; strh w8,
/// [x20]`, and read `self.{a, b} = SpanCase.Dir.e`: b is `.n`, and 1 is the
/// value of both bytes, not a case of either field.
@Test func aStoreOverSeveralEnumFieldsKeepsItsNumberIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libSpanCase.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("SpanCase.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            let both = try body("Two.setBoth(", flat: flat)
            if level == "Onone" {
                // One `strb` a field: each is its own case.
                #expect(both.contains("self.a = SpanCase.Dir.e") && both.contains("self.b = SpanCase.Dir.n"),
                        Comment(rawValue: both))
            } else {
                #expect(both.contains("self.{a, b} = 1"), Comment(rawValue: both))
                #expect(!both.contains("SpanCase.Dir."), Comment(rawValue: both))
            }
            // A store to one field is still its case, at every level.
            let one = try body("Two.setOne(", flat: flat)
            #expect(one.contains("self.a = SpanCase.Dir.e"), Comment(rawValue: one))
            // A merged constant past the last tag was always a number.
            if level != "Onone" {
                let pair = try body("Two.setPair(", flat: flat)
                #expect(pair.contains("self.{a, b} = 258"), Comment(rawValue: pair))
            }
        }
    }
}
