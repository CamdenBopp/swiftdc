import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An override of a method whose descriptor is in another image is
/// labelled `Owner.override` in a stripped image: its kind, and whether
/// it takes an instance, are in the other image (foreignsuper.swift). An
/// allocating initializer is entered with the metatype in x20. `class
/// Enc: JSONEncoder`'s `override init()` was seeded `self: Enc` and read
/// `swift_allocObject(self, (self[0x30] & 0xffffffff), (self[0x34] &
/// 0xffff))`: an instance, and two words of it, before the object exists.

@Test func anOverrideLabelFromMetadataIsRecognized() {
    #expect(Disassembler.isMetadataOverrideLabel("ForeignSuper.Enc.override"))
    #expect(Disassembler.isMetadataOverrideLabel("M.(Bundle in _A1B2).override"))
    #expect(!Disassembler.isMetadataOverrideLabel("ForeignSuper.Enc.method"))
    #expect(!Disassembler.isMetadataOverrideLabel("ForeignSuper.Enc.__allocating_init"))
    #expect(!Disassembler.isMetadataOverrideLabel("ForeignSuper.Enc.override(Swift.Int) -> Swift.Int"))
}

@Test func anOverrideOfAnotherImagesMethodClaimsNoInstanceIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libForeignSuper.\(level).stripped.dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let overrides = functions.filter { $0.displayName == "ForeignSuper.Enc.override" }
        // The allocating initializer and the `encode` override.
        #expect(overrides.count == 2)
        for flat in [false, true] {
            let texts = overrides.map { flat ? $0.renderPseudo() : $0.renderStructured() }
            for text in texts {
                // `self: r0` labels a callee's receiver; no value here is
                // the function's own self.
                #expect(!text.contains("(self,") && !text.contains("self[") && !text.contains("self: self"),
                        Comment(rawValue: text))
            }
            // `mov x0, x20; ldr w1, [x20, #0x30]; ldrh w2, [x20, #0x34]`,
            // outlined at -Osize.
            if level != "Osize" {
                #expect(texts.contains { $0.contains("swift_allocObject(?, ?, ?)") },
                        Comment(rawValue: texts.joined(separator: "\n")))
            }
            // Declined, and pinned so a recovery has a test to flip. The
            // `encode` override is an instance method and read `(self:
            // self, ?)`, its receiver true. Whether an override takes an
            // instance is in the base's descriptor, in the other image,
            // so x20 is not named; the value's address, x0, now is.
            #expect(texts.contains {
                $0.contains("Foundation.JSONEncoder.encode<A where A: Swift.Encodable>(self: ?, arg0)")
            }, Comment(rawValue: texts.joined(separator: "\n")))
            // A vtable entry of the class's own keeps its self.
            let own = functions.filter { $0.displayName == "ForeignSuper.Plain.getter" }
                .map { flat ? $0.renderPseudo() : $0.renderStructured() }
            #expect(own.contains { $0.contains("self.a") }, Comment(rawValue: own.joined(separator: "\n")))
        }
    }
}
