import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `swift_willThrow` takes the thrown error in x21, one operand, known or
/// not. `throw kept` at -Onone spills the error, runs two runtime calls
/// and reloads x21 from the slot right before the hook (`ldr x21, [sp,
/// #0x18]; bl swift_willThrow`). The tracer has lost the slot by then,
/// and the call read `swift_willThrow()`: a hook given nothing.

@Test func theThrowHookShowsItsOperandWhenItsValueIsUnknownIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libThrowSites.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ThrowSites.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            let kept = try body("Vault.rethrowKept(", flat: flat)
            let comment = Comment(rawValue: "\(level)\n\(kept)")
            #expect(!kept.contains("swift_willThrow()"), comment)
            // Where x21 is followed it is still named.
            #expect(kept.contains(level == "Onone" ? "swift_willThrow(?)" : "swift_willThrow(self.kept)"), comment)

            // A hook whose operand is known is unchanged.
            let made = try body("throwMade(", flat: flat)
            if level != "Osize" {
                #expect(!made.contains("swift_willThrow()") && !made.contains("swift_willThrow(?)"),
                        Comment(rawValue: "\(level)\n\(made)"))
            }
        }
    }
}

/// The same for an operand the tracer followed to a word that is no source
/// value: `ldr x8, [x0]; ldr x21, [x8, #0x10]; bl swift_willThrow` loads the
/// error through a loaded pointer. It is shown as unknown, and it is still
/// the hook's one operand.
@Test func theThrowHookShowsAnOperandThatIsNoValueIfPresent() async throws {
    let path = "Fixtures/Sample/libThrowSites.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let image = try BinaryLoader.load(path: path)
    try await withStableDependencies {
        // ldr x8, [x0]; ldr x21, [x8, #0x10]; str x30, [sp, #-0x10]!;
        // bl 0x2000; ldr x30, [sp], #0x10; ret
        let words: [UInt32] = [0xf9400008, 0xf9400915, 0xf81f0ffe, 0x940003fd, 0xf84107fe, 0xd65f03c0]
        let engine = try #require(CapstoneEngine())
        let decoded = engine.disassemble(words.withUnsafeBytes { Data($0) }, address: 0x1000)
        try #require(decoded.count == words.count)
        let caller = DisassembledFunction(symbol: "sub_1000", demangledName: nil, startAddress: 0x1000,
            instructions: decoded.map(Disassembler.instruction(decoded:)), source: .address)
        var summaries = [caller.startAddress: try #require(CalleeRegisterSummary.of(caller))]
        let facts = CalleeRegisterFacts.finish(&summaries).facts
        let resolver = Disassembler.ReferenceResolver(names: [0x1000: caller.symbol, 0x2000: "swift_willThrow"],
            stringRanges: [], machO: image, demangleSymbol: { _ in nil })
        let context = Disassembler.PerFunctionContext(resolver: resolver, swiftTargets: [],
            objcIndex: ObjCMetadataIndex(methods: [:], fieldMaps: [:]), fieldMaps: [:], selfIndex: SelfTypeIndex(bindings: [:]),
            vtableIndex: VTableIndex(), enumCaseIndex: EnumCaseIndex(), payloadEnumIndex: PayloadEnumCaseIndex(),
            classTypeIndex: ClassTypeIndex(), classParameterFields: ClassParameterFieldIndex(),
            registerSummaries: facts, asyncIndex: .empty, asyncChainSlots: [:])
        let body = Disassembler().analyzeFunction(caller, context: context)
        let call = try #require(body.instructions.first { $0.controlFlow == .call })
        #expect(call.callArguments == ["?"], Comment(rawValue: body.render()))
        #expect(body.renderPseudo().contains("swift_willThrow(?)"), Comment(rawValue: body.renderPseudo()))
    }
}
