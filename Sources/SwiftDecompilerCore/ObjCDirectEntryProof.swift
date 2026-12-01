import Ccapstone
import Foundation

/// Entry evidence that a body is an `objc_direct` instance method.
///
/// A direct method is called by its symbol, not through `objc_msgSend`,
/// so nothing filters a nil receiver for it. Clang opens every direct
/// instance method with that test itself (`CGObjC.cpp`,
/// `GenerateDirectMethodPrologue`: `if (self == nil) return zero`), and
/// the test survives optimization because nothing proves self non-nil:
///
///     -[DPBox scale:by:]:  cbz x0, <ret>            // -O1
///     -[DPBox second:of:]: cmp x0, #0; csel x0, xzr, x2, eq; ret
///     -O0: str x0, [sp, #16]; ldr x8, [sp, #16]; cbnz x8, <body>;
///          stur wzr, [x29, #-4]; … ldur w0, [x29, #-4]; ret
///
/// An ordinary IMP is reached only with a receiver the runtime already
/// tested, and does not open this way.
///
/// The proof walks the one path a nil receiver takes, with x0 zero and
/// everything else unknown. It holds where that path reaches a `ret`
/// with x0 still zero, having decided at least one branch or select on
/// the receiver, without a call, a store outside the frame or a branch
/// it cannot decide, inside a step limit that also ends a loop. A bare
/// `ret` decides nothing and proves nothing.
enum ObjCDirectEntryProof {
    /// The most instructions the nil path may run. -O0 spills every
    /// argument before the test.
    static let stepLimit = 64

    private struct Value {
        var bits: UInt64
        /// Derived from the receiver alone.
        var fromSelf: Bool
    }

    /// A frame word, by its offset from sp.
    private struct Slot: Hashable {
        var offset: Int64
        var bytes: Int
    }

    static func nilReceiverReturnsZero(_ function: DisassembledFunction) -> Bool {
        let instructions = function.instructions
        let indexByAddress = Dictionary(
            instructions.enumerated().map { ($1.address, $0) }, uniquingKeysWith: { first, _ in first })
        guard var index = indexByAddress[function.startAddress] else { return false }

        var registers: [String: Value] = ["x0": Value(bits: 0, fromSelf: true)]
        var slots: [Slot: Value] = [:]
        // Z of the last compare, where both sides were known.
        var zero: (set: Bool, fromSelf: Bool)?
        // x29 - sp, once x29 is set from sp: before that it is the
        // caller's frame, and a store through it is an effect.
        var frameDelta: Int64?
        var decidedOnSelf = false

        func value(_ register: PhysReg) -> Value? {
            switch register.kind {
            case .zero: return Value(bits: 0, fromSelf: false)
            case .gpr:
                guard var known = registers[register.key] else { return nil }
                if register.widthBits == 32 { known.bits &= 0xffff_ffff }
                return known
            default: return nil
            }
        }
        /// The offset from sp of `displacement` off a frame base.
        func frameOffset(_ base: PhysReg?, _ displacement: Int64) -> Int64? {
            guard let base else { return nil }
            if base.kind == .stackPointer { return displacement }
            return base.key == "x29" ? frameDelta.map { $0 + displacement } : nil
        }
        func jump(to target: UInt64?) -> Bool {
            guard let target, let next = indexByAddress[target] else { return false }
            index = next
            return true
        }

        for _ in 0 ..< stepLimit {
            guard index < instructions.count else { return false }
            let insn = instructions[index]
            guard let detail = insn.detail else { return false }
            let mnemonic = insn.text.prefix { $0 != "\t" && $0 != " " }
            let operands = detail.operands

            switch insn.controlFlow {
            case .return?:
                return decidedOnSelf && registers["x0"]?.bits == 0
            case .call?:
                return false
            case .branch?, .conditionalBranch?:
                switch mnemonic {
                case "b":
                    guard jump(to: insn.branchTarget) else { return false }
                case "cbz", "cbnz":
                    guard let tested = operands.first?.operand.register, let known = value(tested) else { return false }
                    decidedOnSelf = decidedOnSelf || known.fromSelf
                    if (known.bits == 0) == (mnemonic == "cbz") {
                        guard jump(to: insn.branchTarget) else { return false }
                    } else {
                        index += 1
                    }
                case "b.eq", "b.ne":
                    guard let zero else { return false }
                    decidedOnSelf = decidedOnSelf || zero.fromSelf
                    if zero.set == (mnemonic == "b.eq") {
                        guard jump(to: insn.branchTarget) else { return false }
                    } else {
                        index += 1
                    }
                default:
                    return false
                }
                continue
            case nil, .sequential?:
                break
            default:
                return false
            }

            // A store: into the frame it is tracked, anywhere else the
            // nil path has an effect.
            if let memory = operands.first(where: { $0.operand.isMemory && $0.isWritten }) {
                guard case .memory(let base, nil, let displacement) = memory.operand,
                      var offset = frameOffset(base, displacement), let base
                else { return false }
                let plain = (mnemonic == "str" || mnemonic == "stur" || mnemonic == "stp") && !detail.writeback
                if plain {
                    for source in operands.compactMap({ $0.operand.register }) {
                        let bytes = source.widthBits / 8
                        slots = slots.filter { $0.key.offset + Int64($0.key.bytes) <= offset
                            || offset + Int64(bytes) <= $0.key.offset }
                        if bytes == 4 || bytes == 8, let known = value(source) {
                            slots[Slot(offset: offset, bytes: bytes)] = known
                        }
                        offset += Int64(bytes)
                    }
                } else {
                    // Another width, or a base that moves: nothing is kept.
                    slots = [:]
                    if detail.writeback {
                        registers[base.key] = nil
                        frameDelta = nil
                    }
                }
                index += 1
                continue
            }

            var result: Value?
            var destination: PhysReg?
            var newFrameDelta: Int64?
            switch mnemonic {
            case "mov":
                if operands.count == 2, let target = operands[0].operand.register {
                    destination = target
                    if let source = operands[1].operand.register {
                        result = value(source)
                        // Applied only where x29 is what is written.
                        if source.kind == .stackPointer { newFrameDelta = 0 }
                    } else if let immediate = operands[1].shiftedImmediate {
                        result = Value(bits: UInt64(bitPattern: immediate), fromSelf: false)
                    }
                }
            case "add":
                if operands.count == 3, operands[1].operand.register?.kind == .stackPointer {
                    newFrameDelta = operands[2].shiftedImmediate
                }
            case "ldr", "ldur":
                if operands.count == 2, let target = operands[0].operand.register,
                   case .memory(let base, nil, let displacement) = operands[1].operand,
                   let offset = frameOffset(base, displacement) {
                    destination = target
                    result = slots[Slot(offset: offset, bytes: target.widthBits / 8)]
                }
            case "cmp":
                if operands.count == 2, let lhs = operands[0].operand.register.flatMap(value) {
                    let rhs = operands[1].operand.register.flatMap(value)
                        ?? operands[1].shiftedImmediate.map { Value(bits: UInt64(bitPattern: $0), fromSelf: false) }
                    zero = rhs.map { (lhs.bits == $0.bits, lhs.fromSelf || $0.fromSelf) }
                } else {
                    zero = nil
                }
                index += 1
                continue
            case "csel", "csinc":
                if operands.count == 3, let target = operands[0].operand.register, let zero,
                   detail.conditionCode == AArch64CC_EQ || detail.conditionCode == AArch64CC_NE,
                   let whenTrue = operands[1].operand.register, let whenFalse = operands[2].operand.register {
                    destination = target
                    decidedOnSelf = decidedOnSelf || zero.fromSelf
                    if zero.set == (detail.conditionCode == AArch64CC_EQ) {
                        result = value(whenTrue)
                    } else if var other = value(whenFalse) {
                        if mnemonic == "csinc" { other.bits &+= 1 }
                        result = other
                    }
                }
            default:
                break
            }

            if detail.updatesFlags { zero = nil }
            for key in detail.writtenRegisterKeys {
                registers[key] = nil
                // sp moved: every offset is stale. x29 moved: so is its.
                if key == "sp" { slots = [:]; frameDelta = nil }
                if key == "x29" { frameDelta = newFrameDelta }
            }
            if let destination, destination.kind == .gpr, var result {
                if destination.widthBits == 32 { result.bits &= 0xffff_ffff }
                registers[destination.key] = result
            }
            index += 1
        }
        return false
    }
}
