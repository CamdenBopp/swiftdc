import Foundation

/// The general registers a loop carries from one pass to the next: live
/// into its header and written in its body.
///
/// A register the body writes whose value at the top of a pass is read
/// later, in the loop or after it, holds something the loop computes: a
/// counter, an accumulator. Where no statement shows that write, the loop
/// reads as if it computed nothing (`acc += 1` inside a `switch` in a
/// loop left an empty arm). This says which registers those are, by
/// liveness over the function's blocks, so a view can say what it does
/// not show. It proves nothing about values.
///
/// Liveness is the standard backward problem over x0 to x28. What an
/// instruction reads and writes comes from its operands; the rest is the
/// calling convention, taken generously on the read side so that a
/// carried register is never missed:
/// - a call leaves x0 to x18 defined. What it reads is not known, and is
///   taken as nothing: read generously, every loop with a call carried x0
///   to x8, whatever the loop did. A value the loop hands to a call is in
///   the call's own statement;
/// - a return reads x0 and x19 to x28: the result and the registers the
///   caller owns. Read as x0 to x8, every loop with a call carried the
///   argument registers the call clobbers, to a return that reads none;
/// - a branch that leaves the function reads x0 to x8 and x19 to x28;
/// - an instruction with no decoded detail reads every register.
enum LoopCarriedRegisters {
    private static let all: UInt32 = (1 << 29) - 1
    private static let arguments: UInt32 = (1 << 9) - 1                       // x0...x8
    private static let calleeSaved: UInt32 = all & ~((1 << 19) - 1)           // x19...x28
    private static let callerSaved: UInt32 = (1 << 19) - 1                    // x0...x18

    private static func mask(_ keys: Set<String>) -> UInt32 {
        var bits: UInt32 = 0
        for key in keys where key.hasPrefix("x") {
            if let number = Int(key.dropFirst()), number <= 28 { bits |= 1 << UInt32(number) }
        }
        return bits
    }

    /// What one instruction reads before it writes, and what it writes.
    private static func effect(of insn: Instruction, leavesFunction: Bool) -> (reads: UInt32, writes: UInt32) {
        guard let detail = insn.detail else { return (all, 0) }
        var reads = mask(detail.readRegisterKeys), writes = mask(detail.writtenRegisterKeys)
        switch insn.controlFlow {
        case .call:
            writes |= callerSaved
        case .return:
            reads |= 1 | calleeSaved
        case .branch where leavesFunction:
            reads |= arguments | calleeSaved
        default:
            break
        }
        return (reads, writes)
    }

    /// A loop: its header, the registers it carries in number order, and
    /// the blocks of its body by start address.
    struct Loop: Equatable {
        let header: UInt64
        let registers: [Int]
        let body: Set<UInt64>
    }

    /// Each loop header's carried registers, in number order. A header
    /// with none is absent.
    static func byHeader(blocks: [BasicBlock]) -> [UInt64: [Int]] {
        Dictionary(uniqueKeysWithValues: loops(blocks: blocks).map { ($0.header, $0.registers) })
    }

    /// The loops that carry a register, in header order; with
    /// `includingEmpty`, every loop.
    static func loops(blocks: [BasicBlock], includingEmpty: Bool = false) -> [Loop] {
        guard let entry = blocks.first?.startAddress else { return [] }
        var blockByStart: [UInt64: BasicBlock] = [:]
        for block in blocks where blockByStart[block.startAddress] == nil { blockByStart[block.startAddress] = block }
        func successors(_ block: BasicBlock) -> [UInt64] { block.successors.filter { blockByStart[$0] != nil } }

        // Per block: what it reads before writing, and what it writes.
        var use: [UInt64: UInt32] = [:], def: [UInt64: UInt32] = [:]
        for block in blocks {
            var reads: UInt32 = 0, writes: UInt32 = 0
            let inside = !successors(block).isEmpty
            for insn in block.instructions {
                // A branch with no successor in the function leaves it.
                let leaves = insn.controlFlow == .branch && insn.address == block.instructions.last?.address && !inside
                let effect = effect(of: insn, leavesFunction: leaves)
                reads |= effect.reads & ~writes
                writes |= effect.writes
            }
            use[block.startAddress] = reads
            def[block.startAddress] = writes
        }
        // liveIn = use ∪ (liveOut − def), to a fixpoint. The lattice is
        // finite and the transfer monotone, so this ends.
        var liveIn: [UInt64: UInt32] = [:]
        var changed = true
        while changed {
            changed = false
            for block in blocks.reversed() {
                let out = successors(block).reduce(UInt32(0)) { $0 | (liveIn[$1] ?? 0) }
                let new = (use[block.startAddress] ?? 0) | (out & ~(def[block.startAddress] ?? 0))
                if new != liveIn[block.startAddress] { liveIn[block.startAddress] = new; changed = true }
            }
        }

        // Back edges by a depth-first walk, then each header's natural
        // loop: the header and every block that reaches a back edge's
        // source without passing through the header.
        var predecessors: [UInt64: [UInt64]] = [:]
        for block in blocks { for successor in successors(block) { predecessors[successor, default: []].append(block.startAddress) } }
        var color: [UInt64: Int] = [entry: 1]
        var stack: [(node: UInt64, next: Int)] = [(entry, 0)]
        var sources: [UInt64: [UInt64]] = [:]
        while let top = stack.last {
            let next = blockByStart[top.node].map(successors) ?? []
            if top.next < next.count {
                stack[stack.count - 1].next += 1
                let target = next[top.next]
                if color[target] == 1 { sources[target, default: []].append(top.node) }
                else if color[target] == nil { color[target] = 1; stack.append((target, 0)) }
            } else {
                color[top.node] = 2
                stack.removeLast()
            }
        }
        var result: [Loop] = []
        for (header, froms) in sources.sorted(by: { $0.key < $1.key }) {
            var body: Set<UInt64> = [header]
            var work = froms.filter { $0 != header }
            body.formUnion(work)
            while let node = work.popLast() {
                for predecessor in predecessors[node] ?? [] where body.insert(predecessor).inserted { work.append(predecessor) }
            }
            // A loop entered at a second block (the header is not its only
            // way in) is walked back through that entry to the blocks
            // before the loop, which run once. Only a block the header
            // leads to is in the loop: `ldr x9, [x8, #0x10]` in the entry
            // block of such a loop listed x8 and x9 as changing each pass.
            var reached: Set<UInt64> = [header]
            var forward = [header]
            while let node = forward.popLast() {
                for successor in blockByStart[node].map(successors) ?? [] where reached.insert(successor).inserted {
                    forward.append(successor)
                }
            }
            body.formIntersection(reached)
            let written = body.reduce(UInt32(0)) { $0 | (def[$1] ?? 0) }
            let carried = (liveIn[header] ?? 0) & written
            let numbers = (0 ... 28).filter { carried & (1 << UInt32($0)) != 0 }
            if !numbers.isEmpty || includingEmpty { result.append(Loop(header: header, registers: numbers, body: body)) }
        }
        return result
    }

    /// The frame words each loop carries from one pass to the next: live
    /// into its header and stored in its body, by header. Unoptimized code
    /// keeps every variable in the frame, so a loop's counter and
    /// accumulator are `ldr w8, [sp, #0x10]; add w8, w8, #1; str w8, [sp,
    /// #0x10]` and no register is carried at all.
    ///
    /// `accesses` is where each plain load and store reaches. A word is a
    /// start and a width; one that another access overlaps at a different
    /// start or width is left out everywhere, since a store of part of it
    /// neither defines nor keeps it. Liveness is the same backward problem
    /// as for the registers: a load reads its word unless the block stored
    /// it first, a store defines it, and nothing of the frame is read
    /// after the function leaves. A word a call reads through a pointer is
    /// missed, never invented. Offsets come back in ascending order, and a
    /// loop that carries none is absent.
    ///
    /// Only the words some loop's body stores are followed, as bits of a
    /// mask, and the problem is solved once for all the loops: solved for
    /// each loop over sets of words, an unoptimized image paid 3% of its
    /// whole analysis.
    static func carriedFrameWords(
        blocks: [BasicBlock], loops: [Loop], accesses: [UInt64: FrameAccess]
    ) -> [UInt64: [Int64]] {
        struct Word: Hashable { let offset: Int64; let bytes: Int }
        guard !loops.isEmpty, !accesses.isEmpty else { return [:] }
        let inLoops = loops.reduce(into: Set<UInt64>()) { $0.formUnion($1.body) }
        var candidates = Set<Word>()
        for block in blocks where inLoops.contains(block.startAddress) {
            for insn in block.instructions {
                if let access = accesses[insn.address], access.isStore {
                    candidates.insert(Word(offset: access.offset, bytes: access.bytes))
                }
            }
        }
        guard !candidates.isEmpty else { return [:] }
        for access in accesses.values {
            let other = Word(offset: access.offset, bytes: access.bytes)
            for word in candidates where other != word
                && other.offset < word.offset + Int64(word.bytes) && word.offset < other.offset + Int64(other.bytes) {
                candidates.remove(word)
            }
        }
        let ordered = candidates.sorted { ($0.offset, $0.bytes) < ($1.offset, $1.bytes) }
        guard !ordered.isEmpty else { return [:] }
        let index = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1, $0) })
        let width = (ordered.count + 63) / 64
        typealias Mask = [UInt64]
        func empty() -> Mask { Mask(repeating: 0, count: width) }

        var position: [UInt64: Int] = [:]
        for (number, block) in blocks.enumerated() where position[block.startAddress] == nil { position[block.startAddress] = number }
        var use = [Mask](repeating: empty(), count: blocks.count), def = use
        for (number, block) in blocks.enumerated() where position[block.startAddress] == number {
            for insn in block.instructions {
                guard let access = accesses[insn.address],
                      let bit = index[Word(offset: access.offset, bytes: access.bytes)] else { continue }
                let (slot, flag) = (bit / 64, UInt64(1) << UInt64(bit % 64))
                if access.isStore { def[number][slot] |= flag } else if def[number][slot] & flag == 0 { use[number][slot] |= flag }
            }
        }
        var liveIn = [Mask](repeating: empty(), count: blocks.count)
        var changed = true
        while changed {
            changed = false
            for (number, block) in blocks.enumerated().reversed() where position[block.startAddress] == number {
                var live = empty()
                for successor in block.successors {
                    guard let next = position[successor] else { continue }
                    for slot in 0 ..< width { live[slot] |= liveIn[next][slot] }
                }
                for slot in 0 ..< width { live[slot] = (live[slot] & ~def[number][slot]) | use[number][slot] }
                if live != liveIn[number] { liveIn[number] = live; changed = true }
            }
        }
        var result: [UInt64: [Int64]] = [:]
        for loop in loops {
            guard let header = position[loop.header] else { continue }
            var stored = empty()
            for start in loop.body {
                guard let number = position[start] else { continue }
                for slot in 0 ..< width { stored[slot] |= def[number][slot] }
            }
            let carried = ordered.indices.filter { liveIn[header][$0 / 64] & stored[$0 / 64] & (UInt64(1) << UInt64($0 % 64)) != 0 }
            if !carried.isEmpty { result[loop.header] = carried.map { ordered[$0].offset } }
        }
        return result
    }
}
