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

    /// The loops that carry a register, in header order.
    static func loops(blocks: [BasicBlock]) -> [Loop] {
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
            if !numbers.isEmpty { result.append(Loop(header: header, registers: numbers, body: body)) }
        }
        return result
    }
}
