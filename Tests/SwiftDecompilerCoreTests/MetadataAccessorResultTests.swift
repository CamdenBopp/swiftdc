import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A type metadata accessor returns a `MetadataResponse`, the metadata in
/// x0, but its mangling prints no signature. `adrp x0; add x0; mov x1,
/// #0; ret` rendered `// no statement recovered from 4 instructions`, and
/// a class's accessor (`bl objc_opt_self` on the same address) the bare
/// statement `0x8570`.
@Test func aMetadataAccessorSaysWhatItReturnsIfPresent() async throws {
    let path = "Fixtures/Sample/libLocalTypesNamed.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "\(name)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
    }
    #expect(try body("type metadata accessor for LocalTypes.Outer") == ["return // x0 = type metadata for LocalTypes.Outer"])
    #expect(try body("type metadata accessor for LocalTypes.Registry") == ["let r0 = type metadata for LocalTypes.Registry", "return // x0 = r0"])
    // A local type's accessor is one too, whatever arrow its name carries.
    #expect(try body("type metadata accessor for FreeLocal #1 in LocalTypes.freeMake() -> Any") == ["return // x0 = 0x4190"])
}

@Test func onlyAMetadataAccessorIsOne() {
    #expect(Disassembler.isTypeMetadataAccessor("type metadata accessor for A.B"))
    #expect(Disassembler.isTypeMetadataAccessor("merged type metadata accessor for A.B"))
    #expect(!Disassembler.isTypeMetadataAccessor("type metadata completion function for A.B"))
    #expect(!Disassembler.isTypeMetadataAccessor("A.typeMetadataAccessor() -> Swift.Int"))
}

/// A metadata address is named by its one `…N` symbol. Two types' symbols
/// at one address say nothing of which a reference means.
@Test func aMetadataAddressIsNamedByItsOneSymbol() {
    #expect(Disassembler.isTypeMetadataSymbol("_$s9MixedSelf5GaugeVN"))
    // The accessor, the descriptor and the full metadata are other things.
    #expect(!Disassembler.isTypeMetadataSymbol("_$s9MixedSelf5GaugeVMa"))
    #expect(!Disassembler.isTypeMetadataSymbol("_$s9MixedSelf5GaugeVMn"))
    #expect(!Disassembler.isTypeMetadataSymbol("_$s9MixedSelf5GaugeVMf"))
    #expect(!Disassembler.isTypeMetadataSymbol("_OBJC_CLASS_$_N"))
    let demangle: (String) -> String? = { ["_$s1M1AVN": "type metadata for M.A", "_$s1M1BVN": "type metadata for M.B"][$0] }
    #expect(Disassembler.typeMetadataName(of: ["_$s1M1AVN"], demangle: demangle) == "type metadata for M.A")
    #expect(Disassembler.typeMetadataName(of: ["_$s1M1AVN", "_$s1M1BVN"], demangle: demangle) == nil)
    #expect(Disassembler.typeMetadataName(of: ["_$s1M1CVN"], demangle: demangle) == nil)
}
