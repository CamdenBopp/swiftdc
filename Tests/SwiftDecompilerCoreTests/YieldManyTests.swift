import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A `yield_many` coroutine (authored SIL, yieldmany.sil) returns its
/// next continuation in x0 and its yield in x1, at the ramp and at each
/// continuation. The yields 11 and 29 were unsaid: the ramp read
/// `return // x0 = yieldTwice.resume.0`.
@Test func aContinuationHandedBackSaysWhatItYieldsIfPresent() async throws {
    let path = "Fixtures/Sample/libYieldMany.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func lines(_ symbol: String) throws -> [String] {
        try #require(functions.first { $0.symbol == symbol }, "\(symbol)").renderStructured()
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    #expect(try lines("_yieldTwice").contains("return // x0 = yieldTwice.resume.0, x1 = 11"))
    // Aborted, the first continuation hands back null; resumed, the
    // second continuation with the second yield.
    #expect(try lines("_yieldTwice.resume.0")
        .contains("return // x0 = (((arg1 & 1) != 0) ? 0 : yieldTwice.resume.1), x1 = 29"))
    // The last continuation hands back null: nothing is yielded.
    #expect(try !lines("_yieldTwice.resume.1").contains { $0.contains("x1 =") })
    // A coroutine that yields no value leaves its argument in x1.
    #expect(try lines("_yieldNothing").contains("return // x0 = yieldNothing.resume.0"))
}

@Test func onlyTheCoroutinesOwnContinuationCarriesAYield() {
    let names: [UInt64: String] = [
        0x100: "_f.resume.0", 0x200: "_f.resume.1", 0x300: "_g.resume.0", 0x400: "_f.resumed", 0x500: "_f.resume.",
        0x600: "f.resume.12",
        0x800: "_f", 0x900: "_f.resume.next",
    ]
    func yield(_ exit: AbstractValue, x1: AbstractValue? = .immediate(11), symbol: String = "_f") -> AbstractValue? {
        Disassembler.continuationYield(exit: exit, x1: x1, symbol: symbol, symbolAt: { names[$0] })
    }
    let flag = AbstractValue.argument(1)
    #expect(yield(.address(0x100)) == .immediate(11))
    // A continuation hands back the next one of the same coroutine, and
    // a name is compared without its leading underscore.
    #expect(yield(.address(0x200), symbol: "_f.resume.0") == .immediate(11))
    #expect(yield(.address(0x600)) == .immediate(11))
    // The abort test: null one way, the continuation the other.
    #expect(yield(.select(condition: flag, whenTrue: .immediate(0), whenFalse: .address(0x200)), symbol: "_f.resume.0") == .immediate(11))
    #expect(yield(.select(condition: flag, whenTrue: .address(0x200), whenFalse: .immediate(0)), symbol: "_f.resume.0") == .immediate(11))
    // Another coroutine's continuation, a name that only resembles one,
    // an unnamed address and a plain value are no continuation of this one.
    #expect(yield(.address(0x300)) == nil)
    #expect(yield(.address(0x400)) == nil)
    #expect(yield(.address(0x500)) == nil)
    // The ramp itself, and a suffix that is no index.
    #expect(yield(.address(0x800)) == nil)
    #expect(yield(.address(0x900)) == nil)
    #expect(yield(.address(0x700)) == nil)
    #expect(yield(.immediate(0)) == nil)
    #expect(yield(.argument(0)) == nil)
    // A choice between two things, neither null, or with a foreign arm.
    #expect(yield(.select(condition: flag, whenTrue: .address(0x100), whenFalse: .address(0x200))) == nil)
    #expect(yield(.select(condition: flag, whenTrue: .immediate(0), whenFalse: .address(0x300))) == nil)
    #expect(yield(.select(condition: flag, whenTrue: .immediate(1), whenFalse: .address(0x100))) == nil)
    // x1 unknown, absent, or the argument the function was entered with.
    #expect(yield(.address(0x100), x1: .unknown) == nil)
    #expect(yield(.address(0x100), x1: nil) == nil)
    #expect(yield(.address(0x100), x1: .argument(1)) == nil)
}
