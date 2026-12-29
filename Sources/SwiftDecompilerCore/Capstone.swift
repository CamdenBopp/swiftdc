import Foundation
import Ccapstone

/// Control-flow classification of an instruction, from Capstone's instruction
/// groups. This is the structural information `llvm-objdump` text doesn't give.
public enum ControlFlow: String, Sendable {
    case sequential
    case branch             // unconditional (b, br)
    case conditionalBranch  // b.cond, cbz/cbnz, tbz/tbnz
    case call               // bl, blr
    case `return`           // ret
}

/// A structurally-decoded ARM64 instruction.
public struct DecodedInstruction: Sendable {
    public let address: UInt64
    public let size: Int
    public let mnemonic: String
    public let operands: String
    public let controlFlow: ControlFlow
    /// Resolved absolute target for direct branches/calls, when statically known.
    public let branchTarget: UInt64?
    /// Structured operands from Capstone's detail mode. Nil only if detail is
    /// unavailable.
    public let detail: StructuredInsn?

    /// `mnemonic` + `operands` as a single assembly string.
    public var text: String { operands.isEmpty ? mnemonic : "\(mnemonic)\t\(operands)" }
}

/// Thin wrapper over the Capstone C library for in-process ARM64 decoding.
///
/// Decodes raw `__text` bytes directly (no subprocess), and — unlike parsing
/// objdump text — yields each instruction's control-flow class and branch
/// target, the foundation for basic-block / CFG recovery.
final class CapstoneEngine {
    private var handle: csh
    /// One C record, overwritten by the iterator. Every result is copied to
    /// owned Swift values before the next decode or a later call can reuse it.
    private let instruction: UnsafeMutablePointer<cs_insn>

    init?() {
        var openedHandle: csh = 0
        guard cs_open(CS_ARCH_AARCH64, CS_MODE_LITTLE_ENDIAN, &openedHandle) == CS_ERR_OK else { return nil }
        // Detail mode is required for cs_insn_group (control-flow groups).
        guard cs_option(openedHandle, CS_OPT_DETAIL, UInt(CS_OPT_ON.rawValue)) == CS_ERR_OK,
              let cache = cs_malloc(openedHandle) else {
            cs_close(&openedHandle)
            return nil
        }
        handle = openedHandle
        instruction = cache
    }

    deinit {
        cs_free(instruction, 1)
        cs_close(&handle)
    }

    /// Disassemble `code` as ARM64 starting at virtual address `address`.
    /// Decode `code` in full, resynchronising past bytes Capstone cannot decode.
    ///
    /// Capstone stops at an undecodable instruction — it does not skip and
    /// continue. Stopping iteration there would truncate the moment it meets
    /// anything that is not a valid instruction,
    /// and `__text` is full of such things: inline data, alignment padding,
    /// jump tables, and arm64e forms this build of Capstone may not know.
    ///
    /// Taking that first result as "the decode" is a silent-truncation bug of
    /// exactly the shape the empty-result rule exists to catch. On SwiftUI it
    /// stopped after 4,040 instructions — 285 of 105,647 functions, 0.27%,
    /// with the output looking entirely normal.
    ///
    /// ARM64 instructions are fixed-width 4-byte aligned, so recovery is exact
    /// rather than heuristic: on a stall, skip exactly one instruction slot and
    /// resume. No guessing about where the stream realigns, because it cannot
    /// drift.
    ///
    /// `includeText: false` leaves `mnemonic` and `operands` empty, for a caller
    /// that takes its text from elsewhere (the objdump path): two strings per
    /// instruction, most too long for Swift's inline form.
    func disassemble(_ code: Data, address: UInt64, includeText: Bool = true) -> [DecodedInstruction] {
        guard !code.isEmpty else { return [] }
        var results: [DecodedInstruction] = []

        code.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            var offset = 0
            while offset < code.count {
                var next: UnsafePointer<UInt8>? = base + offset
                var remaining = code.count - offset
                var pc = address &+ UInt64(offset)
                if cs_disasm_iter(handle, &next, &remaining, &pc, instruction) {
                    append(instruction, count: 1, includeText: includeText, into: &results)
                    offset += max(Int(instruction.pointee.size), Self.instructionSize)
                } else {
                    // A failed decode may leave the C cache partially changed.
                    // Never publish it; resume at the next fixed-width slot.
                    Probe.record(.decodeSkippedSlot, at: address &+ UInt64(offset))
                    // A word the code before it runs into still occupies
                    // its slot. Dropping it left the listing with no line
                    // there and let the tracer carry every register across
                    // an instruction nobody read (`tchangef` until Capstone
                    // 6.0.102). It goes out as a word with no decode, which
                    // every consumer already treats as able to write
                    // anything. A word nothing falls into (after a return
                    // or a jump, or before any instruction) is what
                    // `__text` is full of: literal pools, padding, jump
                    // tables. Those stay out, so bytes of which nothing
                    // decodes are still an empty result.
                    let fallenInto = results.last.map {
                        $0.controlFlow != .branch && $0.controlFlow != .return && !Self.traps.contains($0.detail?.id ?? AARCH64_INS_INVALID)
                    } ?? false
                    if fallenInto, offset + Self.instructionSize <= code.count {
                        let word = (0..<Self.instructionSize).reduce(UInt32(0)) {
                            $0 | UInt32(base[offset + $1]) << UInt32($1 * 8)
                        }
                        results.append(DecodedInstruction(
                            address: address &+ UInt64(offset), size: Self.instructionSize,
                            mnemonic: includeText ? Self.undecodedMnemonic : "",
                            operands: includeText ? "0x" + String(word, radix: 16) : "",
                            controlFlow: .sequential, branchTarget: nil, detail: nil))
                    }
                    offset += Self.instructionSize
                }
            }
        }
        return results
    }

    /// Instructions that end a path without being a return or a jump. A
    /// small word in a table decodes as `udf`, so a table's next word is
    /// not something code runs into.
    private static let traps: [aarch64_insn] = [AARCH64_INS_UDF, AARCH64_INS_BRK, AARCH64_INS_HLT]

    /// What a word Capstone cannot decode prints as, as llvm-objdump does.
    static let undecodedMnemonic = ".long"

    /// ARM64's fixed instruction width — the resynchronisation stride.
    private static let instructionSize = 4

    private func append(
        _ insns: UnsafeMutablePointer<cs_insn>,
        count: Int,
        includeText: Bool,
        into results: inout [DecodedInstruction]
    ) {
        // No reserveCapacity here: it allocates exactly what it is asked for,
        // so reserving per batch copies the whole result array once per batch.
        for index in 0..<count {
                let pointer = insns + index
                let insn = pointer.pointee
                let detail = StructuredInsn.decode(insn)
                let flow = controlFlow(of: pointer, detail: detail)
                // The branch target is the last immediate operand — true for
                // every direct form (`b 0x…`, `cbz x0, 0x…`, `tbz w0, #3, 0x…`),
                // and absent for indirect ones, which is exactly right.
                let target: UInt64? = (flow == .branch || flow == .conditionalBranch || flow == .call)
                    ? detail?.branchTargetOperand.map(UInt64.init(bitPattern:))
                    : nil
                results.append(
                    DecodedInstruction(
                        address: insn.address,
                        size: Int(insn.size),
                        mnemonic: includeText ? Self.string(insn.mnemonic) : "",
                        operands: includeText ? Self.string(insn.op_str) : "",
                        controlFlow: flow,
                        branchTarget: target,
                        detail: detail
                    )
                )
        }
    }

    // MARK: - Helpers

    private func inGroup(_ pointer: UnsafePointer<cs_insn>, _ group: cs_group_type) -> Bool {
        cs_insn_group(handle, pointer, UInt32(group.rawValue))
    }

    /// A jump is conditional iff it carries a real condition code, or is one of
    /// the compare-and-branch forms (which encode their condition in the opcode
    /// rather than in `cc`).
    ///
    /// This replaced a mnemonic denylist (`mnemonic == "b" || mnemonic == "br"`)
    /// that misclassified every pointer-auth branch — `braa`, `braaz`, `brab`,
    /// `brabz` — as conditional. Those are unconditional indirect tail calls, and
    /// calling them conditional made `CFG.successors` invent a fall-through edge
    /// that does not exist, on every arm64e stub island and tail call. arm64e is
    /// the default for shipping Apple binaries, so this was wrong nearly
    /// everywhere it mattered.
    private static let compareAndBranch: Set<UInt32> = [
        AARCH64_INS_CBZ, AARCH64_INS_CBNZ, AARCH64_INS_TBZ, AARCH64_INS_TBNZ,
    ].map(\.rawValue).reduce(into: Set()) { $0.insert($1) }

    private func controlFlow(of pointer: UnsafePointer<cs_insn>, detail: StructuredInsn?) -> ControlFlow {
        if inGroup(pointer, CS_GRP_RET) { return .return }
        if inGroup(pointer, CS_GRP_CALL) { return .call }
        guard inGroup(pointer, CS_GRP_JUMP) else { return .sequential }
        guard let detail else {
            // No detail: assume the weaker claim.
            Probe.record(.decodeJumpWithoutDetail, at: pointer.pointee.address)
            return .conditionalBranch
        }
        if Self.compareAndBranch.contains(detail.id.rawValue) { return .conditionalBranch }
        let cc = detail.conditionCode
        let conditional = cc != AArch64CC_Invalid && cc != AArch64CC_AL && cc != AArch64CC_NV
        return conditional ? .conditionalBranch : .branch
    }

    /// Convert a fixed-size C char array (imported as a tuple) to a String.
    private static func string<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            guard let base = raw.baseAddress else { return "" }
            return String(cString: base.assumingMemoryBound(to: CChar.self))
        }
    }

}
