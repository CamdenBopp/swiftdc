import Ccapstone
import Foundation

/// Which definition of a register reaches each instruction of one
/// function: one write, a call's, the function's entry, or a join of
/// several at a block start (the phi of the literature).
///
/// This answers identity, not value: "is the x8 read here the x8 that
/// instruction wrote" has an answer whether or not anything knows what
/// x8 holds. The tracer answers value and is not changed by this table.
///
/// It over-defines on purpose. A register an instruction might write is
/// a definition by it, and a call defines every register its callee is
/// not proven to keep. A spurious definition costs a query its answer
/// ("a new value, origin unknown"); a missed one would let two different
/// values pass as one.
struct Definitions: Sendable {
    typealias BlockID = FunctionCFG.BlockID

    /// A tracked place: a general register, a vector register or the flags.
    struct Location: Hashable, Sendable, Comparable, CustomStringConvertible {
        let index: Int

        static let count = 64
        static let flags = Location(index: 63)
        static func general(_ number: Int) -> Location? { (0...30).contains(number) ? Location(index: number) : nil }
        static func vector(_ number: Int) -> Location? { (0...31).contains(number) ? Location(index: 31 + number) : nil }

        init(index: Int) { self.index = index }
        /// A decoded register's location: none for sp, the zero register
        /// and system registers.
        init?(_ register: PhysReg) {
            switch register.kind {
            case .gpr: guard let location = Location.general(register.number) else { return nil }; self = location
            case .vector: guard let location = Location.vector(register.number) else { return nil }; self = location
            case .nzcv: self = .flags
            case .stackPointer, .zero, .other: return nil
            }
        }

        var mask: UInt64 { 1 << UInt64(index) }
        static func < (a: Location, b: Location) -> Bool { a.index < b.index }
        var description: String { index < 31 ? "x\(index)" : index < 63 ? "v\(index - 31)" : "nzcv" }
    }

    enum Definition: Hashable, Sendable {
        /// The value the function was entered with.
        case entry
        /// Written by the instruction at this index.
        case write(Int)
        /// Left by the call at this index: its result, or whatever its
        /// callee did to a register it does not keep.
        case call(Int)
        /// Two or more different definitions meet at the start of this block.
        case join(BlockID)
    }

    /// AAPCS64's caller-saved registers, the link register and the flags:
    /// what a call defines when nothing is known of its callee. The low
    /// halves of v8 to v15 are kept, the high halves are not, so the
    /// whole register counts as written.
    static let defaultCallDefinitions: UInt64 = {
        var mask = Location.flags.mask
        for number in Array(0...18) + [30] { mask |= Location.general(number)?.mask ?? 0 }
        for number in 0...31 { mask |= Location.vector(number)?.mask ?? 0 }
        return mask
    }()

    /// What `___chkstk_darwin` changes: its body saves and restores x10
    /// and x11 and writes only x9 and the flags; the call itself takes
    /// x16, x17 and the link register (`ValueTracer`'s probe case).
    static let stackProbeDefinitions: UInt64 = {
        var mask = Location.flags.mask
        for number in [9, 16, 17, 30] { mask |= Location.general(number)?.mask ?? 0 }
        return mask
    }()

    let cfg: FunctionCFG
    let dominators: Dominators
    /// Per instruction: the locations it defines.
    private let defined: [UInt64]
    /// Per instruction: whether its definitions are a call's.
    private let isCall: [Bool]
    /// Per block: the locations with a join at its start.
    private let joins: [UInt64]
    /// Per block and location: what reaches the block's start, as
    /// `encode` packs it. Empty for a block the entry does not reach.
    private let atStart: [[Int32]]
    /// Per instruction: the 64-bit register it copies whole into its
    /// destination (`mov x19, x0`), if that is all it does.
    private let copySource: [Location?]
    /// Per instruction: a call that returns the x0 it was given.
    private let returnsFirstArgument: [Bool]

    /// `callDefinitions` gives the locations the call at an instruction
    /// index may leave changed, where more or less is known than the
    /// default: a callee that does not keep a callee-saved register, or
    /// the stack probe, which keeps nearly all of them.
    /// `returnsFirstArgument` says whether the call at an index returns
    /// the x0 it was given (`returnsItsArgument`): the call still defines
    /// x0, and `root` follows it to the x0 that reached the call.
    init(_ function: DisassembledFunction, cfg: FunctionCFG, dominators: Dominators? = nil,
         callDefinitions: (Int) -> UInt64? = { _ in nil },
         returnsFirstArgument: (Int) -> Bool = { _ in false }) {
        let dominators = dominators ?? cfg.dominators()
        let instructions = function.instructions
        var defined = [UInt64](repeating: 0, count: instructions.count)
        var isCall = [Bool](repeating: false, count: instructions.count)
        var copySource = [Location?](repeating: nil, count: instructions.count)
        var identity = [Bool](repeating: false, count: instructions.count)
        for (index, insn) in instructions.enumerated() {
            if insn.controlFlow == .call {
                isCall[index] = true
                defined[index] = callDefinitions(index) ?? Self.defaultCallDefinitions
                identity[index] = returnsFirstArgument(index)
                continue
            }
            guard let detail = insn.detail else {
                // Undecoded: it may write anything.
                defined[index] = ~0
                continue
            }
            defined[index] = Self.writes(detail)
            copySource[index] = Self.wholeCopySource(detail)
        }

        // Joins at the iterated dominance frontier of every definition.
        // The entry's own values are defined before the first block, at
        // a point with no frontier: they place no join, and meet a write
        // only where the write's frontier puts one.
        let count = cfg.blocks.count
        var joins = [UInt64](repeating: 0, count: count)
        var pending: [(block: BlockID, mask: UInt64)] = []
        for (block, body) in cfg.blocks.enumerated() where dominators.reachable[block] {
            var mask: UInt64 = 0
            for index in body.range { mask |= defined[index] }
            if mask != 0 { pending.append((block, mask)) }
        }
        while let (block, mask) = pending.popLast() {
            for target in dominators.frontier[block] {
                let added = mask & ~joins[target]
                guard added != 0 else { continue }
                joins[target] |= added
                pending.append((target, added))
            }
        }

        // With joins placed, what reaches a block's start is its own join
        // or what leaves its immediate dominator: a definition on any
        // path between the two would have put a join here.
        var atStart = [[Int32]](repeating: [], count: count)
        func leaving(_ block: BlockID) -> [Int32] {
            var state = atStart[block]
            for index in cfg.blocks[block].range where defined[index] != 0 {
                var mask = defined[index]
                while mask != 0 {
                    state[mask.trailingZeroBitCount] = Int32(index)
                    mask &= mask - 1
                }
            }
            return state
        }
        var leavingCache: [BlockID: [Int32]] = [:]
        for block in dominators.order {
            var state: [Int32]
            if let parent = dominators.immediate[block] {
                if let cached = leavingCache[parent] { state = cached } else {
                    state = leaving(parent)
                    leavingCache[parent] = state
                }
            } else {
                state = [Int32](repeating: Self.entryCode, count: Location.count)
            }
            var mask = joins[block]
            while mask != 0 {
                state[mask.trailingZeroBitCount] = Self.joinCode(block)
                mask &= mask - 1
            }
            atStart[block] = state
        }

        self.cfg = cfg
        self.dominators = dominators
        self.defined = defined
        self.isCall = isCall
        self.joins = joins
        self.atStart = atStart
        self.copySource = copySource
        self.returnsFirstArgument = identity
    }

    private static let entryCode: Int32 = -1
    private static func joinCode(_ block: BlockID) -> Int32 { -2 - Int32(block) }

    private func decode(_ code: Int32) -> Definition {
        if code == Self.entryCode { return .entry }
        if code < 0 { return .join(BlockID(-2 - code)) }
        return isCall[Int(code)] ? .call(Int(code)) : .write(Int(code))
    }

    /// The locations an instruction may write: every register operand
    /// Capstone marks written, the base of a writeback, and the flags.
    /// Where Capstone's access marks are not trusted (the atomics and the
    /// pair loads, `ValueTracer.clobber`), every register operand.
    static func writes(_ detail: StructuredInsn) -> UInt64 {
        var mask: UInt64 = detail.updatesFlags ? Location.flags.mask : 0
        let wide = ValueTracer.writesEveryRegisterOperand(detail)
        for info in detail.operands {
            switch info.operand {
            case .register(let register):
                if info.isWritten || wide { mask |= Location(register)?.mask ?? 0 }
            case .memory(let base?, _, _):
                if detail.writeback { mask |= Location(base)?.mask ?? 0 }
            default: break
            }
        }
        return mask
    }

    /// `mov xD, xS`: the source, when the instruction writes one whole
    /// 64-bit general register from another and nothing else.
    static func wholeCopySource(_ detail: StructuredInsn) -> Location? {
        let operands = detail.operands
        guard detail.id == AARCH64_INS_MOV, operands.count == 2, !detail.updatesFlags else { return nil }
        let source = operands[1]
        guard case .register(let destination) = operands[0].operand, destination.kind == .gpr,
              case .register(let from) = source.operand, from.kind == .gpr, from.widthBits == 64
        else { return nil }
        return Location(from)
    }

    /// Whether a call returns the x0 it was given by the ARC runtime's
    /// contract, as the tracer reads it (`ValueTracer`'s `returnsArgument`).
    static func returnsItsArgument(_ call: Instruction) -> Bool {
        guard call.facts.arcIdentityContract, let callee = DisassembledFunction.calleeName(of: call) else { return false }
        return DisassembledFunction.returnsItsArgument(callee)
    }

    /// Whether the entry reaches the instruction at `index`.
    func isReachable(_ index: Int) -> Bool {
        cfg.blockOfInstruction.indices.contains(index) && dominators.reachable[cfg.blockOfInstruction[index]]
    }

    /// The definition of `location` an instruction reads: the one in
    /// force just before the instruction at `index` runs. Nil where the
    /// entry does not reach the instruction.
    func reaching(_ location: Location, before index: Int) -> Definition? {
        guard isReachable(index) else { return nil }
        let block = cfg.blockOfInstruction[index]
        var cursor = index - 1
        while cursor >= cfg.blocks[block].range.lowerBound {
            if defined[cursor] & location.mask != 0 { return decode(Int32(cursor)) }
            cursor -= 1
        }
        return decode(atStart[block][location.index])
    }

    /// The definition in force after the instruction at `index` has run.
    func reaching(_ location: Location, after index: Int) -> Definition? {
        guard isReachable(index) else { return nil }
        if defined[index] & location.mask != 0 { return decode(Int32(index)) }
        return reaching(location, before: index)
    }

    /// The definitions a join merges: for each reached predecessor edge,
    /// in `predecessorIDs` order, what leaves that predecessor. The
    /// entry's own value comes first where the join is at the entry block.
    func inputs(ofJoinAt block: BlockID, _ location: Location) -> [Definition] {
        guard cfg.blocks.indices.contains(block), joins[block] & location.mask != 0 else { return [] }
        var inputs: [Definition] = block == 0 ? [.entry] : []
        for predecessor in cfg.blocks[block].predecessorIDs where dominators.reachable[predecessor] {
            let last = cfg.blocks[predecessor].terminator
            if let definition = reaching(location, after: last) { inputs.append(definition) }
        }
        return inputs
    }

    /// Follows whole-register copies back from a definition: `mov x19,
    /// x0` makes x19's definition the one of x0 that reached the `mov`.
    /// Returns the location and definition the chain starts at.
    func root(_ location: Location, _ definition: Definition) -> (location: Location, definition: Definition) {
        var location = location, definition = definition
        // A chain cannot be longer than the function.
        for _ in 0...defined.count {
            let index: Int, source: Location
            switch definition {
            case .write(let at):
                guard let copied = copySource[at] else { return (location, definition) }
                (index, source) = (at, copied)
            case .call(let at) where returnsFirstArgument[at] && location.index == 0:
                (index, source) = (at, location)
            default:
                return (location, definition)
            }
            guard let previous = reaching(source, before: index) else { break }
            (location, definition) = (source, previous)
        }
        return (location, definition)
    }
}
