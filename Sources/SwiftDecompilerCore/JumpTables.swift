import Ccapstone
import Foundation
import MachOKit

/// LLVM's compressed AArch64 jump table, recovered only where its bound is
/// proven.
///
/// The lowering (clang and swiftc alike):
///
///     cmp   xI, #k          ; the guard
///     b.hi  default         ; index > k (unsigned) leaves
///     adrp  xB, table@PAGE
///     add   xB, xB, table@PAGEOFF
///     adr   xA, anchor
///     ldrb  wE, [xB, xI]            (or ldrh wE, [xB, xI, lsl #1])
///     add   xT, xA, xE, lsl #2
///     br    xT
///
/// Case i branches to `anchor + 4 * table[i]` for i in 0...k. arm64e system
/// code uses the hardened form instead (`-faarch64-jump-table-hardening`): the
/// index is clamped in the same block, `cmp xI, #k; csel xI, xI, xzr, ls`, so
/// an out-of-range index takes case 0, and the entries are signed 32-bit byte
/// offsets, `ldrsw xE, [xB, xI, lsl #2]; adr xA, #0; add xT, xA, xE`. The
/// clamp is the bound. A switch over every value of a masked subject has
/// no guard: `and xI, xS, #(2^n - 1)` is the bound (`maskedIndexBound`).
/// A `br` with no
/// recovered targets orphaned every arm from the CFG. A table is accepted only
/// when every link holds: each register's last definition before its use is
/// the expected instruction, the table block is entered only by the guard's
/// fall-through, the guard compares the very index register (not narrower
/// than the load uses it) and nothing writes it in between, the entries are
/// file-backed, and every target is an instruction of this function. Anything
/// else declines and the `br` keeps no successors, as before.
enum JumpTables {
    /// `br` address → target of each case, in case order.
    ///
    /// `ranges` are the image's file-backed ranges when the caller already has
    /// them; building them walks every section (630 of 7,965 analysis samples
    /// on Fiery Feeds `xrefs` when built per function).
    static func recognize(
        in function: DisassembledFunction, machO: MachOFile, ranges known: FileBackedRanges? = nil
    ) -> [UInt64: [UInt64]] {
        let instructions = function.instructions
        guard instructions.contains(where: { $0.detail?.id == AARCH64_INS_BR }),
              let ranges = known ?? FileBackedRanges(standalone: machO)
        else { return [:] }
        let addresses = Set(instructions.map(\.address))
        let internalTargets = Set(instructions.compactMap(\.branchTarget).filter(addresses.contains))
        var tables: [UInt64: [UInt64]] = [:]
        for index in instructions.indices where instructions[index].detail?.id == AARCH64_INS_BR {
            if let targets = table(endingAt: index, in: instructions, addresses: addresses,
                                   internalTargets: internalTargets, machO: machO, ranges: ranges) {
                tables[instructions[index].address] = targets
            }
        }
        return tables
    }

    private static func table(
        endingAt branchIndex: Int, in instructions: [Instruction], addresses: Set<UInt64>,
        internalTargets: Set<UInt64>, machO: MachOFile, ranges: FileBackedRanges
    ) -> [UInt64]? {
        guard let branch = instructions[branchIndex].detail, branch.operands.count == 1,
              let targetRegister = branch.operands[0].operand.register
        else { return nil }

        // The table block: back to its leader (a branch target, or the
        // instruction after control flow).
        var start = branchIndex
        while start > 0 {
            if internalTargets.contains(instructions[start].address) { break }
            if let flow = instructions[start - 1].controlFlow, flow != .sequential, flow != .call { break }
            start -= 1
        }
        let block = Array(instructions[start ..< branchIndex])

        /// The last instruction in the block before `position` that writes `key`.
        /// A call clobbers the caller-saved registers, so it counts as the
        /// definition of one, and matches no expected shape.
        func definition(of key: String, before position: Int) -> (index: Int, detail: StructuredInsn)? {
            for index in stride(from: position - 1, through: 0, by: -1) {
                guard let detail = block[index].detail else { return nil }
                if block[index].controlFlow == .call, callerSaved.contains(key) { return (index, detail) }
                if writes(detail, key) { return (index, detail) }
            }
            return nil
        }

        // add xT, xA, xE (lsl #2 for a compressed table)
        guard let sum = definition(of: targetRegister.key, before: block.count),
              sum.detail.id == AARCH64_INS_ADD, sum.detail.operands.count == 3,
              let anchorRegister = sum.detail.operands[1].operand.register,
              let entryRegister = sum.detail.operands[2].operand.register,
              sum.detail.operands[2].extender == AARCH64_EXT_INVALID || sum.detail.operands[2].extender == AARCH64_EXT_UXTW
        else { return nil }
        let sumShift = sum.detail.operands[2].shift.type == AARCH64_SFT_INVALID ? 0 : Int(sum.detail.operands[2].shift.amount)
        // adr xA, anchor
        guard let anchorDefinition = definition(of: anchorRegister.key, before: sum.index),
              anchorDefinition.detail.id == AARCH64_INS_ADR,
              let anchorImmediate = anchorDefinition.detail.operands.last?.operand.immediateValue
        else { return nil }
        // ldrb wE, [xB, xI] / ldrh wE, [xB, xI, lsl #1] (scaled by 4 in the
        // add), or the hardened ldrsw xE, [xB, xI, lsl #2] (unscaled, signed).
        guard let load = definition(of: entryRegister.key, before: sum.index),
              !load.detail.writeback, load.detail.operands.count == 2,
              case .memory(let base?, let indexRegister?, 0) = load.detail.operands[1].operand
        else { return nil }
        let entrySize: Int
        switch load.detail.id {
        case AARCH64_INS_LDRB: entrySize = 1
        case AARCH64_INS_LDRH: entrySize = 2
        case AARCH64_INS_LDRSW: entrySize = 4
        default: return nil
        }
        let signedEntries = entrySize == 4
        guard sumShift == (signedEntries ? 0 : 2) else { return nil }
        let memory = load.detail.operands[1]
        let expectedShift: UInt32 = entrySize == 1 ? 0 : (entrySize == 2 ? 1 : 2)
        guard memory.shift.amount == expectedShift,
              memory.shift.type == (expectedShift == 0 ? memory.shift.type : AARCH64_SFT_LSL),
              memory.extender == AARCH64_EXT_INVALID || memory.extender == AARCH64_EXT_UXTW
        else { return nil }
        let loadUsesLow32 = memory.extender == AARCH64_EXT_UXTW || indexRegister.widthBits == 32
        // add xB, xB, #lo after adrp xB, page
        guard let low = definition(of: base.key, before: load.index),
              low.detail.id == AARCH64_INS_ADD, low.detail.operands.count == 3,
              low.detail.operands[1].operand.register?.key == base.key,
              let lowImmediate = low.detail.operands[2].operand.immediateValue,
              let page = definition(of: base.key, before: low.index),
              page.detail.id == AARCH64_INS_ADRP,
              let pageImmediate = page.detail.operands.last?.operand.immediateValue
        else { return nil }
        let tableAddress = UInt64(bitPattern: pageImmediate) &+ UInt64(lowImmediate)
        var limit: UInt64?
        // The register the guard compares: the index, or the word the index
        // is a zero-extended copy of.
        var guarded = indexRegister.key
        var indexIsCopiedWord = false
        if let masked = maskedIndexBound(of: indexRegister, before: load.index, in: block) {
            // No guard at all: the index is a low-bit mask of its subject,
            // so it cannot exceed the mask.
            limit = masked
        } else if let copy = definition(of: indexRegister.key, before: load.index),
           let source = zeroExtendedWordSource(of: copy.detail) {
            // A 32-bit subject: `cmp wS, #k; b.hi default; mov wI, wS`. The
            // copy clears the index's high half, so the index is the wS the
            // guard bounded, whichever width the compare and the load read.
            // Nothing in this block may write wS before the copy.
            for earlier in block[..<copy.index] {
                guard let detail = earlier.detail, earlier.controlFlow != .call, !writes(detail, source.key)
                else { return nil }
            }
            guarded = source.key
            indexIsCopiedWord = true
        } else if let clamp = definition(of: indexRegister.key, before: load.index) {
            // The hardened bound: `cmp xS, #k; csel xI, xS, xzr, ls`, in this block.
            guard signedEntries, clamp.detail.id == AARCH64_INS_CSEL,
                  clamp.detail.conditionCode == AArch64CC_LS, clamp.detail.operands.count == 3,
                  let source = clamp.detail.operands[1].operand.register,
                  clamp.detail.operands[2].operand.register?.kind == .zero,
                  clamp.detail.operands[0].operand.register?.widthBits == 64 || loadUsesLow32
            else { return nil }
            for index in stride(from: clamp.index - 1, through: 0, by: -1) {
                // Calls do not preserve NZCV, even if the source index lives in
                // a callee-saved register and the call itself sets no flags.
                guard let detail = block[index].detail, block[index].controlFlow != .call else { return nil }
                if detail.id == AARCH64_INS_ALIAS_CMP || detail.id == AARCH64_INS_SUBS {
                    let operands = detail.id == AARCH64_INS_SUBS ? Array(detail.operands.dropFirst()) : detail.operands
                    guard operands.count == 2, let compared = operands[0].operand.register,
                          compared.key == source.key, let k = operands[1].shiftedImmediate, k >= 0,
                          // Flags compare the old source. SUBS must not replace
                          // it with the subtraction result selected by CSEL.
                          !writes(detail, source.key),
                          // The clamp must bound every bit the table load reads.
                          compared.widthBits == 64 || loadUsesLow32
                    else { return nil }
                    limit = UInt64(k)
                    break
                }
                if detail.updatesFlags || writes(detail, source.key) { return nil }
            }
            guard limit != nil else { return nil }
        }

        // Otherwise the guard: the block before is entered only by fall-through
        // from `b.hi`, after `cmp xI, #k` with nothing writing xI in between.
        if limit == nil {
        guard start >= 2, !internalTargets.contains(instructions[start].address),
              let conditional = instructions[start - 1].detail,
              conditional.id == AARCH64_INS_B, conditional.conditionCode == AArch64CC_HI
        else { return nil }
        for index in stride(from: start - 2, through: 0, by: -1) {
            let insn = instructions[index]
            guard let detail = insn.detail else { return nil }
            if let flow = insn.controlFlow, flow != .sequential { return nil }
            if detail.id == AARCH64_INS_ALIAS_CMP || detail.id == AARCH64_INS_SUBS {
                // `cmp xI, #k` (Capstone: `subs xzr, xI, #k` or its CMP alias).
                let operands = detail.id == AARCH64_INS_SUBS ? Array(detail.operands.dropFirst()) : detail.operands
                guard operands.count == 2, let compared = operands[0].operand.register,
                      compared.key == guarded,
                      let k = operands[1].shiftedImmediate, k >= 0,
                      !writes(detail, guarded),
                      // A 32-bit compare bounds only the low half: the load
                      // must read only that half, or the index must be that
                      // half zero-extended.
                      compared.widthBits == 64 || loadUsesLow32 || indexIsCopiedWord
                else { return nil }
                limit = UInt64(k)
                break
            }
            if detail.updatesFlags || writes(detail, guarded) { return nil }
            if internalTargets.contains(insn.address) { return nil }
        }
        }
        guard let limit, limit < 4096 else { return nil }

        let count = Int(limit) + 1
        guard ranges.holdsBytes(at: tableAddress, count: count * entrySize),
              let (offset, _) = ranges.fileBytes(at: tableAddress),
              let bytes: [UInt8] = try? machO.readElements(offset: offset, numberOfElements: count * entrySize)
        else { return nil }
        let anchor = UInt64(bitPattern: anchorImmediate)
        var targets: [UInt64] = []
        for case_ in 0 ..< count {
            let target: UInt64
            switch entrySize {
            case 1:
                target = anchor &+ UInt64(bytes[case_]) &* 4
            case 2:
                target = anchor &+ (UInt64(bytes[2 * case_]) | UInt64(bytes[2 * case_ + 1]) << 8) &* 4
            default:
                let raw = (0 ..< 4).reduce(UInt32(0)) { $0 | UInt32(bytes[4 * case_ + $1]) << (8 * UInt32($1)) }
                target = anchor &+ UInt64(bitPattern: Int64(Int32(bitPattern: raw)))
            }
            guard addresses.contains(target) else { return nil }
            targets.append(target)
        }
        return targets
    }

    /// The bound of an index that is `and xS, xT, #(2^n - 1)`: the mask.
    ///
    /// An unoptimized switch over every value of a byte has no guard. It
    /// masks the subject and, at -Onone, spills the index and loads it
    /// back before the table:
    ///
    ///     and  x8, x8, #0xff
    ///     str  x8, [sp, #16]
    ///     ldr  x11, [sp, #16]
    ///     ldrsw x9, [x10, x11, lsl #2]
    ///
    /// The reload is followed only when the store is the instruction
    /// right before it, to the same base and offset at the same 64-bit
    /// width, so nothing can come between them and the base is the
    /// same address in both. The mask must
    /// write the whole 64-bit index: a 32-bit `and` zero-extends, a
    /// 64-bit one bounds every bit.
    private static func maskedIndexBound(of index: PhysReg, before position: Int, in block: [Instruction]) -> UInt64? {
        var key = index.key
        func lastWrite(of key: String, before position: Int) -> (index: Int, detail: StructuredInsn)? {
            for index in stride(from: position - 1, through: 0, by: -1) {
                guard let detail = block[index].detail, block[index].controlFlow != .call else { return nil }
                if writes(detail, key) { return (index, detail) }
            }
            return nil
        }
        guard var definition = lastWrite(of: key, before: position) else { return nil }
        if definition.detail.id == AARCH64_INS_LDR || definition.detail.id == AARCH64_INS_LDUR {
            guard !definition.detail.writeback, definition.detail.operands.count == 2,
                  definition.detail.operands[0].operand.register?.widthBits == 64,
                  case .memory(let base?, nil, let displacement) = definition.detail.operands[1].operand,
                  definition.index >= 1, let store = block[definition.index - 1].detail,
                  store.id == AARCH64_INS_STR || store.id == AARCH64_INS_STUR,
                  !store.writeback, store.operands.count == 2,
                  let stored = store.operands[0].operand.register, stored.kind == .gpr, stored.widthBits == 64,
                  case .memory(let storeBase?, nil, let storeDisplacement) = store.operands[1].operand,
                  storeBase == base, storeDisplacement == displacement
            else { return nil }
            key = stored.key
            guard let earlier = lastWrite(of: key, before: definition.index - 1) else { return nil }
            definition = earlier
        }
        guard definition.detail.id == AARCH64_INS_AND, definition.detail.operands.count == 3,
              definition.detail.operands[0].operand.register?.kind == .gpr,
              definition.detail.operands[1].operand.register != nil,
              let mask = definition.detail.operands[2].operand.immediateValue,
              mask > 0, mask & (mask + 1) == 0
        else { return nil }
        return UInt64(mask)
    }

    private static let callerSaved: Set<String> = Set((0...17).map { "x\($0)" } + ["x30"])

    /// Whether `detail` writes the register with `key` (its first operand, the
    /// destination for every instruction this recognizer looks at, plus the
    /// second destination of a load pair).
    /// The source of `mov wI, wS`: a 32-bit register move, which writes
    /// the whole of xI with wS zero-extended.
    private static func zeroExtendedWordSource(of detail: StructuredInsn) -> PhysReg? {
        guard detail.id == AARCH64_INS_MOV, detail.operands.count == 2,
              detail.operands[0].operand.register?.widthBits == 32
        else { return nil }
        return detail.operands[1].operand.register
    }

    private static func writes(_ detail: StructuredInsn, _ key: String) -> Bool {
        switch detail.id {
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STRB, AARCH64_INS_STRH,
             AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
            return detail.writeback && detail.operands.contains { $0.operand.isMemory && memoryBase($0)?.key == key }
        case AARCH64_INS_LDP, AARCH64_INS_LDPSW:
            return detail.operands.prefix(2).contains { $0.operand.register?.key == key }
        default:
            if detail.writeback, detail.operands.contains(where: { $0.operand.isMemory && memoryBase($0)?.key == key }) {
                return true
            }
            return detail.operands.first?.operand.register?.key == key
        }
    }

    private static func memoryBase(_ operand: StructuredOperandInfo) -> PhysReg? {
        if case .memory(let base, _, _) = operand.operand { return base }
        return nil
    }
}
