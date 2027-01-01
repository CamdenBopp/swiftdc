import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An array literal's element was recorded as the whole register its
/// store named. `[UInt8(truncatingIfNeeded: x), 2]` at -Onone stores
/// `strb w8, [x0, #0x20]`, one byte, and read `sinkU8([(arg0 &
/// 0xffffffff), 2])`: for x = 300 the array holds 44 (valuesweep.swift).

@Test func onlyAGeneralRegisterStoredNarrowerThanAWordKeepsItsLowBytes() {
    #expect(ValueTracer.storeKeepsOnlyLowBytes(bytes: 1, isGeneralRegister: true))
    #expect(ValueTracer.storeKeepsOnlyLowBytes(bytes: 4, isGeneralRegister: true))
    #expect(!ValueTracer.storeKeepsOnlyLowBytes(bytes: 8, isGeneralRegister: true))
    // `str s0` stores the Float it holds.
    #expect(!ValueTracer.storeKeepsOnlyLowBytes(bytes: 4, isGeneralRegister: false))
}

@Test func anArrayLiteralElementIsAsWideAsItsStoreIfPresent() async throws {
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
            let bytes = try body("litTrunc(", flat: flat)
            #expect(!bytes.contains("0xffffffff"), Comment(rawValue: bytes))
            if level == "Onone" {
                #expect(bytes.contains("ValueSweep.sinkU8([(arg0 & 255), 2])"), Comment(rawValue: bytes))
                // A word element is the register.
                let words = try body("litInts(", flat: flat)
                #expect(words.contains("ValueSweep.sinkInts([arg0, 7, 8, 9, 10])"), Comment(rawValue: words))
            } else {
                // The optimizer allocates the storage itself: raw stores.
                #expect(bytes.contains("mem8[r0 + 0x20] = (arg0 & 255)"), Comment(rawValue: bytes))
            }
        }
    }
}
