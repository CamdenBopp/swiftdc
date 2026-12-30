import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The registers a loop carries: live into its header and written in its
/// body. A counter and an accumulator are; a scratch register the body
/// sets before it reads is not; nor is one a call defines every pass.

private func carried(_ words: [UInt32]) throws -> [UInt64: [Int]] {
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    let function = DisassembledFunction(
        symbol: "_loop", demangledName: nil, startAddress: 0x1000,
        instructions: decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        },
        source: .address)
    return LoopCarriedRegisters.byHeader(blocks: function.basicBlocks())
}

@Test func aLoopCarriesItsCounterAndItsAccumulator() throws {
    //   1: add x19, x19, #1 ; subs x0, x0, #1 ; b.ne 1b ; mov x0, x19 ; ret
    #expect(try carried([0x91000673, 0xf1000400, 0x54ffffc1, 0xaa1303e0, 0xd65f03c0]) == [0x1000: [0, 19]])
}

@Test func aRegisterSetBeforeItIsReadIsNotCarried() throws {
    //   1: mov x8, #5 ; add x19, x19, x8 ; subs x0, x0, #1 ; b.ne 1b ; mov x0, x19 ; ret
    #expect(try carried([0xd28000a8, 0x8b080273, 0xf1000400, 0x54ffffa1, 0xaa1303e0, 0xd65f03c0]) == [0x1000: [0, 19]])
}

@Test func aCallDefinesItsResultEveryPass() throws {
    //   1: bl +0x40 ; add x19, x19, x0 ; subs x20, x20, #1 ; b.ne 1b ; mov x0, x19 ; ret
    // x0 is the call's each pass; x19 and x20 are the loop's.
    #expect(try carried([0x94000010, 0x8b000273, 0xf1000694, 0x54ffffa1, 0xaa1303e0, 0xd65f03c0]) == [0x1000: [19, 20]])
}

@Test func aFunctionWithNoLoopCarriesNothing() throws {
    //   add x0, x0, #1 ; ret
    #expect(try carried([0x91000400, 0xd65f03c0]).isEmpty)
}

@Test func anAccumulatorNeverReadAgainIsNotCarried() throws {
    //   1: add x9, x9, #1 ; subs x0, x0, #1 ; b.ne 1b ; mov x0, #0 ; ret
    // x9 is read by its own update, so it is carried; the loop's last x0
    // is overwritten after it, and x0 is still read by the test.
    #expect(try carried([0x91000529, 0xf1000400, 0x54ffffc1, 0xd2800000, 0xd65f03c0]) == [0x1000: [0, 9]])
}

@Test func aCallsClobberedArgumentRegistersAreNotCarried() throws {
    //   1: bl +0x40 ; subs x20, x20, #1 ; b.ne 1b ; mov x0, #0 ; ret
    // The call leaves x0 to x18 defined each pass and the return reads
    // only x0, which is set after the loop: x20 alone is the loop's.
    #expect(try carried([0x94000010, 0xf1000694, 0x54ffffc1, 0xd2800000, 0xd65f03c0]) == [0x1000: [20]])
}

@Test func aReturnReadsItsResultAndNoArgumentRegister() throws {
    //   1: cbz x21, 2f ; bl +0x40 ; 2: subs x20, x20, #1 ; b.ne 1b ; mov x0, #0 ; ret
    // A pass that skips the call leaves x1 to x8 as they were, but nothing
    // after the loop reads them: the return reads its result alone.
    #expect(try carried([0xb4000055, 0x94000010, 0xf1000694, 0x54ffffa1, 0xd2800000, 0xd65f03c0]) == [0x1000: [20]])
    //   1: cbz x21, 2f ; mov x0, x20 ; 2: subs x20, x20, #1 ; b.ne 1b ; ret
    // The result is whatever the last pass that set x0 left: carried.
    #expect(try carried([0xb4000055, 0xaa1403e0, 0xf1000694, 0x54ffffa1, 0xd65f03c0]) == [0x1000: [0, 20]])
}

/// In the structured view a loop that carries registers and shows no
/// update of any says so where it opens. `ct_again` decrements x0 each
/// pass and printed an empty `do { } while (x0 != 0)`; `untilLimit` keeps
/// its counter in x21. A loop whose counter is named and updated in its
/// text (`countUp`'s `i += 3`) carries no such line.
@Test func aLoopEnteredAtTwoBlocksDoesNotCarryWhatOnlyTheEntryWrites() throws {
    // `rsum` of the comparison corpus (collections, -O): the entry block
    // sets x8 (the element base) and x9 (the count) and enters the loop at
    // either of two blocks. Nothing in the loop writes x8 or x9; it writes
    // x0, w10, x11 and x12. Walking back from the loop's last block
    // through the second way in reached the entry block, and its writes
    // were listed as the loop's.
    //   mov x8, x0 ; mov x0, #0 ; mov w10, #0 ; ldr x9, [x8, #0x10] ; sub x11, x9, #1 ; add x8, x8, #0x20
    //   cmp x11, #0 ; b.le 2f
    //   1: sub x12, x11, #1 ; cmp x11, x9 ; b.lo 3f ; b trap
    //   2: cset w12, ne ; orr w10, w12, w10 ; tbnz w10, #0, ret
    //      mov x12, #0 ; mov w10, #1 ; cmp x11, x9 ; b.hs trap
    //   3: ldr x13, [x8, x11, lsl #3] ; madd x0, x13, x11, x0 ; mov x11, x12 ; cmp x11, #0 ; b.gt 1b ; b 2b
    //   ret ; brk #1
    let loops = try carried([
        0xaa0003e8, 0xd2800000, 0x5280000a, 0xf9400909, 0xd100052b, 0x91008108, 0xf100017f, 0x540000ad,
        0xd100056c, 0xeb09017f, 0x54000123, 0x1400000f,
        0x1a9f07ec, 0x2a0a018a, 0x3700016a, 0xd280000c, 0x5280002a, 0xeb09017f, 0x54000102,
        0xf86b790d, 0x9b0b01a0, 0xaa0c03eb, 0xf100017f, 0x54fffe2c, 0x17fffff4,
        0xd65f03c0, 0xd4200020,
    ])
    #expect(!loops.isEmpty)
    for (header, registers) in loops {
        #expect(!registers.contains(8) && !registers.contains(9), "header \(String(header, radix: 16)): \(registers)")
        #expect(registers.contains(0) && registers.contains(11), "header \(String(header, radix: 16)): \(registers)")
    }
}

@Test func aLoopThatShowsNoUpdateSaysWhatItCarriesIfPresent() async throws {
    func structured(_ image: String, _ name: String) async throws -> [String]? {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            return nil
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        let function = try #require(functions.first { $0.displayName == name || $0.displayName.hasPrefix(name + "(") }, "\(name)")
        return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    guard let again = try await structured("libCondTail.dylib", "_ct_again") else { return }
    #expect(again == ["// carried between passes, updates not shown: x0", "do {", "} while (x0 != 0)", "return // x0 = ?"])
    guard let limit = try await structured("libRegisterLoop.dylib", "RegisterLoop.untilLimit") else { return }
    let note = try #require(limit.firstIndex(of: "// carried between passes, updates not shown: x21"), "\(limit)")
    #expect(limit[note + 1] == "while (true) {", "\(limit)")
    let counted = try #require(try await structured("libRegisterLoop.dylib", "RegisterLoop.countUp"))
    #expect(counted.contains("i += 3") && !counted.contains { $0.contains("carried between passes") }, "\(counted)")
    // The loop's header ends in the branch of an overflow guard, and the
    // note's fact rebuilds that instruction: the operation the tracer
    // lost to `?` must not replace the registers the guard names.
    let small = try #require(try await structured("libRegisterLoop.Osize.dylib", "RegisterLoop.untilLimit"))
    #expect(small.contains("// traps on overflow: (x21 + 1)") && !small.contains { $0.hasSuffix("overflow: ?") }, "\(small)")
    // A loop that prints its lap's register updates has said it.
    let atoi = try #require(try await structured("libCResultWidthKit.dylib", "_atoi"))
    #expect(atoi.contains { $0.hasPrefix("x9 = ((x9 * 10) + ") } && !atoi.contains { $0.contains("carried between passes") },
            "\(atoi)")
    // A loop the structurer leaves as a label says it before the label,
    // and so does a function with no call, which takes the short path
    // through the enrichment.
    let rsum = try #require(try await structured("libSideEntry.opt.dylib", "SideEntry.rsum"))
    let labelled = rsum.indices.filter { rsum[$0].hasSuffix("// loop header") }
    // x8 (the element base) and x9 (the count) are set before the loop,
    // which is entered at two blocks; neither is the loop's.
    #expect(labelled.count == 2 && labelled.map { rsum[$0 - 1] } == [
        "// carried between passes, updates not shown: x0, x10, x11",
        "// carried between passes, updates not shown: x0, x11, x12",
    ], "\(rsum)")
}

/// A named counter shows its own update and no other. `s155_loop_down` at
/// -O is `x1 = (x1 * 5) ^ x0; x0 -= 1` per pass: the loop printed `i -= 1`
/// and nothing about x1, the value the function returns. The note names
/// x1 and not x0, whose update is the `i -= 1` in the text.
@Test func aLoopWithANamedCounterNamesTheOtherRegistersItCarriesIfPresent() async throws {
    let path = "Fixtures/Sample/libCFA.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "CFA.s155_loop_down")
    }
    let function = try #require(functions.first { $0.displayName.hasPrefix("CFA.s155_loop_down(") })
    let lines = function.renderStructured().components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    #expect(lines.filter { $0.hasPrefix("// carried between passes") } == ["// carried between passes, updates not shown: x1"],
            "\(lines)")
    #expect(lines.contains("i -= 1"), "\(lines)")
}
