import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A hop to the generic executor at an async entry was taken as proof that
/// the function has no `nonisolated(nonsending)` isolation words, so its
/// formals start at x0. Optimized, a nonsending function with a
/// `@concurrent` callee inlined at its top hops there first too.
/// nonsendinghop.swift's `plain(a, b, c, d)` is `stp x0, x1, [x22, #0x10];
/// mov x1, #0; mov x2, #0; b swift_task_switch` with a to d in x2 to x5,
/// and its resume funclets read `sink(arg3, arg2)` for `sink(b, a)`, the
/// isolation cast of `(arg0, arg1)` and `return (arg3 - arg2)` for b - a.
/// Such a function saves both isolation words before the hop, to hop back
/// to them before it returns. An entry that reads x0 and x1 proves nothing.

private let saveBoth: UInt32 = 0xa90106c0     // stp x0, x1, [x22, #0x10]
private let saveX0: UInt32 = 0xf9000ac0       // str x0, [x22, #0x10]
private let saveX1: UInt32 = 0xf9000ec1       // str x1, [x22, #0x18]
private let saveW1: UInt32 = 0xb9001ac1       // str w1, [x22, #0x18]
private let copyX1: UInt32 = 0xaa0103e8       // mov x8, x1
private let setX0: UInt32 = 0xd28000e0        // mov x0, #7
private let zeroX1: UInt32 = 0xd2800001       // mov x1, #0
private let zeroX2: UInt32 = 0xd2800002       // mov x2, #0
private let saveZeros: UInt32 = 0xa9018ac1    // stp x1, x2, [x22, #0x18]
private let saveX0AndSelf: UInt32 = 0xa90152c0 // stp x0, x20, [x22, #0x10]
private let branch: UInt32 = 0x14000100       // b

private func decoded(_ words: [UInt32]) throws -> [Instruction] {
    let engine = try #require(CapstoneEngine())
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    return decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
}

private func proves(_ instructions: [Instruction]) -> Bool {
    let last = instructions[instructions.count - 1].address
    return Disassembler.hopsToGenericExecutor(instructions) { $0 == last }
}

private func proves(_ words: [UInt32]) throws -> Bool { proves(try decoded(words)) }

@Test func anEntryThatReadsBothIsolationRegistersBeforeItsHopProvesNothing() throws {
    // Saved as a pair, as `plain` and `two` both do.
    #expect(try !proves([saveBoth, zeroX1, zeroX2, branch]))
    // Saved one at a time, in either order.
    #expect(try !proves([saveX0, saveX1, zeroX1, zeroX2, branch]))
    #expect(try !proves([saveX1, saveX0, zeroX1, zeroX2, branch]))
    // A 32-bit read is a read of the same register.
    #expect(try !proves([saveX0, saveW1, zeroX1, zeroX2, branch]))
    // Copied elsewhere and not stored: still read.
    #expect(try !proves([saveX0, copyX1, zeroX1, zeroX2, branch]))
}

@Test func anEntryThatLeavesAnIsolationRegisterUnreadStillProvesNoPrefix() throws {
    // One formal: x1 is never read (`one`, and asyncplain.swift's `plain`).
    #expect(try proves([saveX0, zeroX1, zeroX2, branch]))
    // Only x1: the first formal is unused.
    #expect(try proves([saveX1, zeroX1, zeroX2, branch]))
    // A method with one formal saves it beside self.
    #expect(try proves([saveX0AndSelf, zeroX1, zeroX2, branch]))
    // Neither.
    #expect(try proves([zeroX1, zeroX2, branch]))
}

@Test func onlyAReadOfTheValueARegisterArrivedWithCounts() throws {
    // x0 is written first: what is stored is not what arrived in it.
    #expect(try proves([setX0, saveBoth, zeroX1, zeroX2, branch]))
    // The executor's zeros stored: x1 is read after it was written.
    #expect(try proves([saveX0, zeroX1, zeroX2, saveZeros, branch]))
}

/// An operand whose access flags the decoder left out may be a read.
@Test func anOperandWithNoAccessFlagsCountsAsARead() throws {
    var instructions = try decoded([saveX0, copyX1, zeroX1, zeroX2, branch])
    let copy = instructions[1]
    let detail = try #require(copy.detail)
    let operands = detail.operands.map { info -> StructuredOperandInfo in
        var info = info
        if info.operand.register?.key == "x1" { info.access = 0 }
        return info
    }
    try #require(operands.contains { $0.access == 0 })
    instructions[1] = Instruction(
        address: copy.address, text: copy.text, controlFlow: copy.controlFlow, branchTarget: copy.branchTarget,
        detail: StructuredInsn(id: detail.id, conditionCode: detail.conditionCode, updatesFlags: detail.updatesFlags,
                               writeback: detail.writeback, postIndex: detail.postIndex, operands: operands))
    #expect(!proves(instructions))
}

/// Every function of `name`'s chain: its entry and its resume funclets.
private func chain(_ name: String, in functions: [DisassembledFunction], flat: Bool) throws -> String {
    let members = functions.filter { $0.displayName.contains("NonsendingHop.\(name)") }
    try #require(!members.isEmpty, "\(name)")
    return members.map { flat ? $0.renderPseudo() : $0.renderStructured() }.joined(separator: "\n")
}

@Test func aNonsendingFunctionThatHopsToTheGenericExecutorFirstNamesNoFormalIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libNonsendingHop.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .default).disassemble(path: path)
        }
        for flat in [false, true] {
            // x0 and x1 are the caller's isolation and a is in x2. The
            // throwing function, the one that reads x0 to x3 only and the
            // method have no body-reads proof of the prefix, and named
            // their formals from x0: `sink(arg3, arg2)` for `sink(b, a)`.
            for name in ["throwing(", "headOnly(", "Box.method("] {
                let text = try chain(name, in: functions, flat: flat)
                #expect(text.firstMatch(of: #/\barg[0-9]/#) == nil, Comment(rawValue: "\(level) \(name)\n\(text)"))
            }
            // `plain` proves its prefix by reading x4 and x5, and the pass
            // that carries frame slots to the resume funclets took the hop
            // as proof of the opposite.
            let plain = try chain("plain(", in: functions, flat: flat)
            #expect(!plain.contains("sink(arg3, arg2)"), Comment(rawValue: "\(level)\n\(plain)"))
            #expect(!plain.contains("_swift_implicitisolationactor_to_executor_cast(arg0, arg1)"),
                    Comment(rawValue: "\(level)\n\(plain)"))
            #expect(!plain.contains("return (arg3 - arg2)"), Comment(rawValue: "\(level)\n\(plain)"))
            // `two` has no isolation, but it saves x0 and x1 before its
            // hop as a nonsending function would: nothing is named.
            let two = try chain("two(", in: functions, flat: flat)
            #expect(two.firstMatch(of: #/\barg[0-9]/#) == nil, Comment(rawValue: "\(level)\n\(two)"))
            // Declined, and pinned so a recovery has a test to flip.
            // `two` was `sink(arg1, arg0)` and `return (arg0 - arg1)` at
            // -O, and `swapped`, which saves both formals the same way,
            // `sink(arg0, arg1)` and `return (arg0 - arg1)`: all true, and
            // not named until a chain-wide proof of no isolation prefix
            // exists. -Osize outlines the return.
            for name in ["two(", "swapped("] {
                let text = try chain(name, in: functions, flat: flat)
                #expect(text.firstMatch(of: #/\barg[0-9]/#) == nil, Comment(rawValue: "\(level) \(name)\n\(text)"))
                #expect(text.contains("NonsendingHop.sink(?, ?)"), Comment(rawValue: "\(level) \(name)\n\(text)"))
                if level != "Osize" {
                    #expect(text.contains("return ?"), Comment(rawValue: "\(level) \(name)\n\(text)"))
                }
            }
            // `one` never reads x1, which a nonsending function must save:
            // its formal is still carried across the hop.
            guard level == "O" else { continue }
            let one = try chain("one(", in: functions, flat: flat)
            #expect(one.contains("NonsendingHop.sink(arg0, arg0)"), Comment(rawValue: one))
            #expect(one.contains("return (arg0 + 1)"), Comment(rawValue: one))
        }
    }
}
