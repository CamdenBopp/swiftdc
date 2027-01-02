import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to an in-image callee with no signature lists what the callee's
/// body reads of the argument registers. A body that also consumes the
/// x20 it was entered with takes an input that list has no place for, and
/// the list printed closed: the `Slot.v` yielding-mutate witness calls a
/// folded ramp that begins `mov x1, x20` and read `sub_bbc()`, a call
/// that takes nothing (coroaccessors.swift, -O).

private let x20: UInt32 = 1 << 20

@Test func aBareCalleeThatConsumesItsEntryX20LeavesItsListOpen() {
    #expect(Disassembler.bodyTakesAnUnshownSelfRegister(callee: "sub_bbc", provenEntryReads: x20, receiverShown: false))
    #expect(Disassembler.bodyTakesAnUnshownSelfRegister(
        callee: "OUTLINED_FUNCTION_3", provenEntryReads: x20 | 1, receiverShown: false))
    #expect(Disassembler.bodyTakesAnUnshownSelfRegister(callee: "_$sUnreadable", provenEntryReads: x20, receiverShown: false))
    #expect(Disassembler.bodyTakesAnUnshownSelfRegister(callee: nil, provenEntryReads: x20, receiverShown: false))
}

@Test func aBodyThatDoesNotConsumeX20HidesNothingThere() {
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(callee: "sub_bbc", provenEntryReads: 0, receiverShown: false))
    // Another preserved register, or an argument register, is not x20.
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(
        callee: "sub_bbc", provenEntryReads: 1 << 19 | 1 << 21 | 1, receiverShown: false))
}

@Test func aReceiverAlreadyShownIsNotMarkedAgain() {
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(callee: "sub_bbc", provenEntryReads: x20, receiverShown: true))
}

@Test func aSwiftNameSpeaksForItsOwnReceiver() {
    // `receiverIsUnplaced` marks these, from the member the name states.
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(
        callee: "CoroAccessors.Item.v.yielding_borrow : Swift.Int", provenEntryReads: x20, receiverShown: false))
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(
        callee: "closure #1 (Swift.Int) -> Swift.Int in M.f() -> ()", provenEntryReads: x20, receiverShown: false))
    #expect(!Disassembler.bodyTakesAnUnshownSelfRegister(
        callee: "merged M.T.push(Swift.Int) -> ()", provenEntryReads: x20, receiverShown: false))
}

@Test func aCallToAFoldedRampThatReadsX20LeavesItsListOpenIfPresent() async throws {
    // `Item.v` and `Item.raw`'s yielding-mutate ramps are folded onto
    // 0xbbc (`mov x1, x20; adrp x0; add x0; ret`). Stripped, the same
    // witness is named from its conformance and calls the same body.
    for (file, witness) in [
        ("libCoroAccessors.opt.dylib", "protocol witness for CoroAccessors.Slot.v.yielding_mutate"),
        ("libCoroAccessors.opt.stripped.dylib", "Item: Slot.modify"),
    ] {
        let path = "Fixtures/Sample/\(file)"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let function = try #require(functions.first { $0.displayName.hasPrefix(witness) }, "\(witness) in \(file)")
        for text in [function.renderStructured(), function.renderPseudo()] {
            #expect(text.contains("sub_bbc(…)") && !text.contains("sub_bbc()"), Comment(rawValue: text))
            // The witness still yields.
            #expect(text.contains("yield ?"), Comment(rawValue: text))
        }
        // The borrow ramp beside it (`adrp x0; add x0; ret` at 0xbcc in
        // the stripped image) reads nothing it was entered with: its
        // list stays closed.
        if file.contains("stripped") {
            let borrow = try #require(functions.first { $0.displayName.hasPrefix("Item: Slot.read") })
            for text in [borrow.renderStructured(), borrow.renderPseudo()] {
                #expect(text.contains("sub_bcc()"), Comment(rawValue: text))
            }
        }
    }
}
