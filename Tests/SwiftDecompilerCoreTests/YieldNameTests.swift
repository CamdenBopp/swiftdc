import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function was taken for a coroutine accessor's ramp when its printed
/// name ended in `.read` or `.modify`, and every exit of a ramp prints as a
/// yield. The name ends that way for a closure, a `defer` body or a local
/// function inside an accessor, and for code named after a property or a
/// type called `read` or `modify`: `variable initialization expression of
/// YieldName.Ledger.read : Swift.Int` read `YieldName.seed(41)` then
/// `yield ?`, and `type metadata accessor for YieldName.modify` read
/// `yield ?` where it returns the metadata (yieldname.swift).

@Test func aSymbolOfACoroutineAccessorNamesOne() {
    for symbol in [
        "_$s9YieldName6LedgerC5valueSivM",      // _modify
        "$s9YieldName6LedgerC5valueSivM",       // the same, without the symbol table's underscore
        "_$s9YieldName6LedgerC5totalSivr",      // _read
        "_$s13CoroAccessors4ItemV1vSivx",       // yielding mutate
        "_$s13CoroAccessors4ItemV1vSivy",       // yielding borrow
    ] {
        #expect(Disassembler.symbolNamesCoroutineAccessor(symbol) == true, "\(symbol)")
    }
}

@Test func anAccessorReachedThroughAWrapperIsStillOne() {
    for symbol in [
        "_$s13CoroAccessors4ItemVAA4SlotA2aDP1vSivxTW",        // protocol witness
        "_$s9YieldName6LedgerC5valueSivMTj",                   // dispatch thunk
        "_$s9YieldName6LedgerC5valueSivMAA4BaseCADSivMTV",     // vtable thunk
        "_$s9YieldName6LedgerC5valueSivMTA",                   // partial apply forwarder
        "_$s9YieldName6LedgerC5valueSivMZ",                    // static
        "_$s9YieldName6LedgerC5valueSivMTm",                   // merged: an attribute beside the entity
        "$sSa9YieldNameE5valueSivMSi_Tg5",                     // generic specialization, the same
    ] {
        #expect(Disassembler.symbolNamesCoroutineAccessor(symbol) == true, "\(symbol)")
    }
}

@Test func codeInsideOrNamedLikeAnAccessorIsNotOne() {
    for symbol in [
        "_$s9YieldName6LedgerC6scaledSivMS2iXEfU_",            // closure #1 in scaled.modify
        "_$s9YieldName6LedgerC6scaledSivMS2iXEfU_TA",          // its partial apply forwarder
        "_$s9YieldName6LedgerC5valueSivM6$deferL_yyF",         // $defer #1 in value.modify
        "_$s9YieldName6LedgerC5totalSivr6helperL_yS2iF",       // helper #1 in total.read
        "_$s9YieldName6LedgerC4readSivpfi",                    // initializer of a property named read
        "_$s9YieldName6LedgerC6modifySivpfi",                  // and of one named modify
        "_$s9YieldName4NoteC4readSbvpACTK",                    // key path getter for Note.read
        "_$s9YieldName6modifyVMa",                             // metadata accessor of a type named modify
        "_$s9YieldName6modifyVwCP",                            // a value witness of it
        "_$s9YieldName6modifyV1a1bACSi_SaySiGtcfC",            // its memberwise init
        "_$s9YieldName6LedgerC4readSivg",                      // a getter
    ] {
        #expect(Disassembler.symbolNamesCoroutineAccessor(symbol) == false, "\(symbol)")
    }
}

@Test func wrappersAreFollowedToABound() {
    // Four forwarders deep the accessor is still read; past that nothing is claimed.
    #expect(Disassembler.symbolNamesCoroutineAccessor("_$s9YieldName6LedgerC5valueSivMTATATATA") == true)
    #expect(Disassembler.symbolNamesCoroutineAccessor("_$s9YieldName6LedgerC5valueSivMTATATATATA") == false)
}

@Test func aSymbolThatIsNoSwiftManglingSaysNothing() {
    #expect(Disassembler.symbolNamesCoroutineAccessor("_f") == nil)
    #expect(Disassembler.symbolNamesCoroutineAccessor("sub_bbc") == nil)
}

@Test func aRampIsDecidedByItsSymbolWhereItHasOne() {
    func function(_ symbol: String, _ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol)
    }
    #expect(Disassembler.isCoroutineRamp(function(
        "_$s9YieldName6LedgerC5valueSivM", "YieldName.Ledger.value.modify : Swift.Int")))
    #expect(!Disassembler.isCoroutineRamp(function(
        "_$s9YieldName6LedgerC4readSivpfi", "variable initialization expression of YieldName.Ledger.read : Swift.Int")))
    #expect(!Disassembler.isCoroutineRamp(function(
        "_$s9YieldName6LedgerC6scaledSivMS2iXEfU_",
        "closure #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.scaled.modify : Swift.Int")))
    #expect(!Disassembler.isCoroutineRamp(function("_$s9YieldName6modifyVMa", "type metadata accessor for YieldName.modify")))
    // A stripped image's recovered name has no symbol to ask: the name stands.
    #expect(Disassembler.isCoroutineRamp(function("sub_1000", "YieldName.Ledger.value.modify : Swift.Int")))
    // The symbol never makes a ramp of a name that is not one.
    #expect(!Disassembler.isCoroutineRamp(function(
        "_$s9YieldName6LedgerC5valueSivM", "YieldName.Ledger.value.modify : Swift.Int with unmangled suffix \".resume.0\"")))
}

@Test func onlyACoroutineAccessorYieldsIfPresent() async throws {
    // The ramps of the image, the same at every level.
    let ramps: Set<String> = [
        "YieldName.Ledger.storage.modify : Swift.Int", "YieldName.Ledger.hits.modify : Swift.Int",
        "YieldName.Ledger.read.modify : Swift.Int", "YieldName.Ledger.modify.modify : Swift.Int",
        "YieldName.Ledger.value.modify : Swift.Int", "YieldName.Ledger.scaled.modify : Swift.Int",
        "YieldName.Ledger.total.read : Swift.Int", "YieldName.Note.bits.modify : Swift.Int",
        "YieldName.Note.read.modify : Swift.Bool", "YieldName.modify.a.modify : Swift.Int",
        "YieldName.modify.b.modify : Swift.Array<Swift.Int>",
    ]
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libYieldName.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ prefix: String, flat: Bool) throws -> String {
            let function = try #require(
                functions.first { $0.displayName.hasPrefix(prefix) && !$0.displayName.contains(".resume") },
                "\(prefix) \(level)")
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // Every function that prints a yield is a ramp, and every ramp does.
            let yielding = Set(functions.filter {
                (flat ? $0.renderPseudo() : $0.renderStructured()).contains("yield ")
            }.map(\.displayName))
            #expect(yielding == ramps, "\(level) flat \(flat): \(yielding.symmetricDifference(ramps).sorted())")

            // A property named `read` or `modify`: its initial value is a call.
            let read = try body("variable initialization expression of YieldName.Ledger.read", flat: flat)
            #expect(read.contains("YieldName.seed(41)") && !read.contains("yield "), "\(level): \(read)")
            let modify = try body("variable initialization expression of YieldName.Ledger.modify", flat: flat)
            #expect(modify.contains("YieldName.seed(7)") && !modify.contains("yield "), "\(level): \(modify)")
            // A type named `modify`: its metadata accessor returns the metadata.
            let metadata = try body("type metadata accessor for YieldName.modify", flat: flat)
            #expect(
                metadata.contains("return // x0 = type metadata for YieldName.modify") && !metadata.contains("yield "),
                "\(level): \(metadata)")
            // A key path to a computed `read`: the getter stores one byte and returns.
            let getter = try body("key path getter for YieldName.Note.read", flat: flat)
            #expect(getter.contains("mem8[&result] = w8") && !getter.contains("yield "), "\(level): \(getter)")
            // The closure, the `defer` body and the local function inside
            // an accessor are only there unoptimized.
            if level == "Onone" {
                for name in [
                    "closure #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.scaled.modify",
                    "partial apply forwarder for closure #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.scaled.modify",
                    "$defer #1 () -> () in YieldName.Ledger.value.modify",
                    "helper #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.total.read",
                ] {
                    let text = try body(name, flat: flat)
                    #expect(!text.contains("yield "), "\(name): \(text)")
                }
            }
            // The accessors themselves still yield, and a proven one keeps its storage.
            let value = try body("YieldName.Ledger.value.modify : Swift.Int", flat: flat)
            #expect(value.contains("yield ?") && !value.contains("return"), "\(level): \(value)")
            let stored = try body("YieldName.Ledger.read.modify : Swift.Int", flat: flat)
            #expect(stored.contains("yield &self.read"), "\(level): \(stored)")
        }
    }
}
