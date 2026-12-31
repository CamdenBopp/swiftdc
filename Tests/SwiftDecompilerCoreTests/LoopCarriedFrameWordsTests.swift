import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Unoptimized code keeps a loop's counter and accumulator in the frame
/// (`ldr w8, [sp, #0x10]; add w8, w8, #1; str w8, [sp, #0x10]`), and a
/// loop that showed none of their updates named no register as carried,
/// since none is: it read as a loop that computes nothing.

/// entry 0x1000 -> header 0x2000 -> body 0x3000 -> header; header -> exit 0x4000.
/// Each block has 256 instructions, which the accesses are keyed to.
private func carried(_ accesses: [UInt64: FrameAccess]) throws -> [Int64] {
    func block(_ start: UInt64, _ successors: [UInt64]) -> BasicBlock {
        let instructions = (0..<256).map { Instruction(address: start + UInt64($0 * 4), text: "nop") }
        return BasicBlock(startAddress: start, instructions: instructions, successors: successors)
    }
    let blocks = [block(0x1000, [0x2000]), block(0x2000, [0x3000, 0x4000]), block(0x3000, [0x2000]), block(0x4000, [])]
    let loops = LoopCarriedRegisters.loops(blocks: blocks, includingEmpty: true)
    #expect(loops.map(\.header) == [0x2000] && loops.first?.body == [0x2000, 0x3000])
    return LoopCarriedRegisters.carriedFrameWords(blocks: blocks, loops: loops, accesses: accesses)[0x2000] ?? []
}

private func load(_ offset: Int64, _ bytes: Int = 4) -> FrameAccess { FrameAccess(offset: offset, bytes: bytes, isStore: false) }
private func store(_ offset: Int64, _ bytes: Int = 4) -> FrameAccess { FrameAccess(offset: offset, bytes: bytes, isStore: true) }

@Test func aWordLoadedThenStoredInTheBodyIsCarried() throws {
    #expect(try carried([0x3000: load(-0x20), 0x3004: store(-0x20)]) == [-0x20])
    // Two of them, in offset order.
    #expect(try carried([0x3000: load(-0x20), 0x3004: store(-0x20), 0x3008: load(-0x24), 0x300c: store(-0x24)])
        == [-0x24, -0x20])
    // Stored in the body and read only after the loop.
    #expect(try carried([0x3000: store(-0x20), 0x4000: load(-0x20)]) == [-0x20])
}

@Test func aWordStoredBeforeItIsLoadedOnEveryPassIsNotCarried() throws {
    // In one block: the switch's copy of its scrutinee.
    #expect(try carried([0x3000: store(-0x28), 0x3004: load(-0x28)]) == [])
    // Stored in the header, loaded in the body.
    #expect(try carried([0x2000: store(-0x28), 0x3000: load(-0x28)]) == [])
    // Stored and never loaded.
    #expect(try carried([0x3000: store(-0x28)]) == [])
}

@Test func aWordTheBodyOnlyReadsIsNotCarried() throws {
    #expect(try carried([0x1000: store(-0x20), 0x3000: load(-0x20)]) == [])
}

/// More words than one mask holds: seventy counters, each loaded and
/// stored in the body.
@Test func wordsPastTheFirstMaskAreCarried() throws {
    var accesses: [UInt64: FrameAccess] = [:]
    let offsets = (1...70).map { Int64(-8 * $0) }
    for (number, offset) in offsets.enumerated() {
        accesses[0x3000 + UInt64(number * 8)] = load(offset, 8)
        accesses[0x3004 + UInt64(number * 8)] = store(offset, 8)
    }
    #expect(try carried(accesses) == offsets.reversed())
}

/// Two loops, one after the other. The first carries a word the second
/// only reads; the second carries its own.
@Test func aLoopCarriesOnlyWhatItsOwnBodyStores() {
    func block(_ start: UInt64, _ successors: [UInt64]) -> BasicBlock {
        BasicBlock(startAddress: start, instructions: (0..<4).map { Instruction(address: start + UInt64($0 * 4), text: "nop") },
                   successors: successors)
    }
    let blocks = [block(0x1000, [0x2000]), block(0x2000, [0x3000, 0x4000]), block(0x3000, [0x2000]),
                  block(0x4000, [0x5000]), block(0x5000, [0x6000, 0x7000]), block(0x6000, [0x5000]), block(0x7000, [])]
    let loops = LoopCarriedRegisters.loops(blocks: blocks, includingEmpty: true)
    #expect(loops.map(\.header) == [0x2000, 0x5000])
    let accesses: [UInt64: FrameAccess] = [
        0x3000: load(-0x20), 0x3004: store(-0x20),
        0x6000: load(-0x20), 0x6004: load(-0x30), 0x6008: store(-0x30),
    ]
    #expect(LoopCarriedRegisters.carriedFrameWords(blocks: blocks, loops: loops, accesses: accesses)
        == [0x2000: [-0x20], 0x5000: [-0x30]])
}

/// A store of part of a word neither defines the word nor leaves it.
@Test func aWordAccessedAtTwoWidthsIsLeftOut() throws {
    #expect(try carried([0x3000: load(-0x20), 0x3004: store(-0x20), 0x3008: store(-0x20, 8)]) == [])
    #expect(try carried([0x3000: load(-0x20), 0x3004: store(-0x20), 0x3008: store(-0x1e, 1)]) == [])
    // A neighbour that does not overlap changes nothing.
    #expect(try carried([0x3000: load(-0x20), 0x3004: store(-0x20), 0x3008: store(-0x1c)]) == [-0x20])
}

private func loopNotes(_ name: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libLoopFrame.O0.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return nil
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName == name })
    return function.renderStructured().components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("// carried between passes") }
}

/// loopframe.c at -O0. lf_fold keeps `i` and `acc` in the frame; the
/// scrutinee's copy is stored before it is loaded and is not named.
@Test func aLoopNamesTheFrameWordsItCarriesIfPresent() async throws {
    guard let notes = try await loopNotes("_lf_fold") else { return }
    #expect(notes == ["// carried between passes, updates not shown: local_24, local_20"])
}

/// lf_pass hands `&acc` to a call, so the stores to `acc` are printed
/// (`mem32[local_20] = …`): only the counter's updates are not shown.
@Test func aWordWhoseStoresArePrintedIsNotNamedIfPresent() async throws {
    guard let notes = try await loopNotes("_lf_pass") else { return }
    #expect(notes == ["// carried between passes, updates not shown: local_24"])
}
