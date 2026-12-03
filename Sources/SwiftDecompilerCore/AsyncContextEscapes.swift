import Ccapstone

/// Escape detection is a MAY analysis: an alias on either incoming path can
/// let a callee mutate the context. Value recovery's intersection meet would
/// lose exactly the aliases this check must retain.
struct AsyncContextEscapes {
    var iterationsPerBlock = 64

    /// The frame record's save (`frameRecordSave`), and every later
    /// 64-bit store to the same word through the frame pointer
    /// (`stur x8, [x29, #-8]`): an await's resume funclet puts its own
    /// context there, loaded from the callee context's Parent word. The
    /// word is read back only into x22, so what is stored there is no
    /// alias anything else can write through. Only stores before the
    /// frame pointer is next written count.
    static func frameRecordStores(in instructions: [Instruction]) -> Set<UInt64> {
        guard let save = frameRecordSave(in: instructions),
              let start = instructions.firstIndex(where: { $0.address == save }) else { return [] }
        var stores: Set<UInt64> = [save]
        var framePointerSet = false
        for insn in instructions[(start + 1)...] {
            guard let detail = insn.detail else { return [save] }
            // The epilogue restores the caller's x29: a store through it
            // after that is no store to this frame's record.
            if framePointerSet, detail.writtenRegisterKeys.contains("x29") { break }
            if detail.id == AARCH64_INS_ADD, detail.operands.first?.operand.register?.number == 29 {
                framePointerSet = true
                continue
            }
            guard framePointerSet, detail.id == AARCH64_INS_STUR || detail.id == AARCH64_INS_STR,
                  detail.operands.count == 2, !detail.writeback,
                  case .register(let value) = detail.operands[0].operand, value.kind == .gpr, value.widthBits == 64,
                  case .memory(let base?, nil, -8) = detail.operands[1].operand,
                  base.kind == .gpr, base.number == 29
            else { continue }
            stores.insert(insn.address)
        }
        return stores
    }

    /// The address of the store that saves x22 in the async frame record,
    /// when it is proven to be that and nothing else reaches the slot.
    ///
    /// A funclet that makes a call opens the extended frame record: `orr
    /// x29, x29, #0x1000000000000000; sub sp, …; stp x29, x30, [sp, #N+8];
    /// str x22, [sp, #N]; add x29, sp, #N+8`. The word below the frame
    /// pointer holds the context for unwinders. It is no alias the
    /// function can write through, provided:
    ///
    /// - the tag, the store and the `add x29, sp, #N+8` are in the
    ///   straight line from the entry, before any call or branch, with sp
    ///   unchanged between the store and the add;
    /// - nothing loads any byte of that slot except back into x22;
    /// - after x29 is set, neither it nor sp is read as a value by an
    ///   instruction that writes anything but sp or x29, so no address in
    ///   the frame is computed into another register or stored.
    static func frameRecordSave(in instructions: [Instruction]) -> UInt64? {
        func isFramePointer(_ register: PhysReg) -> Bool { register.kind == .gpr && register.number == 29 }
        var tagged = false
        var candidate: (address: UInt64, displacement: Int64, index: Int)?
        var proven: (address: UInt64, displacement: Int64, index: Int)?
        for (index, insn) in instructions.enumerated() {
            guard let detail = insn.detail else { return nil }
            switch insn.controlFlow {
            case .call?, .branch?, .conditionalBranch?, .return?: break
            default:
                let registers = detail.operands.compactMap(\.operand.register)
                if detail.id == AARCH64_INS_ORR, registers.count == 2, registers.allSatisfy(isFramePointer),
                   case .immediate(0x1000_0000_0000_0000)? = detail.operands.last?.operand {
                    tagged = true
                } else if detail.id == AARCH64_INS_STR, !detail.writeback, detail.operands.count == 2,
                          case .register(let source) = detail.operands[0].operand,
                          source.kind == .gpr, source.number == 22, source.widthBits == 64,
                          case .memory(let base?, nil, let displacement) = detail.operands[1].operand,
                          base.kind == .stackPointer, displacement >= 0 {
                    // Only the save the frame pointer is then set above is
                    // exempt: any other store of x22 stays an alias.
                    guard tagged else { return nil }
                    candidate = (insn.address, displacement, index)
                } else if let saved = candidate, detail.id == AARCH64_INS_ADD, detail.operands.count == 3,
                          case .register(let destination) = detail.operands[0].operand, isFramePointer(destination),
                          case .register(let source) = detail.operands[1].operand, source.kind == .stackPointer,
                          case .immediate(let offset) = detail.operands[2].operand, offset == saved.displacement + 8 {
                    proven = (saved.address, saved.displacement, index)
                } else if candidate != nil, detail.writtenRegisterKeys.contains("sp") {
                    return nil
                }
                if proven == nil { continue }
            }
            break
        }
        guard let proven else { return nil }
        let loads: Set<UInt32> = Set([
            AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP, AARCH64_INS_LDNP,
            AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_LDRH, AARCH64_INS_LDURH,
            AARCH64_INS_LDRSB, AARCH64_INS_LDURSB, AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
            AARCH64_INS_LDRSW, AARCH64_INS_LDURSW,
        ].map(\.rawValue))
        for (index, insn) in instructions.enumerated() {
            guard let detail = insn.detail else { return nil }
            if loads.contains(detail.id.rawValue),
               let memory = detail.operands.first(where: { $0.operand.isMemory }),
               case .memory(let base?, _, let displacement) = memory.operand {
                // The slot is [N, N+8) from sp and [-8, 0) from x29.
                let slot: Int64? = base.kind == .stackPointer ? proven.displacement : isFramePointer(base) ? -8 : nil
                let pair = detail.id == AARCH64_INS_LDP || detail.id == AARCH64_INS_LDNP
                if let slot, displacement < slot + 8, displacement + (pair ? 16 : 8) > slot {
                    let destinations = detail.operands.filter { !$0.operand.isMemory }.compactMap(\.operand.register)
                    guard !pair, displacement == slot, destinations.count == 1, let destination = destinations.first,
                          destination.kind == .gpr, destination.number == 22, destination.widthBits == 64
                    else { return nil }
                }
            }
            guard index > proven.index else { continue }
            let readsFrameAddress = detail.operands.contains { info in
                guard info.isRead, case .register(let register) = info.operand else { return false }
                return register.kind == .stackPointer || isFramePointer(register)
            }
            if readsFrameAddress, !detail.writtenRegisterKeys.isSubset(of: ["sp", "x29"]) { return nil }
            if readsFrameAddress, detail.operands.contains(where: { $0.operand.isMemory && $0.isWritten }) { return nil }
        }
        return proven.address
    }

    func lowestOffset(in function: DisassembledFunction, terminalBranches: Set<UInt64> = []) -> Int? {
        lowestOffset(in: function, terminalBranches: terminalBranches, cfg: function.controlFlowGraph)
    }

    func lowestOffset(
        in function: DisassembledFunction, terminalBranches: Set<UInt64>, cfg: FunctionCFG,
        exemptStores: Set<UInt64> = []
    ) -> Int? {
        cfg.observeUse(of: function, consumer: "async-context-escapes")
        let blocks = cfg.blocks
        guard !blocks.isEmpty else { return nil }
        let frameRecordStores = Self.frameRecordStores(in: function.instructions)
        var outputs: [UInt64: Set<Int>] = [:]
        var work = blocks.map(\.startAddress)
        var queued = Set(work)
        var cursor = 0
        var escapes: [UInt64: Int] = [:]
        let cap = blocks.count * iterationsPerBlock + 16
        while cursor < work.count {
            guard cursor < cap else {
                Probe.record(.contextEscapeCap, at: function.startAddress,
                             ["blocks": .int(blocks.count), "cap": .int(cap)])
                return Int.min // no slot is proven past an incomplete analysis
            }
            let address = work[cursor]
            cursor += 1
            queued.remove(address)
            guard let id = cfg.block(startingAt: address) else { continue }
            let block = blocks[id]
            let incoming = block.predecessorIDs.map { blocks[$0].startAddress }
            var contexts = incoming.reduce(into: Set<Int>()) { $0.formUnion(outputs[$1] ?? []) }
            if address == function.startAddress { contexts.insert(22) }
            // An isolated landing pad has no modeled incoming edge or register
            // state. Its callee-saved registers may carry a context alias.
            if incoming.isEmpty, address != function.startAddress { contexts.formUnion(19...28) }
            for insn in function.instructions[block.range] {
                guard let detail = insn.detail else {
                    Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("missing-detail")])
                    return Int.min
                }
                if insn.controlFlow == .branch, insn.branchTarget == nil,
                   function.switchTargets[insn.address] == nil, !terminalBranches.contains(insn.address) {
                    Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("unresolved-indirect-flow")])
                    return Int.min
                }
                if insn.controlFlow == .call {
                    contexts = contexts.filter { (19...28).contains($0) }
                    continue
                }
                if detail.writeback, detail.operands.contains(where: { info in
                    if case .memory(let base?, _, _) = info.operand {
                        return base.kind == .gpr && contexts.contains(base.number)
                    }
                    return false
                }) {
                    // The set carries pointer identity, not a changing byte
                    // offset. Never trust subsequent zero-offset reloads after
                    // a context base was advanced by an addressing mode.
                    Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("context-writeback")])
                    return Int.min
                }
                // A context pointer stored anywhere can be reloaded through an
                // alias this register-only analysis does not represent. Decline
                // rather than lose that possible pointer at a stack/heap spill.
                let memory = detail.operands.first { $0.operand.isMemory }
                let readOnlyLoad = [
                    AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP, AARCH64_INS_LDNP,
                    AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_LDRH, AARCH64_INS_LDURH,
                    AARCH64_INS_LDRSB, AARCH64_INS_LDURSB, AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
                    AARCH64_INS_LDRSW, AARCH64_INS_LDURSW,
                ].contains(detail.id)
                if !frameRecordStores.contains(insn.address), !exemptStores.contains(insn.address),
                   detail.operands.contains(where: { $0.operand.isMemory }), !readOnlyLoad, detail.operands.contains(where: { info in
                    guard let reg = info.operand.register else { return false }
                    return reg.kind == .gpr && contexts.contains(reg.number)
                }) {
                    Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("stored-context-pointer")])
                    return Int.min
                }
                if let memory, case .memory(let base?, let index, let displacement) = memory.operand,
                   base.kind == .gpr, contexts.contains(base.number) {
                    // Only aligned, exact 64-bit integer stores are represented
                    // in asyncSlotStores. Narrow, vector, indexed, overlapping or
                    // unmodelled writes cannot leave chain-wide constants intact.
                    let modeledStore = [AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP].contains(detail.id)
                        && index == nil && displacement % 8 == 0
                        && detail.operands.prefix { !$0.operand.isMemory }.allSatisfy {
                            ($0.operand.register?.kind == .gpr || $0.operand.register?.kind == .zero)
                                && $0.operand.register?.widthBits == 64
                        }
                    if !modeledStore && !readOnlyLoad {
                        Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("unmodelled-context-memory")])
                        return Int.min
                    }
                }
                // Inspect every source before killing the destination. Conditional
                // copies and a context in operand 2 are possible aliases too. An
                // exported interior address has no proven write footprint: a
                // callee can write at a negative offset, so lower slots are unsafe.
                let comparesOnly: Bool
                switch detail.id {
                case AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
                    comparesOnly = true
                default: comparesOnly = false
                }
                if !comparesOnly, !detail.operands.contains(where: { $0.operand.isMemory }),
                   detail.operands.first?.operand.register != nil,
                   detail.operands.dropFirst().contains(where: { info in
                       guard let source = info.operand.register else { return false }
                       return source.kind == .gpr && contexts.contains(source.number)
                   }) {
                    escapes[insn.address] = Int.min
                }
                let loaded: Set<Int> = {
                    let paired = detail.id == AARCH64_INS_LDP || detail.id == AARCH64_INS_LDNP
                    guard paired || detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR,
                          detail.operands.count >= (paired ? 3 : 2),
                          case .memory(let base?, nil, let displacement) = detail.operands[paired ? 2 : 1].operand,
                          base.kind == .gpr, contexts.contains(base.number)
                    else { return [] }
                    var aliases: Set<Int> = []
                    for index in 0..<(paired ? 2 : 1) {
                        guard let dest = detail.operands[index].operand.register,
                              dest.kind == .gpr, dest.widthBits == 64,
                              displacement + Int64(index * 8) == 0 else { continue }
                        aliases.insert(dest.number)
                    }
                    return aliases
                }()
                // A load of parent-pointer bits is safe for this register-only
                // model only when the complete pointer becomes a tracked GPR
                // alias. Indexed, partial or SIMD reads may reconstruct a pointer
                // later through register banks the alias set does not represent.
                if readOnlyLoad, let memory,
                   case .memory(let base?, let index, let displacement) = memory.operand,
                   base.kind == .gpr, contexts.contains(base.number),
                   index != nil || (displacement < 8 && loaded.isEmpty) {
                    Probe.record(.contextEscapeUnknown, at: insn.address, ["reason": .label("unproven-parent-pointer-load")])
                    return Int.min
                }
                // Compare/test aliases write NZCV only, even if a decoder's
                // operand-access flags incorrectly label an input as written.
                switch detail.id {
                case AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
                    break
                default:
                    for key in detail.writtenRegisterKeys {
                        guard key.hasPrefix("x"), let number = Int(key.dropFirst()), number != 22 else { continue }
                        contexts.remove(number)
                    }
                }
                contexts.formUnion(loaded)
            }
            if outputs[address] != contexts {
                outputs[address] = contexts
                for successor in block.successorIDs {
                    let next = blocks[successor].startAddress
                    if queued.insert(next).inserted { work.append(next) }
                }
            }
        }
        for (address, offset) in escapes.sorted(by: { $0.key < $1.key }) {
            Probe.record(.contextEscape, at: address, ["offset": .int(offset)])
        }
        return escapes.values.min()
    }
}
