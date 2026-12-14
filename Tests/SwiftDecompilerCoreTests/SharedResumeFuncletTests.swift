import Foundation
import Testing
@testable import SwiftDecompilerCore

/// sharedresume.swift at -O. `tailOfSecond`'s last resume funclet is a
/// thunk, `b <tailOfFirst's last funclet>`, so that funclet runs after
/// either function's awaits. It read `return ((awaited3 + 0x1388) +
/// awaited2)`, with `awaited2` bound to `early()` in `tailOfFirst`; from
/// `tailOfSecond` the slot holds `late()`'s result and x0 is another
/// await's.
@Test func aResumeFuncletAnotherFunctionBranchesIntoNamesNoAwaitIfPresent() async throws {
    let path = "Fixtures/Sample/libSharedResume.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    let first = "(3) await resume partial function for SharedResume.tailOfFirst() async -> Swift.Int"
    let shared = try #require(functions.first { $0.displayName == first })
    // The premise: the other function's last funclet is a branch here.
    let thunk = try #require(functions.first {
        $0.displayName == "(3) await resume partial function for SharedResume.tailOfSecond(Swift.Int) async -> Swift.Int"
    })
    #expect(thunk.instructions.count == 1 && thunk.instructions[0].branchTarget == shared.startAddress)
    for text in try views(first) {
        #expect(text.contains("return ?\n"), Comment(rawValue: text))
        #expect(!text.contains("awaited"), Comment(rawValue: text))
    }
    // A last funclet nothing else reaches keeps both names.
    for text in try views("(2) await resume partial function for SharedResume.tailAlone() async -> Swift.Int") {
        #expect(text.contains("return ((awaited2 + 0x1b58) + awaited1)"), Comment(rawValue: text))
    }
}

/// Each half on its own, where the render cannot tell them apart (either
/// unknown makes the sum `?`): the shared funclet is seeded no slot and
/// no awaited register, and the unshared one keeps both.
@Test func aBranchedIntoFuncletIsSeededNoSlotAndNoAwaitedRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libSharedResume.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let recorder = ProbeRecorder()
    _ = try await Probe.recording(recorder) {
        try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    }
    func seeds(_ name: String) throws -> (start: UInt64, registers: [String: ProbeValue]) {
        let record = try #require(recorder.records.first {
            $0.event.id == ProbeEvent.entryConvention.id && $0.function?.name == name
        }, "no entry record for \(name)")
        guard case .object(let registers)? = record["seeds"] else { throw CancellationError() }
        return (try #require(record.function?.start), registers)
    }
    func slots(at start: UInt64) -> Int {
        recorder.records.filter { $0.event == .slotProven && $0.function?.start == start }.count
    }
    let shared = try seeds("(3) await resume partial function for SharedResume.tailOfFirst() async -> Swift.Int")
    #expect(shared.registers["x0"] == nil)
    #expect(slots(at: shared.start) == 0)
    let alone = try seeds("(2) await resume partial function for SharedResume.tailAlone() async -> Swift.Int")
    #expect(alone.registers["x0"] == ProbeValue.abstractValue(.awaitResult(2)))
    #expect(slots(at: alone.start) > 0)
}

/// The funclets that lose their chain's facts, on their own: the one
/// branched into and those after it, never the ones before or beside it,
/// nor the entry.
@Test func onlyFuncletsAfterABranchedIntoOneAreReachedFromElsewhere() {
    // 1 -> 2 -> 3 -> 4, and 2 -> 5.
    let predecessor: [UInt64: UInt64] = [2: 1, 3: 2, 4: 3, 5: 2]
    func reached(_ branchedInto: Set<UInt64>) -> Set<UInt64> {
        Disassembler.funcletsReachedFromElsewhere(chain: [1, 2, 3, 4, 5], branchedInto: branchedInto) { predecessor[$0] }
    }
    #expect(reached([3]) == [3, 4])
    #expect(reached([2]) == [2, 3, 4, 5])
    #expect(reached([5]) == [5])
    #expect(reached([]).isEmpty)
    // A tail-called entry takes nothing from a chain to begin with.
    #expect(reached([1]).isEmpty)
}

/// sharedresumethree.swift at -O. `ownTail` and `tailB` share one thunk
/// (two symbols at one address) into `tailA`'s last funclet. The thunk has
/// two owners and is in no chain, so its branch went unseen and the kept
/// funclet read `return ((awaited1 - awaited3) + 0x1388)`: `awaited1` is
/// `srtLate()`, and entered from `ownTail` the slot holds `srtEarly()`.
@Test func aResumeFuncletASharedThunkBranchesIntoNamesNoAwaitIfPresent() async throws {
    let path = "Fixtures/Sample/libSharedResumeThree.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let recorder = ProbeRecorder()
    let functions = try await Probe.recording(recorder) {
        try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    }
    let kept = try #require(functions.first {
        $0.displayName == "(3) await resume partial function for SharedResumeThree.tailA(Swift.Int) async -> Swift.Int"
    })
    // The premise: a one-branch body with two symbols, so no parent, lands here.
    let thunks = functions.filter { $0.instructions.count == 1 && $0.instructions[0].branchTarget == kept.startAddress }
    #expect(thunks.count == 1)
    let thunk = try #require(thunks.first)
    #expect(thunk.renderStructured().contains("shared by 2 async functions"), Comment(rawValue: thunk.renderStructured()))
    for text in [kept.renderStructured(), kept.renderPseudo()] {
        #expect(text.contains("return ?\n"), Comment(rawValue: text))
        #expect(!text.contains("awaited"), Comment(rawValue: text))
    }
    // Each half: no slot seeded and no awaited register.
    let entry = try #require(recorder.records.first {
        $0.event.id == ProbeEvent.entryConvention.id && $0.function?.start == kept.startAddress
    })
    guard case .object(let registers)? = entry["seeds"] else { throw CancellationError() }
    #expect(registers["x0"] == nil)
    let slots = recorder.records.filter { $0.event == .slotProven && $0.function?.start == kept.startAddress }
    #expect(slots.count == 0)
}
