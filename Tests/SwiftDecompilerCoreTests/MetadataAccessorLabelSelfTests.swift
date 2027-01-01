import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A stripped image names a class's vtable entries from metadata, as
/// `Owner.kind`. An accessor's label has no property component, and the
/// name parse reads `Type.property.accessor`, so it took the owner for the
/// property and the type around it for self (nestedoverride.swift).
/// `NestedOverride.Shell.Inner.getter`, Inner's override of `size`, was
/// seeded `self: Shell` and returned `(self.second + (self.first +
/// (self.first << 1)))`: Shell's fields, for Inner's `mine * 3 + more`.

@Test func anAccessorLabelFromMetadataIsRecognized() {
    for kind in ["getter", "setter", "modify", "read"] {
        #expect(Disassembler.isMetadataAccessorLabel("NestedOverride.Shell.Inner.\(kind)"))
        #expect(Disassembler.isMetadataAccessorLabel("M.(Bundle in _A1B2).\(kind)"))
    }
    #expect(!Disassembler.isMetadataAccessorLabel("NestedOverride.Shell.Inner.method"))
    #expect(!Disassembler.isMetadataAccessorLabel("NestedOverride.Shell.Inner.override"))
    #expect(!Disassembler.isMetadataAccessorLabel("NestedOverride.Shell.Inner.__allocating_init"))
    // A symbol's accessor name carries the property and its type.
    #expect(!Disassembler.isMetadataAccessorLabel("NestedOverride.Shell.Inner.size.getter : Swift.Int"))
}

@Test func aStrippedOverrideAccessorDoesNotNameTheEnclosingTypesFieldsIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libNestedOverride.\(level).stripped.dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for flat in [false, true] {
            func bodies(_ kind: String) -> [String] {
                functions.filter { $0.displayName == "NestedOverride.Shell.Inner.\(kind)" }
                    .map { flat ? $0.renderPseudo() : $0.renderStructured() }
            }
            // Two getters (size, level), one setter and one modify.
            #expect(bodies("getter").count == 2 && bodies("setter").count == 1 && bodies("modify").count == 1)
            for text in bodies("getter") + bodies("setter") + bodies("modify") {
                #expect(!text.contains("self.first") && !text.contains("self.second"), Comment(rawValue: text))
                #expect(!text.contains("self."), Comment(rawValue: text))
            }
            // A method's label parses to its owner: Inner's own field.
            let method = try #require(bodies("method").first)
            #expect(method.contains("self.more"), Comment(rawValue: method))
            // An accessor the vtable binds to its class needs no parse:
            // Shell's own getter of `first`. Optimized, it is a branch to
            // a body two classes share.
            if level == "Onone" {
                let bound = functions.filter { $0.displayName == "NestedOverride.Shell.getter" }
                    .map { flat ? $0.renderPseudo() : $0.renderStructured() }
                #expect(bound.contains { $0.contains("self.first") }, Comment(rawValue: bound.joined(separator: "\n")))
            }
        }
    }
}

@Test func anOverrideAccessorWithItsSymbolNamesItsOwnFieldsIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libNestedOverride.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let size = try #require(functions.first {
            $0.demangledName?.hasPrefix("NestedOverride.Shell.Inner.size.getter") == true
        })
        for text in [size.renderStructured(), size.renderPseudo()] {
            #expect(text.contains("self.mine") && text.contains("self.more"), Comment(rawValue: text))
            #expect(!text.contains("self.first"), Comment(rawValue: text))
        }
    }
}
