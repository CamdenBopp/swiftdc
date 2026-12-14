import Foundation
import Testing
@testable import SwiftDecompilerCore

private let leafAwaitFixture = "Fixtures/Sample/libAsyncLeafAwait.dylib"
private let leafSlotFixture = "Fixtures/Sample/libAwaitLeafSlot.opt.dylib"

/// The machine's answer for the authored chains: the child handed the
/// caller's slot address changes it to 11; the child that writes only its
/// own stack and context leaves the entry's 7.
@Test func nativeLeafChildrenReachOrMissTheCallerSlotIfPresent() throws {
    guard FileManager.default.fileExists(atPath: leafAwaitFixture) else { return }
    let library = try #require(dlopen(leafAwaitFixture, RTLD_NOW | RTLD_LOCAL))
    defer { dlclose(library) }
    typealias Adapter = @convention(c) (UnsafeMutablePointer<UInt64>) -> UInt64
    func run(_ name: String) throws -> (UInt64, UInt64) {
        let adapter = try unsafeBitCast(#require(dlsym(library, "async_leaf_await_run_" + name)), to: Adapter.self)
        var context: [UInt64] = [0, 0, 3, 0]
        let result = context.withUnsafeMutableBufferPointer { adapter($0.baseAddress!) }
        return (result, context[2])
    }
    #expect(try run("handed") == (11, 11))
    #expect(try run("stacked") == (7, 7))
}

/// async_leaf_await.s: each resume funclet passes slot 16 to `observe`. The
/// entry stored 7 there. Across `stackWrite`, which writes only its own
/// stack and its own context, the slot is the entry's 7. Across a child
/// that stores through the pointer it was handed, or zeroes it with
/// `dc zva`, nothing is named. A store into the fresh child context keeps
/// the slot; one below it, or one of the context pointer past the child's
/// header, does not. A resume funclet's write to its own context, while x22
/// still holds the child's, keeps the slot only inside the context size its
/// one async function pointer record gives. Every way in is held to it.
@Test func aLeafChildKeepsTheCallersSlotOnlyWhenItWritesNothingElseIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: leafAwaitFixture) else { return }
    let image = try BinaryLoader.load(path: leafAwaitFixture)
    let listing = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: leafAwaitFixture)
    }
    let filtered = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: leafAwaitFixture, functionFilter: "AsyncLeafAwait")
    }
    let streamed = await withStableDependencies {
        await Disassembler(preset: .default).disassembleStreaming(machO: image, transform: { $0 })
    }
    for (way, functions) in [("listing", listing), ("filtered", filtered), ("streamed", streamed)] {
        for (symbol, kept) in [("_$s14AsyncLeafAwait6handedSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait7stackedSiyYaFTQ0_", true),
                               ("_$s14AsyncLeafAwait6zeroedSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait6insideSiyYaFTQ0_", true),
                               ("_$s14AsyncLeafAwait5belowSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait5spillSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait6withinSiyYaFTQ0_", true),
                               ("_$s14AsyncLeafAwait4pastSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait5aheadSiyYaFTQ0_", false),
                               ("_$s14AsyncLeafAwait5twiceSiyYaFTQ0_", false)] {
            let resume = try #require(functions.first { $0.symbol == symbol }, "\(way): \(symbol)")
            for text in [resume.render(), resume.renderPseudo(), resume.renderStructured()] {
                // A declined slot is exactly unknown, not another value.
                #expect(observedArguments(text) == (kept ? ["7"] : ["?"]), "\(way): \(text)")
            }
        }
    }
}

/// The leaf test on the authored children directly, with each condition
/// broken in a control: an outgoing call, a store below slot 16 of its own
/// context, a read of the Parent word, a copy of x22, a return not through
/// ResumeParent, and a store through a register other than x22 or sp.
@Test func aLeafCalleeWritesOnlyItsOwnContextAndStack() throws {
    func leaf(_ words: [UInt32]) throws -> Bool {
        let engine = try #require(CapstoneEngine())
        let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let decoded = engine.disassemble(data, address: 0x1000)
        try #require(decoded.count == words.count)
        let instructions = decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
        let function = DisassembledFunction(symbol: "_child", demangledName: nil, startAddress: 0x1000,
                                            instructions: instructions, source: .address)
        return Disassembler.isLeafAsyncCallee(function, index: .empty)
    }
    let movX10 = UInt32(0xD280_016A)          // mov x10, #11
    let ret = [UInt32(0xF940_06C1), 0xD61F_0020]  // ldr x1, [x22, #8]; br x1
    #expect(try leaf([movX10, 0xF9000ACA] + ret))          // str x10, [x22, #16]
    #expect(try leaf([0xF81F0FFE, movX10, 0xF84107FE] + ret))  // str x30, [sp, #-16]!; ldr x30, [sp], #16
    #expect(try !leaf([movX10, 0xF900000A] + ret))         // str x10, [x0]
    #expect(try !leaf([0xD50B7420] + ret))                 // dc zva, x0
    #expect(try !leaf([movX10, 0xF90006CA] + ret))         // str x10, [x22, #8]
    #expect(try !leaf([0xF94002C9] + ret))                 // ldr x9, [x22]
    #expect(try !leaf([0xAA1603E0] + ret))                 // mov x0, x22
    #expect(try !leaf([0x9400_0000] + ret))                // bl .
    #expect(try !leaf([0xF9400AC1, 0xD61F0020]))           // ldr x1, [x22, #16]; br x1
    #expect(try !leaf([0x1400_0400] + ret))                // b 0x2000, outside the body
    #expect(try leaf([0x1400_0001] + ret))                 // b 0x1004, inside it
    // -O interleaves the result: ldr x1, [x22, #8]; add x0, x0, #1; br x1.
    let load = UInt32(0xF940_06C1), br = UInt32(0xD61F_0020)
    #expect(try leaf([load, 0x9100_0400, br]))
    #expect(try !leaf([load, 0xAA00_03E1, br]))            // mov x1, x0 between
    #expect(try !leaf([load, 0x1100_0401, br]))            // add w1, w0, #1 between
    #expect(try !leaf([0xB940_0AC1, br]))                  // ldr w1, [x22, #8]
    #expect(try !leaf([0xF940_0401, br]))                  // ldr x1, [x0, #8]
    #expect(try !leaf([0xB400_0060, load, 0x9100_0400, br]))  // cbz x0 to the br
    #expect(try !leaf([0xB400_0040, load, 0x9100_0400, br]))  // cbz x0 past the load
    #expect(try !leaf([load, 0xB400_0040, 0x9100_0400, br]))  // a branch between, to the br
    #expect(try leaf([0xD503_201F, load, 0xB4FF_FFC0, br]))  // cbz x0 back before the load
}

/// libAwaitLeafSlot.opt.dylib: at -O every chain awaits a leaf. Neither the
/// child header stores, nor the frame record's context word, nor the await
/// of a leaf declines a chain, nor carry's first resume funclet storing the
/// awaited result to its own slot 24 while x22 holds the child's context:
/// its record gives a 48-byte context.
@Test func awaitsOfLeavesDeclineNoChainIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: leafSlotFixture) else { return }
    let image = try BinaryLoader.load(path: leafSlotFixture)
    let listing = ProbeRecorder()
    let functions = try await withStableDependencies {
        try await Probe.recording(listing) {
            try await Disassembler(preset: .default).disassemble(path: leafSlotFixture)
        }
    }
    let filtered = ProbeRecorder()
    _ = try await withStableDependencies {
        try await Probe.recording(filtered) {
            try await Disassembler(preset: .default).disassemble(path: leafSlotFixture, functionFilter: "AwaitLeafSlot")
        }
    }
    let streamed = ProbeRecorder()
    _ = await withStableDependencies {
        await Probe.recording(streamed) {
            await Disassembler(preset: .default).disassembleStreaming(machO: image, transform: { $0 })
        }
    }
    let symbols = Dictionary(functions.map { ($0.startAddress, $0.symbol ?? "") }, uniquingKeysWith: { a, _ in a })
    for (way, recorder) in [("listing", listing), ("filtered", filtered), ("streamed", streamed)] {
        let declines = recorder.records.filter { $0.event == .contextEscapeUnknown }.map { record -> String in
            let reason: String = if case .label(let label)? = record["reason"] { label } else { "?" }
            return "\(record.function.flatMap { symbols[$0.start] } ?? "?") \(reason)"
        }
        #expect(declines.isEmpty, "\(way): \(declines)")
    }
}

/// A resume funclet's frame record: the save of x22, an update of the
/// same word with the context loaded from the Parent word, a pop that
/// moves sp, and the epilogue. The save and the 64-bit update are the
/// record's stores. A 32-bit store does not write the whole word, and a
/// store through x29 after the epilogue restores it writes the caller's
/// frame. A computed frame address declines the record.
@Test func theFrameRecordsStoresStopAtTheEpilogue() throws {
    func instructions(_ words: [UInt32]) throws -> [Instruction] {
        let engine = try #require(CapstoneEngine())
        let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let decoded = engine.disassemble(data, address: 0x1000)
        try #require(decoded.count == words.count)
        return decoded.map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail)
        }
    }
    let prologue: [UInt32] = [
        0xB244_03BD,  // orr x29, x29, #0x1000000000000000
        0xD100_83FF,  // sub sp, sp, #0x20
        0xA901_7BFD,  // stp x29, x30, [sp, #0x10]
        0xF900_07F6,  // str x22, [sp, #0x8]          0x100c
        0x9100_43FD,  // add x29, sp, #0x10
        0xF940_02C8,  // ldr x8, [x22]
        0xF81F_83A8,  // stur x8, [x29, #-0x8]        0x1018
        0xB81F_83A8,  // stur w8, [x29, #-0x8]
        0xF842_07F3,  // ldr x19, [sp], #0x20
        0xA941_7BFD,  // ldp x29, x30, [sp, #0x10]
        0xF81F_83A9,  // stur x9, [x29, #-0x8]
    ]
    let ret: UInt32 = 0xD65F_03C0
    let body = try instructions(prologue + [ret])
    #expect(AsyncContextEscapes.frameRecordSave(in: body) == 0x100c)
    #expect(AsyncContextEscapes.frameRecordStores(in: body) == [0x100c, 0x1018])
    let computed = try instructions(prologue + [0x9100_23E0, ret])  // add x0, sp, #0x8
    #expect(AsyncContextEscapes.frameRecordSave(in: computed) == nil)
    #expect(AsyncContextEscapes.frameRecordStores(in: computed).isEmpty)
}

/// The machine's answer for AwaitLeafSlot's carry: leafVal(x) is 3x, so
/// carry(7) is 22 and carry(19) is 58. A Swift test runs in a task, so the
/// async function pointer record is called directly.
@Test func nativeCarryReturnsTheAwaitedResultPlusOneIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: leafSlotFixture) else { return }
    let library = try #require(dlopen(leafSlotFixture, RTLD_NOW | RTLD_LOCAL))
    defer { dlclose(library) }
    typealias Carry = @convention(thin) (Int) async -> Int
    let carry = try unsafeBitCast(#require(dlsym(library, "$s13AwaitLeafSlot5carryyS2iYaFTu")), to: Carry.self)
    #expect(await carry(7) == 22)
    #expect(await carry(19) == 58)
}

/// carry's first resume funclet stores the awaited result to slot 24 and
/// its second loads it back and returns it plus 1. The second is entered
/// only from the first's await of sink(), a leaf, so the slot it reads is
/// the one the first stored: `return (awaited1 + 1)`. One function at a
/// time recovers no chain and claims nothing.
@Test func aSlotAResumeFuncletStoresReachesTheNextIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: leafSlotFixture) else { return }
    let image = try BinaryLoader.load(path: leafSlotFixture)
    let listing = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: leafSlotFixture)
    }
    let filtered = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: leafSlotFixture, functionFilter: "carry")
    }
    let streamed = await withStableDependencies {
        await Disassembler(preset: .default).disassembleStreaming(machO: image, transform: { $0 })
    }
    let each = await withStableDependencies {
        await Disassembler(preset: .default).analyzeEachFunction(at: Set(listing.map(\.startAddress)), in: image, transform: { $0 })
    }
    for (way, functions) in [("listing", listing), ("filtered", filtered), ("streamed", streamed), ("each", Array(each.values))] {
        let resume = try #require(functions.first { $0.symbol == "_$s13AwaitLeafSlot5carryyS2iYaFTQ1_" }, "\(way)")
        for text in [resume.render(), resume.renderPseudo(), resume.renderStructured()] {
            if way == "each" {
                #expect(!text.contains("awaited1") && !text.contains("return ("), "\(way): \(text)")
            } else {
                #expect(text.contains("return (awaited1 + 1)"), "\(way): \(text)")
            }
        }
    }
}

/// AwaitLeafSlot's viaInc awaits leafInc, whose ResumeParent load is
/// interleaved with its result (`ldr x1, [x22, #8]; add x0, x0, #1; br x1`).
/// It is still a leaf, so the chain is carried: viaInc(5) is 12 natively,
/// and its last funclet returns the awaited result times 2 (`<< 1`).
@Test func anInterleavedResumeParentLoadIsStillALeafIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: leafSlotFixture) else { return }
    let library = try #require(dlopen(leafSlotFixture, RTLD_NOW | RTLD_LOCAL))
    defer { dlclose(library) }
    typealias Entry = @convention(thin) (Int) async -> Int
    let viaInc = try unsafeBitCast(#require(dlsym(library, "$s13AwaitLeafSlot6viaIncyS2iYaFTu")), to: Entry.self)
    #expect(await viaInc(5) == 12)
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: leafSlotFixture)
    }
    let resume = try #require(functions.first { $0.symbol == "_$s13AwaitLeafSlot6viaIncyS2iYaFTQ1_" })
    for text in [resume.render(), resume.renderPseudo(), resume.renderStructured()] {
        #expect(text.contains("return (awaited1 << 1)"), Comment(rawValue: text))
    }
}
