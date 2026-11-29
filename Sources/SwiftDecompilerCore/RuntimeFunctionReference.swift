import MachOKit
import Ccapstone

/// An exact function symbol and the image supplying it. Constructed only from
/// a two-level import without an addend, or an exact runtime-image export.
struct RuntimeFunctionReference: Sendable, Equatable {
    let rawSymbol: String
    let libraryName: String

    /// A complete import island may only prepare x16/x17 and jump through x16.
    /// Tracing an arbitrary prefix that happens to leave x16 loaded is weaker:
    /// it could also store memory, change an argument, or never take that jump.
    static func pointerSlot(in instructions: [Instruction], startingAt address: UInt64) -> UInt64? {
        guard (3...4).contains(instructions.count), address % 4 == 0, let jump = instructions.last,
              jump.controlFlow == .branch, let branch = jump.detail,
              [AARCH64_INS_BR, AARCH64_INS_BRAA, AARCH64_INS_BRAAZ,
               AARCH64_INS_BRAB, AARCH64_INS_BRABZ].contains(branch.id),
              branch.operands.first?.operand.register?.key == "x16"
        else { return nil }
        // The decoder resynchronizes after unknown words. A decoded prefix
        // only proves the island when every slot from its actual entry exists.
        for (index, instruction) in instructions.enumerated() {
            let (expected, overflow) = address.addingReportingOverflow(UInt64(index * 4))
            guard !overflow, instruction.address == expected else { return nil }
        }
        for instruction in instructions.dropLast() {
            guard instruction.controlFlow == .sequential, let detail = instruction.detail,
                  !detail.updatesFlags, !detail.writeback,
                  [AARCH64_INS_ADRP, AARCH64_INS_ADD, AARCH64_INS_LDR].contains(detail.id),
                  let destination = detail.operands.first?.operand.register,
                  destination.kind == .gpr, destination.widthBits == 64,
                  destination.number == 16 || destination.number == 17
            else { return nil }
        }
        guard case .loaded(let slot)? = ValueTracer()
            .finalState(of: Array(instructions.dropLast()))["x16"] else { return nil }
        return slot
    }

    /// How a bound pointer is signed: its key (0 IA, 1 IB, 2 DA, 3 DB),
    /// whether the slot's own address is blended in, and the constant
    /// discriminator.
    struct PointerSignature: Equatable, Sendable {
        let key: UInt8
        let addressDiversified: Bool
        let diversity: UInt16
    }

    /// Whether an import island's final branch authenticates its target the
    /// way the slot it loads is signed. A plain `br` goes with an unsigned
    /// pointer; `braaz`/`brabz` with one signed under that key and nothing
    /// else; `braa`/`brab` with one signed under that key and the slot's
    /// address, which the island must hold in the modifier register. A
    /// branch that authenticates differently faults instead of arriving:
    /// the slot still names the import, and the call is not proven to
    /// reach it.
    static func islandAuthenticates(
        _ instructions: [Instruction], slot: UInt64, signedAs signature: PointerSignature?
    ) -> Bool {
        guard let branch = instructions.last?.detail else { return false }
        func signed(_ key: UInt8, withAddress: Bool) -> PointerSignature {
            PointerSignature(key: key, addressDiversified: withAddress, diversity: 0)
        }
        switch branch.id {
        case AARCH64_INS_BR: return signature == nil
        case AARCH64_INS_BRAAZ: return signature == signed(0, withAddress: false)
        case AARCH64_INS_BRABZ: return signature == signed(1, withAddress: false)
        case AARCH64_INS_BRAA, AARCH64_INS_BRAB:
            guard branch.operands.count == 2, let modifier = branch.operands[1].operand.register,
                  modifier.kind == .gpr, modifier.widthBits == 64,
                  case .address(slot)? = ValueTracer().finalState(of: Array(instructions.dropLast()))[modifier.key]
            else { return false }
            return signature == signed(branch.id == AARCH64_INS_BRAA ? 0 : 1, withAddress: true)
        default: return false
        }
    }

    static func isDirectFunctionExport(_ symbol: ExportedSymbol) -> Bool {
        // A regular export has kind zero and no modifiers. Unknown future
        // flags provide no stronger proof than a known resolver or weak flag.
        symbol.flags.rawValue == 0
    }

    static func isARCRuntimeImage(_ name: String) -> Bool {
        ["/usr/lib/swift/libswiftCore.dylib", "@rpath/libswiftCore.dylib",
         "/usr/lib/libobjc.A.dylib", "/usr/lib/libobjc.dylib"].contains(name)
    }

    static func isConcurrencyRuntimeImage(_ name: String) -> Bool {
        ["/usr/lib/swift/libswift_Concurrency.dylib", "@rpath/libswift_Concurrency.dylib"].contains(name)
    }

    /// The concurrency runtime's own entry of this name. Its task switch and
    /// its waits take a resume address and never return to the instruction
    /// after them; a function that only shares the spelling promises neither.
    func permitsConcurrencyIdentity(named callee: String) -> Bool {
        let name = callee.hasPrefix("_") ? String(callee.dropFirst()) : callee
        return name == symbolName && Self.isConcurrencyRuntimeImage(libraryName)
    }

    /// One Mach-O prefix, not an arbitrary spelling normalization.
    var symbolName: String { rawSymbol.hasPrefix("_") ? String(rawSymbol.dropFirst()) : rawSymbol }

    /// SDK C declarations and the checked runtime tables establish an ABI
    /// without a Swift error result only for their actual system provider.
    /// A user library may export the same spelling with a Swift error ABI.
    static func isNonThrowingABIImage(_ path: String) -> Bool {
        Self.isARCRuntimeImage(path) || NonThrowingABIProviders.containsLibrary(path)
    }

    func permitsNonThrowingABI(named callee: String) -> Bool {
        guard callee == symbolName else { return false }
        if DisassembledFunction.isARCReferenceHelper(callee) { return permitsARCIdentity(named: callee) }
        // libobjc's register-specific releases (`objc_release_x20`) are
        // assembly entry points with no SDK declaration, so the provider
        // table, built from declarations, does not list them. Bound to
        // libobjc they are its own.
        if Self.isRegisterSpecificObjCRelease(callee) {
            return ["/usr/lib/libobjc.A.dylib", "/usr/lib/libobjc.dylib"].contains(libraryName)
        }
        return NonThrowingABIProviders.permits(callee, from: libraryName)
    }

    /// `objc_release_x<n>` for a register number, and nothing longer.
    static func isRegisterSpecificObjCRelease(_ name: String) -> Bool {
        let prefix = "objc_release_x"
        guard name.hasPrefix(prefix) else { return false }
        let digits = name.dropFirst(prefix.count)
        return (1...2).contains(digits.count) && digits.allSatisfy(\.isNumber)
    }

    /// Exact symbol/provider agreement. A consumer still needs its matching
    /// declaration before claiming any parameter, result or effect.
    func permitsNamedABI(named callee: String) -> Bool {
        permitsNonThrowingABI(named: callee)
    }

    func permitsARCIdentity(named callee: String) -> Bool {
        let name = callee.hasPrefix("_") ? String(callee.dropFirst()) : callee
        let symbol = rawSymbol.hasPrefix("_") ? String(rawSymbol.dropFirst()) : rawSymbol
        guard name == symbol, DisassembledFunction.isARCReferenceHelper(name) else { return false }
        if name.hasPrefix("swift_") {
            return ["/usr/lib/swift/libswiftCore.dylib", "@rpath/libswiftCore.dylib"].contains(libraryName)
        }
        return name.hasPrefix("objc_")
            && ["/usr/lib/libobjc.A.dylib", "/usr/lib/libobjc.dylib"].contains(libraryName)
    }
}
