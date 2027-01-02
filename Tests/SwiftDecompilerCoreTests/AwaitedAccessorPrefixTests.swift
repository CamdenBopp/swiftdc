import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An async function's first general registers may be its caller's
/// isolation, and a call to one keeps an integer argument only where both
/// places agree. A callee was known to be async by its name or by its
/// entry in this image. An accessor's name never says `async`, and one in
/// another image has no entry here. awaitedgetter.swift's `readFive` awaits
/// `t[5]` with `mov x0, #0; mov x1, #0; mov w2, #5; b <stub>` and read
/// `Table.subscript.getter(self: ?, 0)`: the nil isolation as the index.
/// The getter reads its index from x2 (`mov x0, x2` at its entry).

private func unproven(_ callee: String?, tailCall: Bool) -> Bool {
    Disassembler.hasUnprovenAsyncIsolationPrefix(
        callee: callee, target: nil, index: .empty, isAsyncTailCall: tailCall)
}

@Test func anAccessorTailCalledFromAnAsyncBodyHasAnUnprovenPrefix() {
    #expect(unproven("M.Table.subscript.getter : (Swift.Int) -> Swift.Int", tailCall: true))
    #expect(unproven("M.Table.first.getter : Swift.Int", tailCall: true))
    #expect(unproven("dispatch thunk of M.Table.first.getter : Swift.Int", tailCall: true))
    // Called and returned from, or from a function that is not async:
    // the getter is not.
    #expect(!unproven("M.Table.subscript.getter : (Swift.Int) -> Swift.Int", tailCall: false))
    #expect(!unproven("M.Table.first.getter : Swift.Int", tailCall: false))
}

@Test func onlyAnAccessorIsReadFromItsTailCall() {
    // A function's name says whether it is async.
    #expect(!unproven("M.f(Swift.Int) -> Swift.Int", tailCall: true))
    #expect(unproven("M.f(Swift.Int) async -> Swift.Int", tailCall: true))
    #expect(unproven("M.f(Swift.Int) async -> Swift.Int", tailCall: false))
    // The runtime's own entries take what they declare.
    #expect(!unproven("swift_task_switch", tailCall: true))
    #expect(!unproven("swift_continuation_await", tailCall: true))
    #expect(!unproven(nil, tailCall: true))
    // A resume funclet takes its context and results, whoever it resumes.
    #expect(!unproven("(1) await resume partial function for M.Table.first.getter : Swift.Int", tailCall: true))
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [0x1000], awaitReturns: [0x2000], continuations: [0x3000]),
        functionStarts: [0x1000, 0x2000, 0x3000], instructions: { _ in [] }, nameOf: { _ in nil })
    for target: UInt64 in [0x2000, 0x3000] {
        #expect(!Disassembler.hasUnprovenAsyncIsolationPrefix(
            callee: "M.Table.first.getter : Swift.Int", target: target, index: index, isAsyncTailCall: true))
    }
}

@Test func onlyAnAsyncBodysDirectBranchesAreAsyncTailCalls() throws {
    // str x0, [x22, #0x10]; bl; b
    let words: [UInt32] = [0xf9000ac0, 0x940003ff, 0x14000100]
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    func sites(_ symbol: String, _ name: String) -> Set<UInt64> {
        Disassembler.asyncTailCallSites(of: DisassembledFunction(
            symbol: symbol, demangledName: name, startAddress: 0x1000,
            instructions: instructions, source: .symbol))
    }
    // The branch, and not the call.
    #expect(sites("_$s1M1fyS2iYaF", "M.f(Swift.Int) async -> Swift.Int") == [0x1008])
    // A function that is not async tail-calls what it likes.
    #expect(sites("_$s1M1fyS2iF", "M.f(Swift.Int) -> Swift.Int").isEmpty)
    #expect(sites("_$s1M1fyS2iF", "M.f(() async -> Swift.Int) -> Swift.Int").isEmpty)
}

/// Every function of `name`'s chain: its entry and its resume funclets.
private func chain(_ name: String, in functions: [DisassembledFunction], flat: Bool) throws -> String {
    let members = functions.filter { $0.displayName.contains("AwaitedGetter.\(name)") }
    try #require(!members.isEmpty, "\(name)")
    return members.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
}

@Test func anAwaitedAccessorOfAnotherImageShowsNoIsolationWordIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libAwaitedGetter.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: path)
        }
        let getter = "AwaitedGetterProvider.Table.subscript.getter"
        for flat in [false, true] {
            // x0 is the nil isolation and the index, 5, is in x2: which of
            // the two the getter reads as its index is not known here.
            let five = try chain("readFive(", in: functions, flat: flat)
            #expect(five.contains("\(getter)(self: ?, ?)"), Comment(rawValue: "\(level)\n\(five)"))
            #expect(!five.contains("\(getter)(self: ?, 0)"), Comment(rawValue: "\(level)\n\(five)"))
            #expect(!five.contains("\(getter)(self: ?, OUTLINED_FUNCTION"), Comment(rawValue: "\(level)\n\(five)"))
            // x0 and x2 both hold 0: the index is 0 wherever it is read.
            // -Osize sets x0 in an outlined function.
            let zero = try chain("readZero(", in: functions, flat: flat)
            #expect(zero.contains("\(getter)(self: ?, \(level == "Osize" ? "?" : "0"))"),
                    Comment(rawValue: "\(level)\n\(zero)"))
            // A value receiver's words follow the isolation: the two nil
            // words are not the getter's arguments.
            let total = try chain("readTotal(", in: functions, flat: flat)
            #expect(total.contains("AwaitedGetterProvider.Pair.total.getter("), Comment(rawValue: "\(level)\n\(total)"))
            #expect(!total.contains("Pair.total.getter(0, 0"), Comment(rawValue: "\(level)\n\(total)"))
            #expect(total.contains("AwaitedGetterProvider.Pair.total.getter(…)"), Comment(rawValue: "\(level)\n\(total)"))
            // As they were: a getter with no formal, a method whose name
            // says `async`, and a caller whose isolation is not constant.
            let first = try chain("readFirst(", in: functions, flat: flat)
            #expect(first.contains("AwaitedGetterProvider.Table.first.getter(self: ?)"),
                    Comment(rawValue: "\(level)\n\(first)"))
            let call = try chain("callFive(", in: functions, flat: flat)
            #expect(call.contains("AwaitedGetterProvider.Table.at(self: ?, ?)"), Comment(rawValue: "\(level)\n\(call)"))
            let read = try chain("Reader.read(", in: functions, flat: flat)
            #expect(read.contains("\(getter)(self: ?, ?)"), Comment(rawValue: "\(level)\n\(read)"))
        }
    }
}
