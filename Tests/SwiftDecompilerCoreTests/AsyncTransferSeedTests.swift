import Darwin
import Foundation
import Testing
@testable import SwiftDecompilerCore

private let childSeedFixture = "Fixtures/Sample/libAsyncChildSeed.dylib"

private func seedBranch(from: UInt64, to: UInt64, link: Bool) -> UInt32 {
    (link ? 0x94000000 : 0x14000000) | (UInt32(truncatingIfNeeded: (Int64(to) - Int64(from)) >> 2) & 0x03ffffff)
}

/// `adr x<register>, target` at `pc`, for a target above it.
private func seedADR(_ register: UInt32, at pc: UInt64, to target: UInt64) -> UInt32 {
    let delta = UInt32(truncatingIfNeeded: target - pc)
    return 0x10000000 | register | (delta & 3) << 29 | ((delta >> 2) & 0x7ffff) << 5
}

// mov x8, #7; str x8, [x22, #16]: the entry's one store to slot 16.
private let storeSeven: [UInt32] = [0xd28000e8, 0xf9000ac8]
// ldr x0, [x22, #16]; ldr x1, [x22, #8]; br x1
private let returnSlot: [UInt32] = [0xf9400ac0, 0xf94006c1, 0xd61f0020]

/// The chain rooted at 0x1000, its index, and the slots each resume funclet
/// is seeded with. Analysis seams, not complete native async functions.
private func seedChain(
    _ bodies: [UInt64: [UInt32]], names: [UInt64: String],
    awaitReturns: [UInt64] = [], continuations: [UInt64] = [], expecting chain: [UInt64],
    recorder: ProbeRecorder? = nil
) throws -> (index: AsyncFuncletIndex, slots: [UInt64: [Int: AbstractValue]]) {
    let engine = try #require(CapstoneEngine())
    var raw: [UInt64: DisassembledFunction] = [:]
    for (address, words) in bodies {
        let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } }
        let decoded = engine.disassemble(Data(bytes), address: address)
        try #require(decoded.count == words.count)
        raw[address] = DisassembledFunction(
            symbol: address == 0x1000 ? "entry" : "f\(address)",
            demangledName: address == 0x1000 ? "M.entry() async -> Swift.Int" : nil,
            startAddress: address,
            instructions: decoded.map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                            branchTarget: $0.branchTarget, detail: $0.detail)
            }, source: .address)
    }
    let index = AsyncFuncletIndex.build(
        hints: .init(entries: [0x1000], awaitReturns: awaitReturns, continuations: continuations),
        functionStarts: Set(raw.keys), instructions: { raw[$0]?.instructions ?? [] },
        nameOf: { names[$0] })
    try #require(index.chains[0x1000] == chain)
    let functions = raw.mapValues { function in
        index.info(for: function.startAddress, parentName: { raw[$0]?.displayName })
            .map(function.attachingAsyncFunclet) ?? function
    }
    func slots() -> [UInt64: [Int: AbstractValue]] {
        Disassembler().asyncChainSlots(index: index, function: { functions[$0] },
            enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
    }
    guard let recorder else { return (index, slots()) }
    return (index, Probe.recording(recorder) { slots() })
}

private func hopChain(recorder: ProbeRecorder? = nil) throws -> (index: AsyncFuncletIndex, slots: [UInt64: [Int: AbstractValue]]) {
    // adr x0, resume; b swift_task_switch
    try seedChain([
        0x1000: storeSeven + [seedADR(0, at: 0x1008, to: 0x2000), seedBranch(from: 0x100c, to: 0x4000, link: false)],
        0x2000: returnSlot,
    ], names: [0x4000: "swift_task_switch"], continuations: [0x2000], expecting: [0x1000, 0x2000], recorder: recorder)
}

private func waitChain(recorder: ProbeRecorder? = nil) throws -> (index: AsyncFuncletIndex, slots: [UInt64: [Int: AbstractValue]]) {
    // adr x2, resume; b swift_task_future_wait: the wait's resume function
    // travels in x2, and its result buffer in x0 is whatever the caller holds.
    try seedChain([
        0x1000: storeSeven + [seedADR(2, at: 0x1008, to: 0x2000), seedBranch(from: 0x100c, to: 0x4000, link: false)],
        0x2000: returnSlot,
    ], names: [0x4000: "swift_task_future_wait"], continuations: [0x2000], expecting: [0x1000, 0x2000],
       recorder: recorder)
}

private func awaitChain() throws -> (index: AsyncFuncletIndex, slots: [UInt64: [Int: AbstractValue]]) {
    // bl swift_task_alloc; adr x8, resume; bl header; b child, where header is
    // `stp x22, x8, [x0]; mov x22, x0; ret`: the entry neither stores nor
    // copies its context, and the child still receives it as its Parent word.
    try seedChain([
        0x1000: storeSeven + [
            seedBranch(from: 0x1008, to: 0x4000, link: true), seedADR(8, at: 0x100c, to: 0x2000),
            seedBranch(from: 0x1010, to: 0x3000, link: true), seedBranch(from: 0x1014, to: 0x5000, link: false),
        ],
        0x2000: [0xd65f03c0],
        0x3000: [0xa9002016, 0xaa0003f6, 0xd65f03c0],
    ], names: [0x4000: "swift_task_alloc", 0x5000: "M.child() async -> Swift.Int"],
       awaitReturns: [0x2000], expecting: [0x1000, 0x2000])
}

/// Control: nothing else runs on the task across an executor hop, so the
/// value the entry stored is the value its continuation reads.
@Test func anExecutorHopKeepsTheEntrySlotSeed() throws {
    let chain = try hopChain()
    #expect(chain.index.transfers[0x1000]?.map(\.kind) == [.executorHop])
    #expect(chain.slots[0x2000]?[16] == .immediate(7))
}

/// A runtime wait completes into the buffer its caller passed, which nothing
/// here proves is outside the context.
@Test func aRuntimeWaitDeclinesTheEntrySlotSeed() throws {
    let chain = try waitChain()
    #expect(chain.index.transfers[0x1000]?.map(\.kind) == [.runtimeWait("swift_task_future_wait")])
    #expect(chain.slots[0x2000]?[16] == nil)
}

/// An awaited callee reaches its caller's context through its own Parent
/// word, whatever the caller itself stored or copied.
@Test func anAwaitedCalleeDeclinesTheEntrySlotSeed() throws {
    let chain = try awaitChain()
    #expect(chain.index.transfers[0x1000]?.map(\.kind) == [.awaitCall])
    #expect(chain.slots[0x2000]?[16] == nil)
}

/// The seed is the value at the entry's suspension, and every later funclet
/// of the chain receives it: a transfer out of any of them counts.
@Test func aLaterFuncletsRuntimeWaitDeclinesTheWholeChain() throws {
    let chain = try seedChain([
        0x1000: storeSeven + [seedADR(0, at: 0x1008, to: 0x2000), seedBranch(from: 0x100c, to: 0x4000, link: false)],
        0x2000: [seedADR(2, at: 0x2000, to: 0x3000), seedBranch(from: 0x2004, to: 0x5000, link: false)],
        0x3000: returnSlot,
    ], names: [0x4000: "swift_task_switch", 0x5000: "swift_task_future_wait"],
       continuations: [0x2000, 0x3000], expecting: [0x1000, 0x2000, 0x3000])
    #expect(chain.index.transfers[0x1000]?.map(\.kind) == [.executorHop])
    #expect(chain.index.transfers[0x2000]?.map(\.kind) == [.runtimeWait("swift_task_future_wait")])
    #expect(chain.slots[0x2000]?[16] == nil)
    #expect(chain.slots[0x3000]?[16] == nil)
}

/// The decline names its cause and its site, once per chain; a chain of
/// hops records none.
@Test func anUnprovedTransferIsRecordedAtItsSite() throws {
    func declines(_ recorder: ProbeRecorder) -> [UInt64?] {
        recorder.records.filter {
            $0.event == .contextEscapeUnknown && $0["reason"] == .label("unproved-transfer-effect")
        }.map(\.address)
    }
    let waited = ProbeRecorder()
    _ = try waitChain(recorder: waited)
    #expect(declines(waited) == [0x100c])
    let hopped = ProbeRecorder()
    _ = try hopChain(recorder: hopped)
    #expect(declines(hopped).isEmpty)
    #expect(hopped.count(of: .slotProven) == 1)
}

/// The machine's answer for the two authored chains: the child that follows
/// its Parent word changes the caller's slot 16 to 11 before the resume
/// funclet reads it; the child that writes its own context leaves it 7.
@Test func nativeAwaitedChildrenReachOrMissTheCallerSlotIfPresent() throws {
    guard FileManager.default.fileExists(atPath: childSeedFixture) else { return }
    let library = try #require(dlopen(childSeedFixture, RTLD_NOW | RTLD_LOCAL))
    defer { dlclose(library) }
    typealias Adapter = @convention(c) (UnsafeMutablePointer<UInt64>) -> UInt64
    func run(_ name: String) throws -> (UInt64, UInt64) {
        let adapter = try unsafeBitCast(#require(dlsym(library, "async_child_seed_run_" + name)), to: Adapter.self)
        var context: [UInt64] = [0, 0, 3, 0]
        let result = context.withUnsafeMutableBufferPointer { adapter($0.baseAddress!) }
        return (result, context[2])
    }
    #expect(try run("followed") == (11, 11))
    #expect(try run("disjoint") == (7, 7))
}

/// async_child_seed.s: each resume funclet passes slot 16 to `observe`. The
/// entry stored 7 there. Across `parentWrite`, which follows its Parent
/// word, nothing is named. Across `ownWrite`, a leaf that writes only its
/// own context, and across the executor hop, the slot is the entry's 7. Every way in is held
/// to it: the whole image, a filter, the streamed image and one function at
/// a time.
@Test func anAwaitedChildsSlotIsNotTheEntrysStoreIfPresent() async throws {
    guard FileManager.default.fileExists(atPath: childSeedFixture) else { return }
    let image = try BinaryLoader.load(path: childSeedFixture)
    let listing = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: childSeedFixture)
    }
    let filtered = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: childSeedFixture, functionFilter: "AsyncChildSeed")
    }
    let streamed = await withStableDependencies {
        await Disassembler(preset: .default).disassembleStreaming(machO: image, transform: { $0 })
    }
    let each = await withStableDependencies {
        await Disassembler(preset: .default).analyzeEachFunction(at: Set(listing.map(\.startAddress)), in: image, transform: { $0 })
    }
    for (way, functions) in [("listing", listing), ("filtered", filtered), ("streamed", streamed), ("each", Array(each.values))] {
        for (symbol, kept) in [("_$s14AsyncChildSeed8followedSiyYaFTQ0_", false),
                               ("_$s14AsyncChildSeed8disjointSiyYaFTQ0_", true),
                               ("_$s14AsyncChildSeed6hoppedSiyYaFTY0_", true)] {
            let resume = try #require(functions.first { $0.symbol == symbol }, "\(way): \(symbol)")
            for text in [resume.render(), resume.renderPseudo(), resume.renderStructured()] {
                // One function at a time recovers no suspension edges, so
                // no chain and no seed: the hop's 7 is not claimed there.
                // A declined slot is exactly unknown, not another value.
                #expect(observedArguments(text) == (kept && way != "each" ? ["7"] : ["?"]), "\(way): \(text)")
            }
        }
    }
}

/// What each `observe(…)` in a render is passed: `observe(7)`, `observe(?)`.
/// A listing's call line names the callee's signature, `observe(Swift.Int)`,
/// and the argument in its `args(…)` note.
func observedArguments(_ text: String) -> Set<String> {
    func parenthesized(after marker: String, in line: Substring) -> [String] {
        line.components(separatedBy: marker).dropFirst().compactMap { rest in
            rest.firstIndex(of: ")").map { String(rest[..<$0]) }
        }
    }
    return Set(text.split(separator: "\n").flatMap { line -> [String] in
        let named = parenthesized(after: ".observe(", in: line)
        guard named.contains("Swift.Int") else { return named }
        return named.filter { $0 != "Swift.Int" } + parenthesized(after: "args(", in: line)
    })
}

// adr x0, 0x2000; b swift_task_switch: the entry hops to its continuation.
private let hopToSecond: [UInt32] = [seedADR(0, at: 0x1000, to: 0x2000), seedBranch(from: 0x1004, to: 0x4000, link: false)]
// mov x8, #9; str x8, [x22, #24]
private let storeNineAt24: [UInt32] = [0xd2800128, 0xf9000ec8]
// ldr x0, [x22, #24]; ldr x1, [x22, #8]; br x1
private let return24: [UInt32] = [0xf9400ec0, 0xf94006c1, 0xd61f0020]

/// A three-funclet chain of executor hops. The second funclet runs `body`,
/// then hops to the third (`adr x0, 0x3000; b swift_task_switch`) unless
/// `body` ends in its own transfer; the third runs `third`.
private func carryChain(_ body: [UInt32], hops: Bool = true, third: [UInt32] = return24,
                        recorder: ProbeRecorder? = nil) throws -> (index: AsyncFuncletIndex, slots: [UInt64: [Int: AbstractValue]]) {
    let tail = UInt64(0x2000 + body.count * 4)
    let second = body + (hops ? [seedADR(0, at: tail, to: 0x3000), seedBranch(from: tail + 4, to: 0x4000, link: false)] : [])
    return try seedChain([0x1000: hopToSecond, 0x2000: second, 0x3000: third],
        names: [0x4000: "swift_task_switch", 0x5000: "swift_task_future_wait"],
        continuations: [0x2000, 0x3000], expecting: [0x1000, 0x2000, 0x3000], recorder: recorder)
}

/// A slot a resume funclet stores reaches the funclet entered only from its
/// suspension: the third reads the second's 9. The second is entered before
/// the store, so it is not seeded with it, and the context word the hop
/// leaves in slot 8 is not a portable value.
@Test func aResumeFuncletsStoreReachesTheFuncletItSuspendsInto() throws {
    let recorder = ProbeRecorder()
    let chain = try carryChain(storeNineAt24, recorder: recorder)
    #expect(chain.index.funclets[0x3000]?.predecessor == 0x2000)
    #expect(chain.slots[0x3000] == [24: .immediate(9)])
    #expect(chain.slots[0x2000] == nil)
    #expect(recorder.records.filter { $0.event == .slotProven }.map(\.function?.start) == [0x3000])
}

/// The carry follows the chain funclet by funclet. The entry stores 7 to
/// slot 24 and the second funclet stores 9 over it: two stores, so no
/// chain-wide slot, yet the second is entered holding the entry's 7, and
/// the 9 reaches the fourth through a third that does not touch the slot.
@Test func aCarriedSlotHoldsFromEachStoreToTheNext() throws {
    let entry: [UInt32] = [0xd28000e8, 0xf9000ec8, seedADR(0, at: 0x1008, to: 0x2000),
                           seedBranch(from: 0x100c, to: 0x4000, link: false)]
    // ldr x9, [x22, #24]; mov x8, #9; str x8, [x22, #24]; adr x0, 0x3000; b swift_task_switch
    let second: [UInt32] = [0xf9400ec9] + storeNineAt24 + [seedADR(0, at: 0x200c, to: 0x3000),
                                                           seedBranch(from: 0x2010, to: 0x4000, link: false)]
    let third: [UInt32] = [seedADR(0, at: 0x3000, to: 0x6000), seedBranch(from: 0x3004, to: 0x4000, link: false)]
    let chain = try seedChain([0x1000: entry, 0x2000: second, 0x3000: third, 0x6000: return24],
        names: [0x4000: "swift_task_switch"], continuations: [0x2000, 0x3000, 0x6000],
        expecting: [0x1000, 0x2000, 0x3000, 0x6000])
    #expect(chain.slots[0x2000]?[24] == .immediate(7))
    #expect(chain.slots[0x3000]?[24] == .immediate(9))
    #expect(chain.slots[0x6000]?[24] == .immediate(9))
}

/// Each condition the carry keeps: a frame address is not a value the next
/// funclet can name; a store on one path only does not hold at the
/// suspension; a runtime wait out of the storing funclet may complete into
/// the context. Every one leaves the slot exactly unknown.
@Test func aResumeFuncletsStoreIsCarriedOnlyWhenProven() throws {
    // mov x8, sp; str x8, [x22, #24]
    #expect(try carryChain([0x910003e8, 0xf9000ec8]).slots[0x3000]?[24] == nil)
    // cbz x1, 0x200c; mov x8, #9; str x8, [x22, #24]
    #expect(try carryChain([0xb4000061] + storeNineAt24).slots[0x3000]?[24] == nil)
    // adr x2, 0x3000; b swift_task_future_wait
    let waited = try carryChain(storeNineAt24 + [seedADR(2, at: 0x2008, to: 0x3000),
                                                 seedBranch(from: 0x200c, to: 0x5000, link: false)], hops: false)
    #expect(waited.index.transfers[0x2000]?.map(\.kind) == [.runtimeWait("swift_task_future_wait")])
    #expect(waited.slots[0x3000]?[24] == nil)
}

/// A loop: the third funclet stores 5 and hops back to the second, so the
/// second is entered from two sites and has no one predecessor. It takes
/// no carried slot (from the entry, slot 24 holds nothing yet). The third
/// is still entered only from the second, after its 9.
@Test func aFuncletEnteredFromTwoSitesTakesNoCarriedSlot() throws {
    // mov x8, #5; str x8, [x22, #24]; adr x0, 0x2000; b swift_task_switch
    let back: [UInt32] = [0xd28000a8, 0xf9000ec8, 0x10ff7fc0, seedBranch(from: 0x300c, to: 0x4000, link: false)]
    let chain = try carryChain([0xf9400ec9] + storeNineAt24, third: back)  // ldr x9, [x22, #24] first
    #expect(chain.index.funclets[0x2000]?.predecessor == nil)
    #expect(chain.slots[0x2000]?[24] == nil)
    #expect(chain.slots[0x3000]?[24] == .immediate(9))
}
