import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A function with no signature that ends in a call leaves that call's x0
/// in x0. Whether it returns it the machine code cannot say (`return
/// use(k)` and its `void` twin compile alike), and the bare call read as
/// a void function: the `@_cdecl` entry `_e_make_Pair`, `bl
/// StructFamily.e_make_Pair; ret`, rendered the call alone. Where the
/// callee's own signature returns a word in x0, the return says what x0
/// holds, which is true either way.
private func bodies(_ path: String) async throws -> [String: [String]]? {
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    return Dictionary(functions.map { function in
        (function.symbol, function.renderStructured().components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" })
    }, uniquingKeysWith: { first, _ in first })
}

@Test func aCallProvenToReturnAWordIsNamedAtTheReturnIfPresent() async throws {
    guard let family = try await bodies("Fixtures/Sample/libStructFamily.Onone.dylib") else { return }
    #expect(family["_e_make_Pair"] == ["let r0 = StructFamily.e_make_Pair(arg0)", "return // x0 = r0"])
    guard let named = try await bodies("Fixtures/Sample/libNamedABIClient.Onone.dylib") else { return }
    // `(Int64) -> Int64`.
    #expect(named["_named_foreign_sqrt"] == ["let r0 = NamedABIClient.foreignSqrtDirect(arg0)", "return // x0 = r0"])
}

@Test func aCallNotProvenToReturnAWordStaysBareIfPresent() async throws {
    guard let named = try await bodies("Fixtures/Sample/libNamedABIClient.Onone.dylib") else { return }
    // `(Double) -> Double`: its result is in d0, and x0 is left to chance.
    #expect(named["_named_foreign_pid"] == ["NamedABIClient.foreignPIDDirect(?)"])
}

/// `bl callee; ret` is the tail call `b callee` with a frame, and reads as
/// it does: where the callee may return a value, x0 at the `ret` is
/// whatever it left, and the return says so. `alloca_after` in the
/// comparison corpus is `return use(k)` and printed a bare `return` at
/// -O2 beside `return // x0 = ?` at -O0.
@Test func aCallThatMayReturnAValueLeavesItsX0AtTheReturnIfPresent() async throws {
    guard let named = try await bodies("Fixtures/Sample/libNamedABIClient.Onone.dylib") else { return }
    // `pid_t getpid(void)` by its SDK prototype.
    #expect(named["_named_foreign_pid_indirect_entry"] == ["getpid(…)", "return // x0 = ?"])
    guard let coro = try await bodies("Fixtures/Sample/libCoroDesc.dylib") else { return }
    #expect(coro["__swift_coro_malloc"] == ["malloc(arg1)", "return // x0 = ?"])
    // `void free(void *)`: declared to return nothing.
    #expect(coro["__swift_coro_free"] == ["free(arg1)"])
    // A helper the views hide leaves no line for the note to follow.
    guard let blocks = try await bodies("Fixtures/Sample/libAsyncLoopCount.Onone.dylib") else { return }
    #expect(blocks["_block_destroy_helper"] == ["// no statement recovered from 6 instructions: 1 runtime call hidden"])
}

@Test func aLeftoverResultMayBeAValueByItsCalleesContract() {
    let names: [UInt64: String] = [
        0x10: "getpid", 0x20: "free", 0x30: "use", 0x40: "M.h(Swift.Int) -> ()", 0x50: "swift_retain",
        0x60: "__swift_destroy_boxed_opaque_existential_0",
    ]
    func may(_ value: AbstractValue) -> Bool { Disassembler.leftoverMayBeAValue(value, calleeName: { names[$0] }) }
    #expect(may(.callResult(0x10)))
    #expect(!may(.callResult(0x20)))
    // Declared nowhere: nothing says it returns nothing.
    #expect(may(.callResult(0x30)))
    // A Swift function has its own contract, read elsewhere.
    #expect(!may(.callResult(0x40)))
    // Hidden by the views.
    #expect(!may(.callResult(0x50)))
    #expect(!may(.callResult(0x60)))
    // No name, no claim.
    #expect(!may(.callResult(0x70)))
    // Either call of a select has to qualify.
    #expect(may(.select(condition: .unknown, whenTrue: .callResult(0x10), whenFalse: .callResult(0x30))))
    #expect(!may(.select(condition: .unknown, whenTrue: .callResult(0x10), whenFalse: .callResult(0x20))))
    #expect(!may(.select(condition: .unknown, whenTrue: .callResult(0x20), whenFalse: .callResult(0x10))))
    #expect(!may(.argument(0)))
}

@Test func onlyASwiftWordResultIsAProvenWordResult() {
    let names: [UInt64: String] = [
        0x10: "M.f(Swift.Int) -> Swift.Int", 0x20: "M.g(Swift.Int) -> Swift.Double", 0x30: "M.h(Swift.Int) -> ()",
        0x40: "use",
    ]
    func proven(_ value: AbstractValue) -> Bool { Disassembler.isProvenWordResult(value, calleeName: { names[$0] }) }
    #expect(proven(.callResult(0x10)))
    #expect(!proven(.callResult(0x20)))
    #expect(!proven(.callResult(0x30)))
    #expect(!proven(.callResult(0x40)))
    #expect(!proven(.callResult(0x50)))
    // Only the call's own result, never something made from it.
    #expect(!proven(.callResultHigh(0x10)))
    #expect(!proven(.argument(0)))
}
