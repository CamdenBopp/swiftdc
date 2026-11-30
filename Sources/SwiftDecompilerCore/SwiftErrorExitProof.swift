import Ccapstone

/// Which exits of a Swift throwing function are proven normal (non-throwing):
/// a forward must-analysis of the error register over the CFG.
///
/// A synchronous Swift function throws by returning its error in x21
/// (swifterror); the caller arms x21 with zero and tests it after the call. So
/// a path that never writes x21 has not thrown, and neither has one whose x21
/// is a proven zero: `mov x21, #0`, or the zero edge of a full-width
/// `cbz`/`cbnz x21`. Everything else declines: any other write, an undecoded
/// instruction, a call that may throw or does not preserve the register, and
/// any block reached from outside the modelled CFG (no predecessor, or not
/// reachable from the entry, as an unwinder landing pad would be).
///
/// An async function's error travels in x20, which holds `self` on entry, so
/// its entry state is not a proof (`entryIsNoError: false`).
///
/// Unresolved indirect branches are the caller's concern: such a branch may
/// land inside a proven path and skip its guard, so a function with one must
/// not consult this at all.
enum SwiftErrorExitProof {
    /// The addresses of the instructions before which every modelled path from
    /// the entry leaves `key` without a possible error.
    ///
    /// `excluding` removes edges whose paths the renderers already end in a
    /// throw (a throw merged into a shared epilogue). Only the remaining paths
    /// are then asked to be normal.
    static func noErrorPoints(
        blocks: [BasicBlock],
        entry: UInt64,
        key: String,
        entryIsNoError: Bool,
        excluding excludedEdges: Set<CFGEdge> = [],
        copySurvives: (Instruction, String) -> Bool = { _, _ in false },
        callPreserves: (Instruction) -> Bool
    ) -> Set<UInt64> {
        solve(blocks: blocks, entry: entry, key: key, entryState: entryIsNoError, excluding: excludedEdges,
              callPreserves: callPreserves, copySurvives: copySurvives,
              afterWrite: { isZeroing($0, key: key) }, provenEdgeIsZero: true).points
    }

    /// Where `key` holds a proven error: every modelled path there took the
    /// nonzero edge of a full-width `cbz`/`cbnz` of the register, and
    /// nothing has written it since (a call must preserve it). A
    /// synchronous function that returns with x21 nonzero has thrown, hook
    /// or no hook: `let v = try provider(x)` rethrows with no
    /// `swift_willThrow` of its own.
    ///
    /// `points` are the instructions before which that holds; `edges` the
    /// CFG edges (a block's last instruction to a successor's start) along
    /// which it holds, for an exit several paths share.
    static func errorPoints(
        blocks: [BasicBlock],
        entry: UInt64,
        key: String,
        callPreserves: (Instruction) -> Bool
    ) -> (points: Set<UInt64>, edges: Set<CFGEdge>) {
        let solved = solve(blocks: blocks, entry: entry, key: key, entryState: false, excluding: [],
                           callPreserves: callPreserves, afterWrite: { _ in false }, provenEdgeIsZero: false)
        var edges = Set<CFGEdge>()
        for block in blocks {
            guard let end = block.instructions.last?.address else { continue }
            for (successor, holds) in solved.edges[block.startAddress] ?? [:] where holds {
                edges.insert(CFGEdge(from: end, to: successor))
            }
        }
        return (solved.points, edges)
    }

    /// A forward must-analysis of one fact about `key` over the CFG. A call
    /// keeps the fact only where `callPreserves`; a write leaves it as
    /// `afterWrite` says; and a full-width `cbz`/`cbnz` of the register
    /// proves it along its zero edge (`provenEdgeIsZero`) or its nonzero
    /// one. Returns the instructions before which the fact holds on every
    /// modelled path, and the state each block leaves along each out-edge.
    ///
    /// The fact travels with the value: a full-width `mov xN, key` gives
    /// xN the fact, and `mov key, xN` gives it back, where nothing wrote
    /// xN between and every call there keeps it (`copySurvives`). swiftc
    /// parks x21 in a callee-saved register around a call that takes an
    /// error argument of its own: `mov x20, x21; bl sink; mov x21, x20`.
    private static func solve(
        blocks: [BasicBlock],
        entry: UInt64,
        key: String,
        entryState entryFact: Bool,
        excluding excludedEdges: Set<CFGEdge>,
        callPreserves: (Instruction) -> Bool,
        copySurvives: (Instruction, String) -> Bool = { _, _ in false },
        afterWrite: (StructuredInsn) -> Bool,
        provenEdgeIsZero: Bool
    ) -> (points: Set<UInt64>, edges: [UInt64: [UInt64: Bool]]) {
        let blockByStart = Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        guard blockByStart[entry] != nil else { return ([], [:]) }

        let reachable = reach(from: [entry], in: blockByStart)
        var predecessors: [UInt64: [UInt64]] = [:]
        for block in blocks {
            for successor in Set(block.successors) where blockByStart[successor] != nil {
                predecessors[successor, default: []].append(block.startAddress)
            }
        }

        // The registers that hold the fact. A block not yet computed is
        // optimistic: every register, which only ever shrinks.
        typealias Holders = Set<String>
        let everything: Holders = Set((0...30).map { "x\($0)" }).union([key])

        func transfer(_ insn: Instruction, _ holders: Holders) -> Holders {
            if insn.controlFlow == .call {
                return holders.filter { $0 == key ? callPreserves(insn) : copySurvives(insn, $0) }
            }
            guard let detail = insn.detail else { return [] }
            let written = detail.writtenRegisterKeys
            guard !written.isEmpty else { return holders }
            var result = holders
            if let (destination, source) = fullWidthMove(detail) {
                // The register's whole value moves, and the fact with it.
                if holders.contains(source) { result.insert(destination) } else { result.remove(destination) }
                return result
            }
            for register in written {
                if register == key, afterWrite(detail) { result.insert(key) } else { result.remove(register) }
            }
            return result
        }

        /// The state each block leaves along each of its out-edges. Greatest
        /// fixpoint: reachable blocks start optimistic and only fall.
        var edgeOut: [UInt64: [UInt64: Holders]] = [:]
        func outEdges(of block: BasicBlock, from holders: Holders) -> [UInt64: Holders] {
            var state = holders
            for insn in block.instructions { state = transfer(insn, state) }
            var edges: [UInt64: Holders] = [:]
            for successor in block.successors { edges[successor] = state }
            // One edge of a full-width compare-and-branch on the register.
            if let test = block.instructions.last, test.controlFlow == .conditionalBranch,
               let detail = test.detail, detail.id == AARCH64_INS_CBZ || detail.id == AARCH64_INS_CBNZ,
               let tested = detail.operands.first?.operand.register,
               tested.kind == .gpr, tested.key == key, tested.widthBits == 64,
               let taken = test.branchTarget, block.successors.count == 2,
               Set(block.successors).count == 2,
               let fallThrough = block.successors.first(where: { $0 != taken }) {
                edges[(detail.id == AARCH64_INS_CBZ) == provenEdgeIsZero ? taken : fallThrough]?.insert(key)
            } else if let zeroEdge = zeroEdgeOfCompare(in: block, key: key),
                      let other = block.successors.first(where: { $0 != zeroEdge }) {
                // The same test spelled `cmp key, #0; b.eq/b.ne`.
                edges[provenEdgeIsZero ? zeroEdge : other]?.insert(key)
            }
            return edges
        }
        func entryState(of start: UInt64) -> Holders {
            guard reachable.contains(start) else { return [] }
            let incoming = predecessors[start] ?? []
            var state: Holders = start == entry ? (entryFact ? [key] : []) : everything
            for predecessor in incoming {
                if let end = blockByStart[predecessor]?.instructions.last?.address,
                   excludedEdges.contains(CFGEdge(from: end, to: start)) { continue }
                // An unreachable predecessor still has an edge here that the
                // CFG cannot account for; it proves nothing.
                guard reachable.contains(predecessor) else { return [] }
                state.formIntersection(edgeOut[predecessor]?[start] ?? everything)
            }
            return state
        }

        var worklist = blocks.map(\.startAddress).filter(reachable.contains)
        var queued = Set(worklist)
        while let start = worklist.popLast() {
            queued.remove(start)
            guard let block = blockByStart[start] else { continue }
            let edges = outEdges(of: block, from: entryState(of: start))
            guard edges != edgeOut[start] else { continue }
            edgeOut[start] = edges
            for successor in Set(block.successors) where reachable.contains(successor) {
                if queued.insert(successor).inserted { worklist.append(successor) }
            }
        }

        var points = Set<UInt64>()
        for block in blocks {
            var state = entryState(of: block.startAddress)
            for insn in block.instructions {
                if state.contains(key) { points.insert(insn.address) }
                state = transfer(insn, state)
            }
        }
        return (points, edgeOut.mapValues { $0.mapValues { $0.contains(key) } })
    }

    /// The successor a block reaches when `key` is zero, where the block
    /// ends `cmp key, #0; …; b.eq/b.ne` on the whole register: the flags
    /// the branch reads are that compare's (no instruction after it sets
    /// them) and the register is not written between. Nil for a 32-bit
    /// compare, a compare with anything but zero, another condition, and a
    /// block with other than two distinct successors.
    static func zeroEdgeOfCompare(in block: BasicBlock, key: String) -> UInt64? {
        guard let branch = block.instructions.last, branch.controlFlow == .conditionalBranch,
              let condition = branch.detail?.conditionCode,
              condition == AArch64CC_EQ || condition == AArch64CC_NE,
              let taken = branch.branchTarget, block.successors.count == 2, Set(block.successors).count == 2,
              let fallThrough = block.successors.first(where: { $0 != taken }),
              let compareIndex = block.instructions.lastIndex(where: { $0.detail?.updatesFlags == true }),
              let compare = block.instructions[compareIndex].detail,
              block.instructions[compareIndex].text.prefix(while: { $0 != " " && $0 != "\t" }) == "cmp",
              compare.operands.count == 2, let tested = compare.operands[0].operand.register,
              tested.kind == .gpr, tested.key == key, tested.widthBits == 64,
              compare.operands[1].shiftedImmediate == 0
        else { return nil }
        for insn in block.instructions[(compareIndex + 1)...].dropLast() {
            guard let detail = insn.detail, insn.controlFlow != .call,
                  !detail.writtenRegisterKeys.contains(key) else { return nil }
        }
        return condition == AArch64CC_EQ ? taken : fallThrough
    }

    /// `mov xD, xS` between two whole general registers: the destination
    /// and source keys. Nil for a 32-bit move, which clears the high half,
    /// and for an immediate. A shifted source is an `orr`, not a `mov`.
    static func fullWidthMove(_ detail: StructuredInsn) -> (destination: String, source: String)? {
        guard detail.id == AARCH64_INS_MOV, detail.operands.count == 2,
              let destination = detail.operands[0].operand.register,
              let source = detail.operands[1].operand.register,
              [destination, source].allSatisfy({ $0.kind == .gpr && $0.widthBits == 64 })
        else { return nil }
        return (destination.key, source.key)
    }

    /// The blocks every way into which is a modelled path from the entry:
    /// reachable from it, and from no block that is not (an unwinder landing
    /// pad, or code only an unresolved branch reaches).
    static func modelledBlocks(blocks: [BasicBlock], entry: UInt64) -> Set<UInt64> {
        let blockByStart = Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        guard blockByStart[entry] != nil else { return [] }
        let reachable = reach(from: [entry], in: blockByStart)
        let outside = blocks.map(\.startAddress).filter { !reachable.contains($0) }
        return reachable.subtracting(reach(from: outside, in: blockByStart))
    }

    private static func reach(from starts: [UInt64], in blockByStart: [UInt64: BasicBlock]) -> Set<UInt64> {
        var reached = Set(starts)
        var stack = starts
        while let start = stack.popLast() {
            for successor in blockByStart[start]?.successors ?? [] where blockByStart[successor] != nil {
                if reached.insert(successor).inserted { stack.append(successor) }
            }
        }
        return reached
    }

    /// `mov key, #0`, `mov key, xzr` and their 32-bit forms, which zero the
    /// whole register.
    static func isZeroing(_ detail: StructuredInsn, key: String) -> Bool {
        guard detail.id == AARCH64_INS_MOV || detail.id == AARCH64_INS_MOVZ, detail.operands.count >= 2,
              let destination = detail.operands[0].operand.register,
              destination.kind == .gpr, destination.key == key
        else { return false }
        let source = detail.operands[1]
        if source.operand.register?.kind == .zero { return true }
        return source.shiftedImmediate == 0
    }
}
