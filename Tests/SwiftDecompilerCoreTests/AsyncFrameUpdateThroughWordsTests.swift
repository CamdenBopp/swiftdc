import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Unoptimized, `t += v` in an async function goes through the frame:
/// the sum waits in a stack word across the overflow check and is stored
/// through a reloaded copy of x22 (asyncsum.swift at -Onone). The store
/// was classed as a spill and the loop read as adding nothing.

private typealias Line = (word: UInt32, access: WordAccess?)

private let loadTotal: Line = (0xf9403968, .context(0x70))   // ldr x8, [x11, #0x70]
private let loadValue: Line = (0xf9400969, .context(0x10))   // ldr x9, [x11, #0x10]
private let addBoth: Line = (0xab090108, nil)                // adds x8, x8, x9
private let keepSum: Line = (0xf9000be8, .frame(0x10))       // str x8, [sp, #0x10]
private let trapOut: Line = (0x54000206, nil)                // b.vs +0x40
private let toNext: Line = (0x14000001, nil)                 // b +4
private let reloadFrame: Line = (0xf9400fe9, .frame(0x18))   // ldr x9, [sp, #0x18]
private let reloadSum: Line = (0xf9400be8, .frame(0x10))     // ldr x8, [sp, #0x10]
private let storeTotal: Line = (0xf9003928, .context(0x70))  // str x8, [x9, #0x70]
private let storeCopy: Line = (0xf9003528, .context(0x68))   // str x8, [x9, #0x68]
private let total = "mem64[x22 + 0x70]"
private let sum = "(mem64[x22 + 0x70] + mem64[x22 + 0x10])"

private let loop = [loadTotal, loadValue, addBoth, keepSum, trapOut, toNext, reloadFrame, reloadSum]

private func update(_ lines: [Line], storeAt index: Int? = nil, switchTargets: Set<UInt64> = []) throws -> String? {
    let engine = try #require(CapstoneEngine())
    let data = Data(lines.flatMap { line in (0..<4).map { UInt8(truncatingIfNeeded: line.word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == lines.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    var accesses: [UInt64: WordAccess] = [:]
    for (position, line) in lines.enumerated() { accesses[0x1000 + UInt64(position * 4)] = line.access }
    return Disassembler.asyncFrameUpdateThroughWords(
        storeAt: index ?? lines.count - 1, in: instructions, accesses: accesses, switchTargets: switchTargets)
}

@Test func aSumKeptInAStackWordIsFollowedToItsStore() throws {
    #expect(try update(loop + [storeTotal]) == "\(total) = \(sum)")
    // The copy stored before the total is the same sum.
    #expect(try update(loop + [storeCopy, storeTotal], storeAt: 8) == "mem64[x22 + 0x68] = \(sum)")
    #expect(try update(loop + [storeCopy, storeTotal]) == "\(total) = \(sum)")
    // A load of the total in between changes nothing: ldr x10, [x11, #0x70].
    #expect(try update(loop + [(0xf940396a, .context(0x70)), storeTotal]) == "\(total) = \(sum)")
    // Nor does a load of the stack word into another register: ldr x10, [sp, #0x10].
    #expect(try update(Array(loop.dropLast()) + [(0xf9400bea, .frame(0x10)), reloadSum, storeTotal]) == "\(total) = \(sum)")
}

/// The statement names the total's slot as the add read it. After the
/// total is stored the slot holds the sum, so a copy stored below it
/// would read as the sum plus the value again.
@Test func aCopyStoredAfterTheTotalIsNotPrinted() throws {
    #expect(try update(loop + [storeTotal, storeCopy]) == nil)
}

@Test func aPathThatIsNotTheOnlyOneDeclines() throws {
    // A call between the add and the store.
    #expect(try update(Array(loop.prefix(5)) + [(0x940003ff, nil), reloadFrame, reloadSum, storeTotal]) == nil)
    // A second branch enters where `b` lands: b -12 below the store.
    #expect(try update(loop + [storeTotal, (0x17fffffd, nil)], storeAt: 8) == nil)
    // A switch enters there.
    #expect(try update(loop + [storeTotal], switchTargets: [0x1018]) == nil)
    // A store the tracer did not place: str x0, [x10].
    #expect(try update(Array(loop.prefix(4)) + [(0xf9000140, nil)] + Array(loop.dropFirst(4)) + [storeTotal]) == nil)
}

@Test func aStackWordWrittenAgainIsNotTheSum() throws {
    // str x0, [sp, #0x10] over the sum, before its reload.
    #expect(try update(Array(loop.dropLast()) + [(0xf9000be0, .frame(0x10)), reloadSum, storeTotal]) == nil)
    // stur x0, [sp, #0x14] over half of it.
    #expect(try update(Array(loop.dropLast()) + [(0xf80143e0, .frame(0x14)), reloadSum, storeTotal]) == nil)
}

@Test func anOperandThatIsNotAFrameSlotDeclines() throws {
    // mov x9, x1 in place of the value's load.
    #expect(try update([loadTotal, (0xaa0103e9, nil)] + Array(loop.dropFirst(2)) + [storeTotal]) == nil)
    // A shifted operand: adds x8, x8, x9, lsl #1.
    #expect(try update([loadTotal, loadValue, (0xab090508, nil)] + Array(loop.dropFirst(3)) + [storeTotal]) == nil)
    // A store whose address the tracer did not place in the context.
    #expect(try update(loop + [(0xf9003928, nil)]) == nil)
    // A load where the store is expected: ldr x8, [x11, #0x70] below the add.
    #expect(try update([loadTotal, (0x91000508, nil), loadTotal], storeAt: 2) == nil)
}

/// `closure #1 in groupSum` at -Onone: the loop body is entered by one
/// conditional branch from above, past a block that leaves.
///
///     ldr x8, [x22, #0x48]; stur x8, [x29, #-0x10]; b.ne body; nop; br x0
///     body: ldur x9, [x29, #-0x10]; ldr x8, [x11, #0xd0]; adds x8, x8, x9; str x8, [x11, #0xd0]
@Test func aBlockOneBranchEntersIsFollowedToThatBranch() throws {
    let head: [Line] = [(0xf94026c8, .context(0x48)), (0xf81f03a8, .frame(-0x10)), (0x54000061, nil), (0xd503201f, nil)]
    let body: [Line] = [(0xf85f03a9, .frame(-0x10)), (0xf9406968, .context(0xd0)), addBoth, (0xf9006968, .context(0xd0))]
    let leave: Line = (0xd61f0000, nil)   // br x0
    #expect(try update(head + [leave] + body) == "mem64[x22 + 0xd0] = (mem64[x22 + 0xd0] + mem64[x22 + 0x48])")
    // The block above falls into the body as well: two ways in.
    #expect(try update(head + [(0xd503201f, nil)] + body) == nil)
    // A second branch enters the body: b -16 below the store.
    #expect(try update(head + [leave] + body + [(0x17fffffc, nil)], storeAt: 8) == nil)
}

/// The one branch that enters is below: a loop's back edge. The value an
/// operand had before the first pass is not on this path.
@Test func aBlockEnteredOnlyFromBelowDeclines() throws {
    // br x0; add x8, x8, #1; str x8, [x11, #0x70]; ldr x8, [x11, #0x70]; b -12
    #expect(try update([(0xd61f0000, nil), (0x91000508, nil), (0xf9003968, .context(0x70)), loadTotal, (0x17fffffd, nil)],
                       storeAt: 2) == nil)
}

/// asyncsum.swift at -Onone. Funclet 3 of sumStream adds v to t and
/// stores the sum to a copy's slot, to t's slot, and to a second copy.
@Test func aRunningTotalStoredThroughTheFrameIsShownIfPresent() async throws {
    let path = "Fixtures/Sample/libAsyncSum.none.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let text = functions.filter { $0.displayName.contains("sumStream") }.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("        mem64[x22 + 0x70] = (mem64[x22 + 0x70] + mem64[x22 + 0x10])"))
    #expect(text.components(separatedBy: "(mem64[x22 + 0x70] + mem64[x22 + 0x10])").count == 3)
    // keep stores its argument and adds nothing.
    let keep = functions.filter { $0.displayName.contains("AsyncSum.keep(") }.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(!keep.isEmpty && !keep.contains(" + "))
}
