import Ccapstone
import Foundation

/// What a call or tail branch to an in-image function does to the caller's
/// callee-saved registers, as that function's body proves it.
struct CalleeEffect: Sendable, Equatable {
    /// Registers the callee leaves holding a value the caller cannot name.
    var clobbers: Set<String> = []
    /// Registers the callee reloads from the caller's frame: the eight bytes
    /// at the stack pointer of the call (or tail branch) plus this offset.
    /// LLVM's machine outliner moves an epilogue (`ldp x20, x19, [sp, #0x20];
    /// …; b objc_release`) into a fragment its functions tail-branch to; the
    /// fragment never saves x19, yet it hands back what the function saved.
    var restores: [String: Int64] = [:]
    /// The callee may use the caller's x29 as a pointer: it reads x29 before
    /// writing it, other than to save it on its own stack. Whatever the
    /// caller's x29 points at, its frame, the callee can then write.
    var readsFramePointer = false
    /// `___chkstk_darwin`: it probes x9 bytes below sp, writes only the 16
    /// bytes below sp, and changes only x9, x16, x17 and x30.
    var isStackProbe = false
    var memoryEffect: CalleeMemoryEffect = .unknown
    /// Direct MUST-preservation failures for positive entry-value evidence.
    /// The carried clobbers above deliberately omit uncertain save escapes;
    /// that propagation policy cannot prove a value survived a direct call.
    /// Nil means this callee's body has not supplied a preservation proof.
    var entryValueClobbers: Set<String>?
    /// The incoming x0–x28 the callee may read (bit n for xn), through its
    /// own calls; nil when unknown, so any register may be an input.
    var mayReadRegisters: UInt32?
}

/// What an in-image function's own body proves about the registers a call to
/// it uses, for callees no signature describes.
///
/// A call snapshotted x0–x7 positionally, so a register the callee never reads
/// rendered as an argument: clang -O0 `printf(…); return bump();` with
/// `long bump(void)` showed `bump(printf(…))`. And the value tracer kept
/// x19–x29 across every call, as AAPCS64 promises. LLVM's machine outliner
/// (`-Osize` Swift, `-Oz` C) breaks both: an `OUTLINED_FUNCTION_n` fragment is
/// reached by `bl` but takes inputs in any register and writes callee-saved
/// ones (`add x20, sp, #8; b Hasher._finalize` rewrites `self`). On an -Osize
/// build of the Reconstruction fixture, `ReconError.hashValue` rendered
/// `OUTLINED_FUNCTION_9(OUTLINED_FUNCTION_35(Swift.Hasher._combine(0)))`:
/// `_combine` returns nothing, and neither fragment takes an argument. The
/// fragments are local symbols, so a stripped binary has no name to go by;
/// the body is the evidence.
struct CalleeRegisterSummary: Sendable, Equatable {
    /// A call whose reads depend on its target's summary.
    struct PendingRead: Sendable, Equatable {
        let target: UInt64
        // Bits 8...15 are unused in the GP mask, so they hold FP0...7.
        // Separate accessors keep the two bank contracts independent while
        // this per-call record stays at sixteen bytes.
        private let packedUnwritten: UInt32
        /// Bit n set when xn may still hold the body's incoming value there,
        /// for x0-x7, x29 and the dedicated self/context bits.
        var unwritten: UInt32 { packedUnwritten & ~UInt32(0xff00) }
        var unwrittenFloatArguments: UInt8 { UInt8(truncatingIfNeeded: packedUnwritten >> 8) }
        /// The same for every one of x0–x28, for `mayReadRegisters`. Kept
        /// apart: bits 20 and 22 above mean only the self and context proofs.
        /// All of them unless the read pass says otherwise.
        var unwrittenRegisters: UInt32 = CalleeRegisterSummary.allRegisterBits

        init(target: UInt64, unwritten: UInt32,
             unwrittenRegisters: UInt32 = CalleeRegisterSummary.allRegisterBits,
             unwrittenFloatArguments: UInt8 = 0) {
            self.target = target
            self.packedUnwritten = (unwritten & ~UInt32(0xff00)) | (UInt32(unwrittenFloatArguments) << 8)
            self.unwrittenRegisters = unwrittenRegisters
        }
    }

    /// The width each of those is read at (16 h, 32 s, 64 d), when every read
    /// of it agrees: a constant passed there is a float of that width.
    var floatArgumentWidths: [Int: Int] = [:]
    /// What this body reads of each in-image callee's result: after a `bl`
    /// to it and before the end of the block, which of x0, x1, v0 and v1 an
    /// instruction reads before anything writes it. Compiled code reads a
    /// result register after a call only when the callee returns one there,
    /// so these are evidence about the callee's result (`callerProvenResults`).
    var resultReads: [UInt64: ResultRead] = [:]
    /// The instructions that move sp to a probed allocation the
    /// preservation pass proves on every path that reaches them (d9bbf74's
    /// probe proof, its sizes named by their loads). The tracer accepts an
    /// allocation there whose size it holds only as an unknown: a size read
    /// from a class's generic-argument metadata in an unnamed body.
    var provenAllocationSites: [UInt64] = []
    /// Nil when the body may return to its caller. Otherwise every way
    /// control leaves the body other than a trap: the targets of its
    /// branches out of itself and of the call it ends on. The body never
    /// returns when each of those never returns
    /// (`CalleeRegisterFacts.finish`), and an empty list is a body that
    /// only traps or loops.
    var terminalTargets: [UInt64]? = nil

    struct ResultRead: OptionSet, Sendable, Hashable {
        let rawValue: UInt8
        static let x0 = ResultRead(rawValue: 1), x1 = ResultRead(rawValue: 2)
        static let v0 = ResultRead(rawValue: 4), v1 = ResultRead(rawValue: 8)
        /// x21, Swift's error register: a caller that reads it after the
        /// call is testing for a throw.
        static let x21 = ResultRead(rawValue: 16)
    }
    /// Calls and tail branches to other in-image functions, with the argument
    /// registers (bit n for xn) the body has not written at them on some
    /// path: the call reads those of them its target reads.
    var pendingReads: [PendingRead] = []
    /// Calls whose entry-register reads `closeOverProvenEntryReads` adds to
    /// `provenEntryRegisterReads`.
    var pendingEntryRegisterReads: [EntryRegisterForward] = []

    /// A direct in-image call's MUST entry-value origins. Four bits per
    /// physical x0...x30 encode entry x19...x29 (1...11; zero is unknown).
    /// No body, register dictionary or per-register heap object is retained.
    struct EntryRegisterForward: Sendable, Equatable {
        let target: UInt64
        private var low: UInt64 = 0
        private var high: UInt64 = 0

        init(target: UInt64, values: [String: Preservation.Value]) {
            self.target = target
            for (key, value) in values {
                guard key.first == "x", let register = Int(key.dropFirst()), (0...30).contains(register),
                      case .entry(let origin) = value, origin.first == "x",
                      let entry = Int(origin.dropFirst()), (19...29).contains(entry) else { continue }
                let code = UInt64(entry - 18)
                if register < 16 { low |= code << (4 * register) }
                else { high |= code << (4 * (register - 16)) }
            }
        }

        var isEmpty: Bool { low == 0 && high == 0 }

        func origins(consumedBy inputs: UInt32) -> UInt32 {
            var remaining = inputs
            var origins: UInt32 = 0
            while remaining != 0 {
                let register = remaining.trailingZeroBitCount
                remaining &= remaining - 1
                let code = register < 16 ? (low >> (4 * register)) & 15 : (high >> (4 * (register - 16))) & 15
                if code != 0 { origins |= 1 << (code + 18) }
            }
            return origins
        }
    }
    /// Callee-saved registers (`x19`…`x29` and the low 64 bits of `v8`…`v15`)
    /// the body writes and does not provably hand back: at some exit (a `ret`
    /// or a tail branch out) the
    /// register does not hold its entry value. Anything unproven counts as
    /// clobbered.
    let clobberedCalleeSaved: Set<String>
    /// Every unproved vector low-lane clobber carries through calls, even
    /// when the body stored it without restoring it. For general registers,
    /// those never stored carry through (an outlined fragment writing
    /// x19), and so do those stored and never loaded back: a body that
    /// spills x19 and overwrites it keeps no convention that preserves it.
    /// A general register the body saves and reloads but whose save slot
    /// the analysis cannot prove intact (a frame address passed to a callee)
    /// is clobbered for its direct callers, as before, and goes no further:
    /// carried up the call graph, that caution cost thousands of correct
    /// lines on real apps. x21 is left out too: it is Swift's error
    /// register, which every throwing function changes, and each call site
    /// models it already (`callPreservesX21`); carried through callers it
    /// made a later store through x21 look like a store into their saves.
    var definitelyClobbered: Set<String> = []
    /// Of the definitely clobbered registers, those that hold at every exit
    /// the eight bytes at entry sp + k, read before the body could have
    /// written there: an outlined epilogue reloading what its caller saved.
    var restoredFrom: [String: Int64] = [:]
    /// The other functions this body calls or tail-branches to directly, in
    /// address order: the ones whose clobbers can reach through it.
    var callees: [UInt64] = []
    /// How many bytes above the sp it was entered with the body, or a body
    /// it reaches by a direct call or branch, may write with no pointer
    /// passed (`CallerFrameReach`): the caller's `[sp, sp + n)` at the call.
    /// 0 for none, and for a body nothing decoded;
    /// `CallerFrameReach.unbounded` for the whole frame.
    var callerFrameReach: Int64 = 0
    /// The body's direct calls and branches out with the depth of sp below
    /// its entry value at each (-1 when nothing bounds it), for the
    /// closure: a callee's reach above this body's own frame is its reach
    /// less that depth.
    var frameReachCalls: [FrameReachCall] = []
    /// Offsets above the entry sp the body, or a body it reaches, makes an
    /// address of: the caller's slot at `sp + k` escapes at the call.
    var frameReachPoints: [Int64] = []
    struct FrameReachCall: Sendable, Equatable {
        let target: UInt64
        let depth: Int64
    }
    /// Every call and tail branch out of the body, by target (nil when
    /// indirect), and whether every store the body makes is through
    /// sp, into its own stack. `closeOverFieldWrites` decides from these
    /// whether a call to the body can write a field of any object.
    ///
    /// It reads the calls only of a body that stores only to its stack, and
    /// asks of each distinct call alone, so the list is kept for such a body
    /// only, each call once, in order (`distinctOutgoingCalls`): one entry
    /// per call site for every function was 12.7 MB of a GoodLinks `xrefs`.
    var outgoingCalls: [OutgoingCall] = []
    /// Complete, immutable-body memory proof; unknown is the default.
    var memoryEffect: CalleeMemoryEffect = .unknown
    // Stored after the references so the bytes pack: a summary is held per
    // function for the whole run, in a table of 131,072 slots on GoodLinks.
    /// Argument registers x0…x7 (by number) the body may read before writing
    /// them on some path from its entry. A call or tail call inside counts as
    /// reading every one not yet written, since it may pass them on, unless
    /// its target's own reads are known: a callee of known arity reads its
    /// parameters, and a call to another in-image function waits in
    /// `pendingReads` until `closeOverReads` gives it that function's reads.
    let argumentReads: RegisterSet
    /// Of those, the registers the body's own instructions read, or an exact
    /// direct branch alias or canonical FP/LR frame forwards to a body that
    /// proves them. Other calls prove no parameter: one of unknown arity may pass any unwritten
    /// register on (`swift_willThrowTyped`'s body reaches x6 and x7 only by
    /// calling `_stdlib_isOSVersionAtLeast…`, and it takes three), and even
    /// a known one's parameter may be whatever the register held (a lazy
    /// witness table accessor hands its untouched x2 to
    /// `swift_getWitnessTable`).
    var provenArgumentReads: RegisterSet = []
    /// The floating-point argument registers v0…v7 (by number) the body's own
    /// instructions read before writing them, including an exact direct branch
    /// alias's or canonical FP/LR frame's proven inputs. Other calls prove none, as for
    /// the integer registers. C passes floats on their own counter, so a
    /// body that reads one has parameters the integer reads do not count:
    /// `takef3(double, double, double)` rendered `takef3()`.
    var provenFloatArgumentReads: RegisterSet = []
    /// The body may leave a value in v0 for its caller: one of its own
    /// instructions writes v0, or it calls or tail-branches out (whatever it
    /// calls may return there). True when nothing is known.
    var mayWriteFloatResult = true
    /// The same for x0: one of the body's own instructions writes x0 (or
    /// w0), or it calls or tail-branches out. False proves that at every
    /// exit x0 still holds the caller's value, so a call's x0 result is the
    /// x0 it was called with: a lone `ret` (`gen<T>(_ a: Int, _: T) -> Int {
    /// a }` specialized) returns its argument. True when nothing is known.
    var mayWriteResult = true
    /// The body may use the caller's x29 as a pointer (`CalleeEffect`): it
    /// reads x29 before writing it, other than as the value a store to its
    /// own stack saves, directly or through a call to an in-image function
    /// that does (`closeOverReads`).
    var readsFramePointer = false
    /// The straight line from the entry loads an argument register from at
    /// or above the entry sp: the caller's outgoing area, which holds only
    /// stack arguments. Then the call passes more than its registers show
    /// (`readsIncomingStack(_:)`).
    var readsIncomingStack = false
    /// An outgoing tail or opaque call can forward an unknown input extent.
    /// Closed transitively only through unwritten incoming words; this proves
    /// no concrete source count. An ordinary call forwarding a proved input
    /// establishes uncertainty too, without inheriting a positive prefix.
    var hasOpaqueInputTransfer = false
    /// The same for x22, the async context register: the body may write the
    /// context the caller holds there.
    var readsContextRegister = false
    /// Whether the body may read the x20 it was called with: as a value, or
    /// by a call that may (an in-image one that does, or one with no C
    /// arity, which may take it as `self`). A body that does not is no
    /// method of a `self` in x20, and a caller's x20 at a call to it is a
    /// temporary: `Mode.weight(self: r0, r0)` for a by-value enum method.
    /// True when nothing is known.
    var readsSelfRegister = true
    var storesOnlyToStack = false
    /// The body has no trap instruction and no branch back into itself (a
    /// loop need not end). With no call and no branch out, which
    /// `mayWriteResult` already records, it returns once entered. A body
    /// that keeps x0 but
    /// can trap is not its caller's `return` of x0: a tail branch into
    /// `precondition(x != 0); return x` rendered `return arg0`. False until
    /// proven.
    var leavesOnlyThroughReturn = false
    /// The body writes no field of any object, nor does anything it calls
    /// (`closeOverFieldWrites`): an outlined fragment that tail-calls
    /// `swift_beginAccess`. False until proven.
    var writesNoFields = false
    /// Where the decoded read analysis begins. Input-forwarder closure checks this
    /// against the summary dictionary's actual entry key: Capstone can skip an
    /// undecodable prefix, and a function's displayed start alone is not proof.
    var inputProofEntry: UInt64? {
        get { hasInputProofEntry ? inputProofEntryAddress : nil }
        set { inputProofEntryAddress = newValue ?? 0; hasInputProofEntry = newValue != nil }
    }
    /// An immutable body consisting of exactly one direct unconditional B to
    /// another declared in-image function. No prologue, moves, calls, indirect
    /// branch or conditional branch can inherit its target's input proof.
    /// Stored as the branch's offset from the entry, which a `b` keeps
    /// within ±128 MB.
    var pureTailTarget: UInt64? {
        get { inputForwardKind == .tail ? inputForwardTarget : nil }
        set { setInputForwardTarget(newValue, kind: .tail) }
    }
    /// A canonical FP/LR frame around one direct call, with no argument
    /// transformation. Only its decoded target can supply positive inputs.
    var framedCallTarget: UInt64? {
        get { inputForwardKind == .framed ? inputForwardTarget : nil }
        set { setInputForwardTarget(newValue, kind: .framed) }
    }
    private var inputForwardTarget: UInt64? {
        guard inputForwardKind != .none, let entry = inputProofEntry else { return nil }
        return entry &+ UInt64(bitPattern: Int64(inputForwardOffset))
    }
    private mutating func setInputForwardTarget(_ target: UInt64?, kind: InputForwardKind) {
        guard let target else {
            // Initializers copy both optional views. An absent other view
            // must not erase the one the body actually proved.
            if inputForwardKind == kind { inputForwardOffset = 0; inputForwardKind = .none }
            return
        }
        guard inputForwardKind == .none || inputForwardKind == kind,
              let entry = inputProofEntry,
              let offset = Int32(exactly: Int64(bitPattern: target &- entry))
        else { inputForwardOffset = 0; inputForwardKind = .none; return }
        inputForwardOffset = offset
        inputForwardKind = kind
    }
    private enum InputForwardKind: UInt8, Sendable { case none, tail, framed }
    private var inputProofEntryAddress: UInt64 = 0
    // These body shapes are mutually exclusive, so one offset suffices.
    private var inputForwardOffset: Int32 = 0
    // The entry-role facts are small: stored with the flags so they pack.
    /// Positive uses of incoming x0...x7 and x19...x29 (bit n for xn).
    /// Unlike `readsSelfRegister`, a possible read through escaped memory
    /// proves no calling-convention role. These uses require a known entry
    /// value at the instruction that consumes it.
    var provenEntryRegisterReads: UInt32 = 0
    /// The incoming x0–x28 this body may read before writing them (bit n for
    /// xn), closed over its in-image calls (`closeOverReads`). A call to it
    /// takes no input in any other: a frame address a caller left in x8
    /// (`add x8, sp, #0x20; add x8, x8, x19`) reaches no callee that never
    /// reads x8. All bits when nothing is known.
    var mayReadRegisters: UInt32 = CalleeRegisterSummary.allRegisterBits
    /// Possible reads of incoming v0...v7, closed through calls. This byte
    /// supplies only an uncertain extent, never positive parameter/width facts.
    var mayReadFloatArguments: UInt8 = 0
    private var hasInputProofEntry = false
    // Pack the input-forwarder shape and independent error/return proof
    // state without widening the summary table.
    private var inputForwardFlags: UInt8 = 4
    private var inputForwardKind: InputForwardKind {
        get { InputForwardKind(rawValue: inputForwardFlags & 3) ?? .none }
        set { inputForwardFlags = (inputForwardFlags & ~3) | newValue.rawValue }
    }
    var needsEntryPreservation = false
    /// One of the body's own instructions writes x0 (or w0), and the body
    /// neither calls nor branches out: x0 at its `ret` is not a callee's
    /// leftover. Unlike `mayWriteResult` it is evidence, not caution.
    /// False until seen. (A bit of the packed flags: the summary has no
    /// spare byte, and one more would add eight to every function's.)
    var writesResultItself: Bool {
        get { inputForwardFlags & 64 != 0 }
        set {
            if newValue { inputForwardFlags |= 64 }
            else { inputForwardFlags &= ~64 }
        }
    }
    /// Every reachable exit retains the caller's return-address origin
    /// under the carried effects. Positive error-register facts additionally
    /// require the strict transitive preservation closure in `finish`.
    var hasProvenReturnTargets: Bool {
        get { inputForwardFlags & 8 != 0 }
        set {
            if newValue { inputForwardFlags |= 8 }
            else { inputForwardFlags &= ~8 }
        }
    }
    /// A return address carried across a call needs direct MUST clobbers.
    var needsReturnPreservation: Bool {
        get { inputForwardFlags & 16 != 0 }
        set {
            if newValue { inputForwardFlags |= 16 }
            else { inputForwardFlags &= ~16 }
        }
    }
    /// Some outgoing transfer has no exact direct target in `callees`.
    /// Opaque ABI preservation cannot establish an error-register proof.
    var hasUnresolvedSwiftErrorCall: Bool {
        get { inputForwardFlags & 4 != 0 }
        set {
            if newValue { inputForwardFlags |= 4 }
            else { inputForwardFlags &= ~4 }
        }
    }
    /// On some path the body leaves, by a call or a tail branch, to an
    /// import stub of unknown arity with the x22 it was entered with still
    /// in x22. Whether that hands the caller's context on depends on the
    /// import: one whose own signature is `async` takes its context in x22,
    /// any other receives x22 as callee-saved state. The body does not know
    /// its imports' names, so the edge waits here, as an in-image call
    /// waits in `pendingReads`, until `closeOverReads` is given the role of
    /// each import in `callees` and resolves it into `readsContextRegister`.
    /// False again after that.
    var handsContextToImport: Bool {
        get { inputForwardFlags & 32 != 0 }
        set {
            if newValue { inputForwardFlags |= 32 }
            else { inputForwardFlags &= ~32 }
        }
    }

    init(
        argumentReads: RegisterSet, provenArgumentReads: RegisterSet = [], provenFloatArgumentReads: RegisterSet = [],
        mayReadFloatArguments: UInt8? = nil, floatArgumentWidths: [Int: Int] = [:], mayWriteFloatResult: Bool = true, mayWriteResult: Bool = true,
        resultReads: [UInt64: ResultRead] = [:], pendingReads: [PendingRead] = [], readsFramePointer: Bool = false,
        readsContextRegister: Bool = false, readsSelfRegister: Bool = true,
        provenEntryRegisterReads: UInt32 = 0, pendingEntryRegisterReads: [EntryRegisterForward] = [],
        needsEntryPreservation: Bool = false, clobberedCalleeSaved: Set<String>,
        definitelyClobbered: Set<String> = [], restoredFrom: [String: Int64] = [:], callees: [UInt64] = [],
        outgoingCalls: [OutgoingCall] = [], storesOnlyToStack: Bool = false, writesNoFields: Bool = false,
        memoryEffect: CalleeMemoryEffect = .unknown, inputProofEntry: UInt64? = nil, pureTailTarget: UInt64? = nil,
        framedCallTarget: UInt64? = nil, hasOpaqueInputTransfer: Bool = false,
        hasProvenReturnTargets: Bool = false, needsReturnPreservation: Bool = false,
        hasUnresolvedSwiftErrorCall: Bool = true, leavesOnlyThroughReturn: Bool = false
    ) {
        self.floatArgumentWidths = floatArgumentWidths
        self.resultReads = resultReads
        self.pendingReads = pendingReads
        self.clobberedCalleeSaved = clobberedCalleeSaved
        self.definitelyClobbered = definitelyClobbered
        self.restoredFrom = restoredFrom
        self.callees = callees
        self.outgoingCalls = outgoingCalls
        self.memoryEffect = memoryEffect
        self.argumentReads = argumentReads
        self.provenArgumentReads = provenArgumentReads
        self.provenFloatArgumentReads = provenFloatArgumentReads
        if let mayReadFloatArguments {
            self.mayReadFloatArguments = mayReadFloatArguments
        } else {
            for index in provenFloatArgumentReads where index < 8 { self.mayReadFloatArguments |= 1 << index }
        }
        self.mayWriteFloatResult = mayWriteFloatResult
        self.mayWriteResult = mayWriteResult
        self.readsFramePointer = readsFramePointer
        self.readsContextRegister = readsContextRegister
        self.readsSelfRegister = readsSelfRegister
        self.storesOnlyToStack = storesOnlyToStack
        self.writesNoFields = writesNoFields
        self.provenEntryRegisterReads = provenEntryRegisterReads
        self.pendingEntryRegisterReads = pendingEntryRegisterReads
        self.needsEntryPreservation = needsEntryPreservation
        // The target is stored relative to the entry, so the entry first.
        self.inputProofEntry = inputProofEntry
        self.pureTailTarget = pureTailTarget
        self.framedCallTarget = framedCallTarget
        self.hasOpaqueInputTransfer = hasOpaqueInputTransfer
        self.hasProvenReturnTargets = hasProvenReturnTargets
        self.needsReturnPreservation = needsReturnPreservation
        self.hasUnresolvedSwiftErrorCall = hasUnresolvedSwiftErrorCall
        self.leavesOnlyThroughReturn = leavesOnlyThroughReturn
    }

    /// Each call once, indirect calls first, then by target.
    static func distinctOutgoingCalls(_ calls: [OutgoingCall]) -> [OutgoingCall] {
        var seen = Set<OutgoingCall>()
        return calls.filter { seen.insert($0).inserted }.sorted {
            ($0.target ?? 0, $0.target == nil ? 0 : 1, $0.isFunction ? 1 : 0)
                < ($1.target ?? 0, $1.target == nil ? 0 : 1, $1.isFunction ? 1 : 0)
        }
    }

    struct OutgoingCall: Sendable, Hashable {
        let target: UInt64?
        /// The target is an in-image function, judged by its body; anything
        /// else (a stub) is judged by its name.
        let isFunction: Bool
    }

    /// What a call to this function does to its caller's callee-saved
    /// registers, as far as it carries beyond the direct callers.
    var effect: CalleeEffect {
        CalleeEffect(clobbers: definitelyClobbered.subtracting(restoredFrom.keys), restores: restoredFrom,
                     readsFramePointer: readsFramePointer, memoryEffect: memoryEffect,
                     entryValueClobbers: clobberedCalleeSaved,
                     mayReadRegisters: mayReadRegisters == Self.allRegisterBits ? nil : mayReadRegisters)
    }

    /// x0–x28, by number.
    static let registerNumbers: [String: Int] = Dictionary(uniqueKeysWithValues: (0...28).map { ("x\($0)", $0) })
    static let allRegisterBits: UInt32 = (1 << 29) - 1
    /// The registers a set of bits names.
    static func registerKeys(_ bits: UInt32) -> Set<String> {
        Set((0...28).filter { bits & (1 << $0) != 0 }.map { "x\($0)" })
    }

    /// The integer arguments a call to this function can pass: through the
    /// highest argument register it reads. Unread registers below that are
    /// positional parameters it ignores.
    var argumentCount: Int { (argumentReads.max() ?? -1) + 1 }

    /// The parameters a call to this function has, as its own body proves
    /// them: through the highest register it reads itself or forwards through
    /// an exact direct branch alias to a body that proves it.
    var provenArgumentCount: Int { (provenArgumentReads.max() ?? -1) + 1 }

    /// The floating-point parameters the body proves: through the highest v
    /// register it reads itself or forwards through an exact direct branch alias.
    var provenFloatArgumentCount: Int { (provenFloatArgumentReads.max() ?? -1) + 1 }

    private static let argumentKeys = (0...7).map { "x\($0)" }
    private static let trackedWrites = Set((0...29).map { "x\($0)" })
    private static let vectorKeys = Set((0...31).map { "v\($0)" })
    private static let callWrites = (0...18).map { "x\($0)" } + floatArgumentKeys
    private static let floatArgumentKeys = (0...7).map { "v\($0)" }
    private static let framePointerBit: UInt32 = 1 << 29
    private static let contextRegisterBit: UInt32 = 1 << 22
    private static let selfRegisterBit: UInt32 = 1 << 20
    private static let calleeSavedKeys = Set(Preservation.calleeSavedKeys)

    /// Nil when any instruction lacks structured detail: nothing is claimed
    /// about a body that was not fully decoded.
    ///
    /// `calleeEffects` names, for another function's start, the callee-saved
    /// registers it definitely changes and those it reloads from its caller's
    /// frame. A call to it leaves them changed, and a tail branch to it hands
    /// them to the caller changed: a body that never writes x19 itself still
    /// clobbers it through `bl clobber` or `b clobber`, and one whose
    /// epilogue is an outlined fragment still restores what it saved.
    ///
    /// `isMessageSend` says a call target is libobjc's messenger or a
    /// selector stub for it, by its binding: such a call proves a read of
    /// x0, the receiver.
    ///
    /// `calleeArity` gives, for a call target, how many argument registers it
    /// takes when that is known (`DisassembledFunction.knownCArity`). A call to
    /// it reads only those. A call to a target `isFunction` names waits in
    /// `pendingReads`; any other call may read every argument register.
    static func of(
        _ function: DisassembledFunction, calleeEffects: (UInt64) -> CalleeEffect = { _ in CalleeEffect() },
        calleeArity: (UInt64) -> Int? = { _ in nil },
        isFunction: (UInt64) -> Bool = { _ in false },
        isImportStub: (UInt64) -> Bool = { _ in false },
        isStackProbe: (UInt64) -> Bool = { _ in false },
        isMessageSend: (UInt64) -> Bool = { _ in false }
    ) -> CalleeRegisterSummary? {
        analyze(function, calleeEffects: calleeEffects, calleeArity: calleeArity,
                isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe,
                isMessageSend: isMessageSend, retainingReads: nil)
    }

    /// The address a call reaches the stack probe through: a direct `bl`'s
    /// target, or the GOT slot of `adrp xN, page; ldr xN, [xN, #off]; blr xN`
    /// (the three instructions in a row). Nil for any other call.
    static func stackProbeAddress(of insn: Instruction, in instructions: [Instruction], index: [UInt64: Int]) -> UInt64? {
        if let target = insn.branchTarget { return target }
        guard let detail = insn.detail, let target = detail.operands.first?.operand.register,
              let position = index[insn.address], position >= 2,
              let load = instructions[position - 1].detail, load.id == AARCH64_INS_LDR,
              load.operands.count == 2, load.operands[0].operand.register == target,
              case .memory(let base?, nil, let displacement) = load.operands[1].operand, base == target,
              !load.writeback, !load.postIndex,
              let page = instructions[position - 2].detail, page.id == AARCH64_INS_ADRP,
              page.operands.count == 2, page.operands[0].operand.register == target,
              let address = page.operands[1].operand.immediateValue
        else { return nil }
        return UInt64(bitPattern: address &+ displacement)
    }

    /// Rebuild preservation for the same immutable body after its reads have
    /// been closed over calls. Clobber closure retains those MAY reads;
    /// positive entry-value uses must be rebuilt against the new clobbers.
    static func recomputingPreservation(
        _ function: DisassembledFunction, retainingReadsFrom summary: CalleeRegisterSummary,
        reusingPreservation: Bool = false,
        rebuildingEntryRoles: Bool = true,
        calleeEffects: (UInt64) -> CalleeEffect,
        calleeArity: (UInt64) -> Int? = { _ in nil },
        isFunction: (UInt64) -> Bool = { _ in false },
        isImportStub: (UInt64) -> Bool = { _ in false },
        isStackProbe: (UInt64) -> Bool = { _ in false }
    ) -> CalleeRegisterSummary? {
        analyze(function, calleeEffects: calleeEffects, calleeArity: calleeArity,
                isFunction: isFunction, isImportStub: isImportStub, isStackProbe: isStackProbe, retainingReads: summary,
                reusingPreservation: reusingPreservation, rebuildingEntryRoles: rebuildingEntryRoles)
    }

    private static func analyze(
        _ function: DisassembledFunction, calleeEffects: (UInt64) -> CalleeEffect = { _ in CalleeEffect() },
        calleeArity: (UInt64) -> Int? = { _ in nil },
        isFunction: (UInt64) -> Bool = { _ in false },
        isImportStub: (UInt64) -> Bool = { _ in false },
        isStackProbe: (UInt64) -> Bool = { _ in false },
        isMessageSend: (UInt64) -> Bool = { _ in false },
        retainingReads readFacts: CalleeRegisterSummary?, reusingPreservation: Bool = false,
        rebuildingEntryRoles: Bool = true
    ) -> CalleeRegisterSummary? {
        let instructions = function.instructions
        guard !instructions.isEmpty, instructions.allSatisfy({ $0.detail != nil }) else { return nil }
        let addresses = Set(instructions.map(\.address))
        let blocks = function.basicBlocks()
        guard let entry = blocks.first?.startAddress else { return nil }
        let blockAt = readFacts == nil ? Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a }) : [:]
        // Direct entry-value clobbers only affect the positive role proof.
        // If the carried effects have not changed, the same body's exit
        // preservation and call topology remain valid without another pass.
        let preservedFacts = reusingPreservation ? readFacts : nil

        // Forward must-analysis: the argument registers written on every path
        // into a block (intersection at joins). A read of one not in the set is
        // a possible argument read.
        var inState: [UInt64: Set<String>] = readFacts == nil ? [entry: []] : [:]
        var reads = readFacts?.argumentReads ?? RegisterSet()
        var provenReads = readFacts?.provenArgumentReads ?? RegisterSet()
        var provenFloatReads = readFacts?.provenFloatArgumentReads ?? RegisterSet()
        var floatWidths = readFacts?.floatArgumentWidths ?? [:]
        var writesFloatResult = readFacts?.mayWriteFloatResult ?? false
        var readsFramePointer = readFacts?.readsFramePointer ?? false
        var readsContextRegister = readFacts?.readsContextRegister ?? false
        // Closed reads have resolved it already (`closeOverReads`).
        var handsContextToImport = false
        var mayRead: UInt32 = readFacts?.mayReadRegisters ?? 0
        var mayReadFloat: UInt8 = readFacts?.mayReadFloatArguments ?? 0
        // By call address: a block revisited with fewer registers written
        // widens the mask, as it widens `reads`.
        var pending: [UInt64: PendingRead] = [:]
        var worklist = readFacts == nil ? [entry] : []
        var visits = 0
        while let start = worklist.popLast() {
            visits += 1
            // A pathological CFG must not hang the summary; giving up claims
            // nothing (every caller keeps its positional arguments).
            guard visits <= 64 * max(blocks.count, 1) else {
                Probe.record(.summaryCap, at: function.startAddress, ["pass": .label("argument-reads")])
                return nil
            }
            guard let block = blockAt[start] else { return nil }
            var written = inState[start] ?? []
            for insn in block.instructions {
                guard let detail = insn.detail else { return nil }
                func readPossibleFloat(_ key: String, _ index: Int) {
                    if !written.contains(key) { mayReadFloat |= 1 << index }
                }
                func read(_ key: String, proven: Bool = true) {
                    if key.hasPrefix("v"), let index = Self.floatArgumentKeys.firstIndex(of: key) {
                        readPossibleFloat(key, index)
                    }
                    if let number = Self.registerNumbers[key], !written.contains(key) { mayRead |= 1 << number }
                    guard let index = argumentKeys.firstIndex(of: key), !written.contains(key) else { return }
                    reads.insert(index)
                    if proven { provenReads.insert(index) }
                }
                if !written.contains("x29"), Self.uses("x29", in: detail) { readsFramePointer = true }
                if !written.contains("x22"), Self.uses("x22", in: detail) { readsContextRegister = true }
                let internalBranch = insn.branchTarget.map(addresses.contains) == true
                let leavesThroughCall = insn.controlFlow == .call
                    || ((insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch)
                        && !internalBranch && block.switchCases == nil)
                // A message send reads its receiver: `objc_msgSend`, and a
                // selector stub that jumps to it, test x0 before anything
                // else. So x0 still holding the incoming value at a send is
                // an argument of this function, whatever the method takes
                // after it. Unproved, a signatureless `long viaStub(SX *o)
                // { return [o ping:1] + 2; }` had no entry and sent to `?`.
                if leavesThroughCall, let target = insn.branchTarget, isMessageSend(target) { read("x0") }
                if leavesThroughCall {
                    // The callee may read any argument register still holding
                    // this function's incoming value, or only its parameters:
                    // a metadata accessor whose one call is `objc_opt_self`
                    // of an address it loads reads no argument, and its
                    // callers printed x1-x3 as arguments to it.
                    if let target = insn.branchTarget, calleeArity(target) == nil, isFunction(target) {
                        var unwritten = pending[insn.address]?.unwritten ?? 0
                        for (index, key) in argumentKeys.enumerated() where !written.contains(key) {
                            unwritten |= 1 << index
                        }
                        var unwrittenFloat = pending[insn.address]?.unwrittenFloatArguments ?? 0
                        for (index, key) in Self.floatArgumentKeys.enumerated() where !written.contains(key) {
                            unwrittenFloat |= 1 << index
                        }
                        if !written.contains("x29") { unwritten |= Self.framePointerBit }
                        if !written.contains("x22") { unwritten |= Self.contextRegisterBit }
                        var unwrittenRegisters = pending[insn.address]?.unwrittenRegisters ?? 0
                        for (key, number) in Self.registerNumbers where !written.contains(key) {
                            unwrittenRegisters |= 1 << number
                        }
                        pending[insn.address] = PendingRead(
                            target: target, unwritten: unwritten, unwrittenRegisters: unwrittenRegisters,
                            unwrittenFloatArguments: unwrittenFloat)
                    } else {
                        let known = insn.branchTarget.flatMap(calleeArity)
                        argumentKeys.prefix(known ?? argumentKeys.count).forEach { read($0, proven: false) }
                        // The finite runtime/C contracts above use the GP bank.
                        // An opaque call may also consume any unwritten FP word.
                        if known == nil {
                            for (index, key) in Self.floatArgumentKeys.enumerated() { readPossibleFloat(key, index) }
                        }
                        // A callee of known arity also takes x8; an ABI
                        // callee (an import, an indirect call) the ABI's
                        // inputs; any other target may take any register.
                        let inputs: Set<String> = if known != nil { ["x8"] }
                            else if insn.branchTarget.map(isImportStub) ?? true { Preservation.abiCallInputs }
                            else { Set(Self.registerNumbers.keys) }
                        for key in inputs { if let number = Self.registerNumbers[key], !written.contains(key) { mayRead |= 1 << number } }
                        // x22 is not among the ABI's inputs, but an import
                        // whose signature is `async` takes its context
                        // there. Which import this is has no answer here.
                        if known == nil, !written.contains("x22"), insn.branchTarget.map(isImportStub) == true {
                            handsContextToImport = true
                        }
                    }
                }
                // Operands without access flags are counted as read, so a gap
                // in Capstone's tables cannot hide an argument.
                for info in detail.operands {
                    if case .register(let register) = info.operand, register.kind == .gpr,
                       info.access == 0 || info.isRead {
                        read(register.key)
                    }
                    if case .register(let register) = info.operand, register.kind == .vector,
                       register.number < 8, info.access == 0 || info.isRead, !written.contains(register.key) {
                        readPossibleFloat(register.key, register.number)
                        provenFloatReads.insert(register.number)
                        // Disagreeing widths (or a vector read) leave it unmarked.
                        let width = info.vectorIndex == nil ? register.widthBits : 0
                        floatWidths[register.number] = floatWidths[register.number].map { $0 == width ? width : 0 } ?? width
                    }
                }
                // A whole-register write ends the argument; a lane insert
                // (`mov v0.s[1], w1`) keeps the rest of it.
                for info in detail.operands where info.isWritten && info.vectorIndex == nil {
                    if case .register(let register) = info.operand, register.kind == .vector, register.number < 8 {
                        written.insert(register.key)
                    }
                }
                for info in detail.operands where info.isWritten {
                    if case .register(let register) = info.operand, register.kind == .vector, register.number == 0 {
                        writesFloatResult = true
                    }
                }
                if leavesThroughCall { writesFloatResult = true }
                detail.readRegisterKeys.forEach { read($0) }
                written.formUnion(detail.writtenRegisterKeys.intersection(Self.trackedWrites))
                // A call leaves x0–x18 holding its own values, not the body's.
                if insn.controlFlow == .call { written.formUnion(Self.callWrites) }
            }
            for successor in block.successors where addresses.contains(successor) {
                let merged = inState[successor].map { $0.intersection(written) } ?? written
                if merged != inState[successor] {
                    inState[successor] = merged
                    worklist.append(successor)
                }
            }
        }

        var writtenCalleeSaved = Set<String>()
        var storedGeneralCalleeSaved = Set<String>()
        // Stored registers the body can still hand back: one of its own
        // instructions loads the register from memory, or a callee changes
        // it, and a callee's change can be a reload of this body's save.
        var reloadableGeneralCalleeSaved = Set<String>()
        var callees = Set(preservedFacts?.callees ?? [])
        var outgoingCalls: [OutgoingCall] = preservedFacts?.outgoingCalls ?? []
        var storesOnlyToStack = preservedFacts?.storesOnlyToStack ?? true
        var leavesOnlyThroughReturn = preservedFacts?.leavesOnlyThroughReturn ?? true
        var hasUnmodelledFallthrough = false
        var writesResult = preservedFacts?.mayWriteResult ?? false
        // A rebuild that reuses the read facts does not look again, and a
        // body with no call is never rebuilt for its callees.
        var writesOwnResult = false
        var transfersOut = false
        // A body that ends in a trap hands nothing back.
        var returns = false
        for insn in preservedFacts == nil ? instructions : [] {
            guard let detail = insn.detail else { return nil }
            if insn.controlFlow != .return && insn.controlFlow != .branch {
                let (next, overflow) = insn.address.addingReportingOverflow(4)
                if overflow || !addresses.contains(next) { hasUnmodelledFallthrough = true }
            }
            if [AARCH64_INS_BRK, AARCH64_INS_UDF, AARCH64_INS_HLT].contains(detail.id) {
                leavesOnlyThroughReturn = false
            }
            // A target at or before the branch, inside the body, closes a
            // loop. A branch out of the body, or through a register, is
            // already a possible result write (`writesResult`).
            if insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch,
               let target = insn.branchTarget, addresses.contains(target), target <= insn.address {
                leavesOnlyThroughReturn = false
            }
            if detail.writtenRegisterKeys.contains("x0") { writesOwnResult = true }
            if insn.controlFlow == .return { returns = true }
            if insn.controlFlow == .call
                || ((insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch)
                    && insn.branchTarget.map(addresses.contains) != true) {
                transfersOut = true
            }
            if detail.writtenRegisterKeys.contains("x0") || transfersOut { writesResult = true }
            writtenCalleeSaved.formUnion(Preservation.writtenRegisterKeys(in: detail).intersection(calleeSavedKeys))
            for info in detail.operands where info.isWritten {
                guard case .memory(let base, _, _) = info.operand else { continue }
                if base?.kind != .stackPointer { storesOnlyToStack = false }
            }
            if insn.controlFlow == .call
                || ((insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch)
                    && insn.branchTarget.map(addresses.contains) != true) {
                outgoingCalls.append(OutgoingCall(
                    target: insn.branchTarget, isFunction: insn.branchTarget.map(isFunction) ?? false))
            }
            if detail.operands.contains(where: { if case .memory = $0.operand { $0.isWritten } else { false } }) {
                for info in detail.operands where info.isRead {
                    if case .register(let register) = info.operand, register.kind == .gpr,
                       calleeSavedKeys.contains(register.key) {
                        storedGeneralCalleeSaved.insert(register.key)
                    }
                }
            }
            // Missing access flags cannot prove an operand was not loaded.
            if detail.operands.contains(where: { if case .memory = $0.operand { $0.isRead || $0.access == 0 } else { false } }) {
                for info in detail.operands where info.isWritten || info.access == 0 {
                    if case .register(let register) = info.operand, register.kind == .gpr,
                       calleeSavedKeys.contains(register.key) {
                        reloadableGeneralCalleeSaved.insert(register.key)
                    }
                }
            }
            if insn.controlFlow == .call || insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch,
               let target = insn.branchTarget,
               !addresses.contains(target) || (insn.controlFlow == .call && target == entry) {
                callees.insert(target)
                let effect = calleeEffects(target)
                writtenCalleeSaved.formUnion(effect.clobbers)
                writtenCalleeSaved.formUnion(effect.restores.keys)
                reloadableGeneralCalleeSaved.formUnion(effect.clobbers)
            }
        }
        func external(_ insn: Instruction) -> UInt64? {
            // A call to entry recurses; a branch to entry stays a CFG edge.
            guard let target = insn.branchTarget,
                  !addresses.contains(target) || (insn.controlFlow == .call && target == entry) else { return nil }
            return target
        }
        let instructionIndex = Dictionary(instructions.enumerated().map { ($1.address, $0) }, uniquingKeysWith: { a, _ in a })
        let callEffect = { (insn: Instruction) -> CalleeEffect in
            guard insn.controlFlow == .call else { return CalleeEffect() }
            if let probe = Self.stackProbeAddress(of: insn, in: instructions, index: instructionIndex), isStackProbe(probe) {
                var effect = CalleeEffect()
                effect.isStackProbe = true
                return effect
            }
            return external(insn).map(calleeEffects) ?? CalleeEffect()
        }
        let callInputs = { (insn: Instruction) -> Set<String>? in
            guard let target = insn.branchTarget else {
                // An indirect call reaches no outlined fragment: the
                // machine outliner calls its fragments directly.
                return Preservation.abiCallInputs
            }
            // A callee of known arity is a named function, not a
            // fragment, and takes exactly its parameters, and x8 when
            // it returns a large struct through it.
            if let arity = calleeArity(target) { return Set((0..<min(arity, 8)).map { "x\($0)" } + ["x8"]) }
            if isImportStub(target) { return Preservation.abiCallInputs }
            // An in-image body takes only the registers it may read, closed
            // over its own calls. This effect model carries only the GP
            // mask; vector preservation still treats every vector as an input.
            if let bits = calleeEffects(target).mayReadRegisters {
                return Self.registerKeys(bits).union(Self.vectorKeys)
            }
            return nil
        }
        // Where the incoming x20 may be, through moves and spills. A call to
        // an in-image function with it still in x20 reads it if that
        // function does: its pending read carries the bit.
        // Initial MAY analysis always runs. Once its reads are closed, an
        // image with no possible receiver-proof consumer needs no positive
        // replay; its closed MAY facts remain the only read facts retained.
        let selfFlow = readFacts != nil && !rebuildingEntryRoles ? nil : Preservation.selfRegisterFlow(
            blocks: blocks, entry: entry, addresses: addresses, callEffect: callEffect, callInputs: callInputs,
            forwards: { insn in insn.branchTarget.map { calleeArity($0) == nil && isFunction($0) } ?? false })
        let readsSelfRegister: Bool
        if let readFacts {
            readsSelfRegister = readFacts.readsSelfRegister
        } else {
            for (address, call) in pending where selfFlow?.forwardedAt.contains(address) ?? true {
                pending[address] = PendingRead(target: call.target, unwritten: call.unwritten | Self.selfRegisterBit,
                                               unwrittenRegisters: call.unwrittenRegisters,
                                               unwrittenFloatArguments: call.unwrittenFloatArguments)
            }
            readsSelfRegister = selfFlow?.reads ?? true
        }
        var clobbered = preservedFacts?.clobberedCalleeSaved ?? Set<String>()
        var restoredFrom: [String: Int64] = preservedFacts?.restoredFrom ?? [:]
        var allocationSites = preservedFacts?.provenAllocationSites ?? []
        let returnProof = Preservation.ReturnAddressProof()
        var hasProvenReturnTargets = preservedFacts?.hasProvenReturnTargets ?? true
        var needsReturnPreservation = preservedFacts?.needsReturnPreservation ?? false
        let traceReturnTargets = preservedFacts == nil && Preservation.requiresReturnAddressTrace(instructions)
        if !writtenCalleeSaved.isEmpty || traceReturnTargets {
            // Every visit to an sp move must prove its allocation.
            var stackMoves: [UInt64: Bool] = [:]
            let exits = Preservation.exitValues(
                blocks: blocks, entry: entry, addresses: addresses,
                callEffect: callEffect,
                exitEffect: { insn in
                    insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch
                        ? external(insn).map(calleeEffects) ?? CalleeEffect() : CalleeEffect()
                },
                callInputs: callInputs,
                // A callee's definite clobber is an unknown value, not a frame
                // address: read as one, a later store through it unproved
                // every save the caller made, and a method one call up lost
                // `self` across a call it never passed self to.
                clobbersMayAliasStack: false,
                onStackMove: { site, proven in stackMoves[site] = (stackMoves[site] ?? true) && proven },
                returnAddressProof: returnProof)
            hasProvenReturnTargets = exits != nil && returnProof.acceptsExits
            needsReturnPreservation = returnProof.needsPreservedRegisters
            allocationSites = exits == nil ? [] : stackMoves.filter(\.value).keys.sorted()
            if let exits {
                for values in exits.values {
                    clobbered.formUnion(writtenCalleeSaved.filter { values[$0] != .entry($0) })
                }
                // A reload holds only if every exit reloads the same slot.
                for key in clobbered {
                    let offsets = Set(exits.values.map { values -> Int64? in
                        if case .incoming(let offset)? = values[key] { offset } else { nil }
                    })
                    if offsets.count == 1, let offset = offsets.first ?? nil { restoredFrom[key] = offset }
                }
            } else {
                clobbered = writtenCalleeSaved
            }
        }
        // The save-slot escape exception belongs to GPRs only. A stored but
        // unrestored vector must still invalidate its callers' low lanes.
        // It needs a reload whose slot might be intact: a register the body
        // stores and nothing loads back is handed to the caller changed,
        // whatever convention the body keeps.
        let unprovedSaves = storedGeneralCalleeSaved.intersection(reloadableGeneralCalleeSaved)
        let definitelyClobbered = preservedFacts?.definitelyClobbered
            ?? clobbered.subtracting(unprovedSaves).subtracting(["x21"])
        var summary = CalleeRegisterSummary(
            argumentReads: reads,
            provenArgumentReads: provenReads,
            provenFloatArgumentReads: provenFloatReads,
            mayReadFloatArguments: mayReadFloat,
            floatArgumentWidths: floatWidths.filter { [16, 32, 64].contains($0.value) },
            mayWriteFloatResult: writesFloatResult,
            pendingReads: readFacts?.pendingReads ?? pending.keys.sorted().compactMap { pending[$0] },
            readsFramePointer: readsFramePointer,
            readsContextRegister: readsContextRegister,
            readsSelfRegister: readsSelfRegister,
            provenEntryRegisterReads: selfFlow?.provenReads ?? 0,
            pendingEntryRegisterReads: selfFlow?.pendingProvenReads ?? [],
            needsEntryPreservation: selfFlow?.needsEntryPreservation ?? false,
            clobberedCalleeSaved: clobbered,
            definitelyClobbered: definitelyClobbered,
            restoredFrom: restoredFrom.filter { definitelyClobbered.contains($0.key) },
            callees: callees.sorted(),
            outgoingCalls: storesOnlyToStack ? Self.distinctOutgoingCalls(outgoingCalls) : [],
            storesOnlyToStack: storesOnlyToStack,
            memoryEffect: readFacts?.memoryEffect ?? CalleeMemoryEffect.discover(in: function),
            inputProofEntry: readFacts?.inputProofEntry ?? instructions.first?.address,
            pureTailTarget: readFacts?.pureTailTarget ?? pureTailTarget(of: function, isFunction: isFunction),
            framedCallTarget: readFacts?.framedCallTarget ?? framedCallTarget(of: function, isFunction: isFunction),
            hasProvenReturnTargets: hasProvenReturnTargets, needsReturnPreservation: needsReturnPreservation)
        summary.leavesOnlyThroughReturn = leavesOnlyThroughReturn
        summary.handsContextToImport = handsContextToImport
        if let preservedFacts {
            summary.callerFrameReach = preservedFacts.callerFrameReach
            summary.frameReachCalls = preservedFacts.frameReachCalls
            summary.frameReachPoints = preservedFacts.frameReachPoints
        } else {
            let scan = CallerFrameReach.scan(instructions)
            summary.callerFrameReach = scan.own
            summary.frameReachPoints = scan.points.sorted()
            summary.frameReachCalls = scan.calls.keys.sorted().map {
                FrameReachCall(target: $0, depth: (scan.calls[$0] ?? nil) ?? -1)
            }
        }
        summary.hasUnresolvedSwiftErrorCall = preservedFacts?.hasUnresolvedSwiftErrorCall
            ?? (hasUnmodelledFallthrough || outgoingCalls.contains { call in
                guard let target = call.target else { return true }
                return !callees.contains(target)
            })
        summary.provenAllocationSites = allocationSites
        summary.terminalTargets = Self.terminalTargets(of: instructions)
        summary.readsIncomingStack = Self.readsIncomingStack(instructions)
        summary.hasOpaqueInputTransfer = readFacts?.hasOpaqueInputTransfer ?? instructions.contains { insn in
            if insn.controlFlow == .branch {
                return function.switchTargets[insn.address] == nil
                    && !(insn.branchTarget.map(addresses.contains) ?? false)
            }
            guard insn.controlFlow == .call else { return false }
            guard let target = insn.branchTarget else { return true }
            return !isFunction(target) && calleeArity(target) == nil
        }
        summary.mayReadRegisters = mayRead
        summary.mayWriteResult = writesResult
        summary.writesResultItself = writesOwnResult && !transfersOut && returns
        summary.resultReads = readFacts?.resultReads ?? Self.resultReads(
            instructions, blockStarts: Set(blocks.map(\.startAddress)), isFunction: isFunction,
            provenNonThrowing: DisassembledFunction.splitSignature(function.analysisDisplayName)
                .map { !$0.isThrowing } ?? false)
        return summary
    }

    /// Whether a load reads at or above the entry sp, on the path that runs
    /// on from the entry through calls and the fall-through of conditional
    /// branches, before an unconditional transfer or an sp change it cannot
    /// follow. Above the entry sp is the caller's outgoing area, and only
    /// stack arguments live there: `c9(long a, …, long i)` loads i from
    /// `[sp]`. The register arguments alone are then not the whole call.
    ///
    /// A function with a frame reads them through x29 (`add x29, sp, #0x10`
    /// then `ldr x8, [x29, #0x10]`), after a call (`sinkv(); return a + i`)
    /// or after a test (`if (a) return sink(i)`): reading only sp on the
    /// straight line to the first call or branch, those calls rendered as
    /// complete (`fa(arg0, 1, 2, 3, 4, 5, 6, 7)` at -O0). Neither a call nor
    /// a conditional branch moves sp, and x29 is preserved across calls.
    static func readsIncomingStack(_ instructions: [Instruction]) -> Bool {
        var sp: Int64? = 0
        var framePointer: Int64?
        // Stored below the entry sp: the function has its own frame, so a
        // read above it is an argument whatever register it loads. Before
        // that, a load into x19-x30 restores its caller's registers: an
        // outlined epilogue fragment runs on its caller's frame (`ldp x29,
        // x30, [sp, #0x10]`), and its reads above its entry sp are saves.
        var ownsFrame = false
        // Bytes at or above the entry sp the function wrote itself: a load
        // of them reads its own value, not an argument. Go spills its
        // register arguments into the caller's area and reloads them
        // (`str x0, [sp, #0x38]` … `ldr x1, [sp, #0x48]`), and every Go
        // call ended in `…`.
        var ownStores: [Range<Int64>] = []
        for insn in instructions {
            switch insn.controlFlow {
            case .branch?, .return?: return false
            case nil: return false
            case .sequential?, .call?, .conditionalBranch?: break
            }
            guard let detail = insn.detail else { return false }
            if let memory = detail.operands.first(where: { $0.operand.isMemory }),
               case .memory(let base?, let index, let displacement) = memory.operand,
               base.kind == .stackPointer || (base.kind == .gpr && base.number == 29) {
                let viaFramePointer = base.kind == .gpr
                guard index == nil, let origin = viaFramePointer ? framePointer : sp,
                      let plan = FrameCoordinatePlanner.exactAccess(
                        .point(origin), displacement: displacement, postIndex: detail.postIndex,
                        writeback: detail.writeback, trailingImmediate: detail.operands.last?.operand.immediateValue)
                else { return false }
                let bytes = detail.operands.reduce(Int64(0)) { total, info in
                    guard case .register(let register) = info.operand,
                          register.kind == .gpr || register.kind == .vector || register.kind == .zero
                    else { return total }
                    return total + Int64(max(register.widthBits, 8) / 8)
                }
                let range = plan.start ..< plan.start + max(bytes, 1)
                if memory.isWritten {
                    if plan.start < 0 { ownsFrame = true } else { ownStores.append(range) }
                }
                let reloadsOwnStore = range.allSatisfy { byte in ownStores.contains { $0.contains(byte) } }
                let loadsArgumentRegister = detail.operands.contains { info in
                    guard info.isWritten, case .register(let register) = info.operand else { return false }
                    if register.kind == .vector { return true }
                    return register.kind == .gpr && (ownsFrame || register.number <= 18)
                }
                if memory.isRead, !memory.isWritten, plan.start >= 0, loadsArgumentRegister, !reloadsOwnStore { return true }
                if case .point(let after)? = plan.after {
                    if viaFramePointer { framePointer = after } else { sp = after }
                }
                continue
            }
            let written = detail.writtenRegisterKeys
            if written.contains("x29") {
                // `add x29, sp, #n` or `mov x29, sp` sets the frame pointer
                // from a known sp; any other write loses it.
                let operands = detail.operands
                framePointer = nil
                if let sp, operands.count >= 2, operands[1].operand.register?.kind == .stackPointer {
                    if operands.count == 2 { framePointer = sp }
                    else if operands.count == 3, let amount = operands[2].shiftedImmediate {
                        if detail.id == AARCH64_INS_ADD { framePointer = sp + amount }
                        if detail.id == AARCH64_INS_SUB { framePointer = sp - amount }
                    }
                }
            }
            guard written.contains("sp") else { continue }
            // `sub sp, sp, #n` / `add sp, sp, #n`; any other write loses sp.
            let operands = detail.operands
            guard let current = sp, operands.count == 3, operands[0].operand.register?.kind == .stackPointer,
                  operands[1].operand.register?.kind == .stackPointer,
                  let amount = operands[2].shiftedImmediate,
                  detail.id == AARCH64_INS_SUB || detail.id == AARCH64_INS_ADD
            else { return false }
            sp = current + (detail.id == AARCH64_INS_SUB ? -amount : amount)
        }
        return false
    }

    private static func pureTailTarget(
        of function: DisassembledFunction, isFunction: (UInt64) -> Bool
    ) -> UInt64? {
        guard function.instructions.count == 1, let branch = function.instructions.first,
              branch.address == function.startAddress,
              branch.controlFlow == .branch, branch.detail?.id == AARCH64_INS_B,
              let target = branch.branchTarget, target != branch.address, isFunction(target)
        else { return nil }
        return target
    }

    static func framedCallTarget(
        of function: DisassembledFunction, isFunction: (UInt64) -> Bool
    ) -> UInt64? {
        let instructions = function.instructions
        guard instructions.count == 5,
              instructions.enumerated().allSatisfy({ $0.element.address == function.startAddress + UInt64(4 * $0.offset) }),
              let save = instructions[0].detail, save.id == AARCH64_INS_STP,
              save.writeback, !save.postIndex, save.operands.count == 3,
              case .register(let fp) = save.operands[0].operand, fp.key == "x29", fp.widthBits == 64,
              case .register(let lr) = save.operands[1].operand, lr.key == "x30", lr.widthBits == 64,
              case .memory(let sp?, nil, -16) = save.operands[2].operand, sp.kind == .stackPointer,
              let establish = instructions[1].detail, establish.id == AARCH64_INS_MOV,
              establish.operands.count == 2,
              case .register(let frame) = establish.operands[0].operand, frame.key == "x29", frame.widthBits == 64,
              case .register(let stack) = establish.operands[1].operand, stack.kind == .stackPointer, stack.widthBits == 64,
              instructions[2].controlFlow == .call, instructions[2].detail?.id == AARCH64_INS_BL,
              let target = instructions[2].branchTarget, target != function.startAddress, isFunction(target),
              let restore = instructions[3].detail, restore.id == AARCH64_INS_LDP,
              restore.writeback, restore.postIndex, restore.operands.count == 4,
              case .register(let restoredFP) = restore.operands[0].operand, restoredFP.key == "x29", restoredFP.widthBits == 64,
              case .register(let restoredLR) = restore.operands[1].operand, restoredLR.key == "x30", restoredLR.widthBits == 64,
              case .memory(let restoredSP?, nil, 0) = restore.operands[2].operand, restoredSP.kind == .stackPointer,
              restore.operands[3].operand.immediateValue == 16,
              instructions[4].controlFlow == .return, let exit = instructions[4].detail, exit.id == AARCH64_INS_RET,
              exit.operands.count <= 1,
              exit.operands.allSatisfy({ if case .register(let register) = $0.operand { return register.key == "x30" }; return false })
        else { return nil }
        return target
    }

    /// Marks each body that writes no field of any object: it stores only
    /// into its own stack, makes no indirect call, and calls only runtime
    /// functions that write none (`CallFacts.writesNoFields`) or bodies
    /// already marked. A least fixpoint, so a cycle is never marked; a call
    /// to a runtime stub needs its name and actual provider contract. -Osize outlines
    /// `swift_beginAccess` into `OUTLINED_FUNCTION_3` (`mov x2, #0;
    /// mov x3, #0; b swift_beginAccess`), and a call to it forgot every field
    /// of self the caller held.
    /// `name` gives a stub's name: the summaries are built before any call
    /// is named. ARC calls also need the resolver's exact provider proof,
    /// and an access marker its library binding; the defaults keep an
    /// unproved retain or marker opaque.
    static func closeOverFieldWrites(
        _ summaries: inout [UInt64: CalleeRegisterSummary],
        arcIdentityContract: (UInt64, String) -> Bool = { _, _ in false },
        namedABIContract: (UInt64, String) -> Bool = { _, _ in false },
        name: (UInt64) -> String?
    ) {
        let starts = summaries.keys.sorted()
        var changed = true
        while changed {
            changed = false
            for start in starts {
                guard let summary = summaries[start], !summary.writesNoFields, summary.storesOnlyToStack else { continue }
                let preserving = summary.outgoingCalls.allSatisfy { call in
                    guard let target = call.target else { return false }
                    if call.isFunction { return summaries[target]?.writesNoFields ?? false }
                    return name(target).map { callee in
                        ValueTracer.CallFacts(callee: callee,
                            arcIdentityContract: arcIdentityContract(target, callee),
                            namedABIContract: namedABIContract(target, callee)).writesNoFields
                    } ?? false
                }
                if preserving {
                    summaries[start]?.writesNoFields = true
                    changed = true
                }
            }
        }
    }

    /// A summary that claims nothing about callee-saved registers.
    func claimingNothing() -> CalleeRegisterSummary {
        CalleeRegisterSummary(
            argumentReads: argumentReads, provenArgumentReads: provenArgumentReads,
            provenFloatArgumentReads: provenFloatArgumentReads, mayReadFloatArguments: mayReadFloatArguments, floatArgumentWidths: floatArgumentWidths,
            mayWriteFloatResult: true, pendingReads: pendingReads,
            readsFramePointer: readsFramePointer,
            readsContextRegister: readsContextRegister, clobberedCalleeSaved: Self.calleeSavedKeys,
            definitelyClobbered: Self.calleeSavedKeys, callees: callees, memoryEffect: memoryEffect,
            inputProofEntry: inputProofEntry, pureTailTarget: pureTailTarget, framedCallTarget: framedCallTarget, hasOpaqueInputTransfer: hasOpaqueInputTransfer, hasUnresolvedSwiftErrorCall: hasUnresolvedSwiftErrorCall)
            .keepingReadRegisters(mayReadRegisters, readsIncomingStack: readsIncomingStack,
                                  handsContextToImport: handsContextToImport)
            .keepingCallerFrameReach(callerFrameReach, calls: frameReachCalls, points: frameReachPoints)
            .keepingTerminalTargets(terminalTargets)
    }

    private func keepingTerminalTargets(_ targets: [UInt64]?) -> CalleeRegisterSummary {
        var summary = self
        summary.terminalTargets = targets
        return summary
    }

    private static func savesOrRestoresLinkRegisterInFrame(_ insn: Instruction) -> Bool {
        let mnemonic = insn.text.prefix { $0 != " " && $0 != "\t" }
        return ["stp", "str", "ldp", "ldr"].contains(String(mnemonic)) && insn.text.contains("[sp")
    }

    /// How control leaves a body that has no return in it, or nil when it
    /// may return: it has a `ret`, an indirect branch, or an end that is
    /// neither a trap, a call nor an unconditional branch (it runs into
    /// what follows), or it uses its return address as a value. A call in the middle is taken to come back; whether
    /// it does is the callee's own answer, not this body's.
    static func terminalTargets(of instructions: [Instruction]) -> [UInt64]? {
        guard let first = instructions.first, let last = instructions.last else { return nil }
        let body = first.address ... last.address
        var targets: [UInt64] = []
        for insn in instructions {
            // A body that uses its return address as a value can hand it
            // to whatever resumes the caller (Go's `runtime.morestack`
            // stores x30 in the goroutine and never executes a `ret`).
            // Only the frame's own save and restore are not that.
            if insn.text.contains("x30"), !Self.savesOrRestoresLinkRegisterInFrame(insn) { return nil }
            switch insn.controlFlow {
            case .return: return nil
            case .branch, .conditionalBranch:
                guard let target = insn.branchTarget else { return nil }
                if !body.contains(target) { targets.append(target) }
            default: break
            }
        }
        if last.isTrap || last.controlFlow == .branch { return targets }
        guard last.controlFlow == .call, let target = last.branchTarget else { return nil }
        targets.append(target)
        return targets
    }

    private func keepingCallerFrameReach(
        _ reach: Int64, calls: [FrameReachCall], points: [Int64]
    ) -> CalleeRegisterSummary {
        var summary = self
        summary.callerFrameReach = reach
        summary.frameReachCalls = calls
        summary.frameReachPoints = points
        return summary
    }


    /// The facts a rebuild from the initializer would otherwise reset.
    private func keepingReadRegisters(
        _ bits: UInt32, readsIncomingStack: Bool, handsContextToImport: Bool
    ) -> CalleeRegisterSummary {
        var summary = self
        summary.mayReadRegisters = bits
        summary.readsIncomingStack = readsIncomingStack
        summary.handsContextToImport = handsContextToImport
        return summary
    }

    /// A callee's reach above its own entry sp starts that far down this
    /// body's frame: what is left above this body's entry sp is the
    /// callee's reach less the depth of sp at the call. With no bound on
    /// the depth, any reach of the callee is this body's whole reach.
    static func closeOverCallerFrameReach(_ summaries: inout [UInt64: CalleeRegisterSummary]) {
        var callers: [UInt64: [UInt64]] = [:]
        for start in summaries.keys.sorted() {
            for call in summaries[start]?.frameReachCalls ?? [] { callers[call.target, default: []].append(start) }
        }
        var worklist = summaries.keys.filter {
            summaries[$0]?.callerFrameReach != 0 || summaries[$0]?.frameReachPoints.isEmpty == false
        }.sorted()
        while let start = worklist.popLast() {
            guard let callee = summaries[start], callee.callerFrameReach > 0 || !callee.frameReachPoints.isEmpty
            else { continue }
            let reach = callee.callerFrameReach
            for caller in callers[start] ?? [] {
                guard let summary = summaries[caller] else { continue }
                var passed = summary.callerFrameReach
                var points = Set(summary.frameReachPoints)
                for call in summary.frameReachCalls where call.target == start {
                    guard reach != CallerFrameReach.unbounded, call.depth >= 0 else {
                        passed = CallerFrameReach.unbounded
                        continue
                    }
                    passed = max(passed, reach - call.depth)
                    // A point below this body's entry sp is one of its own slots.
                    points.formUnion(callee.frameReachPoints.filter { $0 >= call.depth }.map { $0 - call.depth })
                }
                if points.count > CallerFrameReach.pointLimit { passed = CallerFrameReach.unbounded }
                if passed == CallerFrameReach.unbounded { points = [] }
                let sorted = points.sorted()
                guard passed != summary.callerFrameReach || sorted != summary.frameReachPoints else { continue }
                summaries[caller]?.callerFrameReach = passed
                summaries[caller]?.frameReachPoints = sorted
                worklist.append(caller)
            }
        }
    }

    /// Initial read/preservation analyses precede the callee summaries. Once
    /// every immutable body effect is available, repeat only its callers so
    /// all three memory consumers see the same proof before reads are closed.
    /// This pass carries memory alone; call-clobber closure remains separate.
    static func refineMemory(
        _ summaries: inout [UInt64: CalleeRegisterSummary],
        recompute: (UInt64, (UInt64) -> CalleeEffect) -> CalleeRegisterSummary?
    ) {
        let effects = summaries.compactMapValues { summary -> CalleeEffect? in
            guard case .literalStores = summary.memoryEffect else { return nil }
            return CalleeEffect(memoryEffect: summary.memoryEffect, entryValueClobbers: summary.clobberedCalleeSaved)
        }
        guard !effects.isEmpty else { return }
        let callers = summaries.keys.sorted().filter { start in
            summaries[start]?.callees.contains { effects[$0] != nil } == true
        }
        for start in callers {
            summaries[start] = recompute(start, { effects[$0] ?? CalleeEffect() })
                ?? summaries[start]?.claimingNothing()
        }
    }

    /// After each `bl` to an in-image function, the result registers read
    /// before written, to the end of the call's block.
    ///
    /// A caller that returns right after the call with x21 as the callee
    /// left it may be handing on the callee's error: a throwing witness thunk
    /// is `bl f; and w0, w0, #1; ret`. Unless its own signature says it does
    /// not throw, that counts as reading x21.
    static func resultReads(
        _ instructions: [Instruction], blockStarts: Set<UInt64>, isFunction: (UInt64) -> Bool,
        provenNonThrowing: Bool = false
    ) -> [UInt64: ResultRead] {
        var reads: [UInt64: ResultRead] = [:]
        let keys: [(String, ResultRead)] = [("x0", .x0), ("x1", .x1), ("v0", .v0), ("v1", .v1), ("x21", .x21)]
        for (index, insn) in instructions.enumerated() where insn.controlFlow == .call {
            guard let target = insn.branchTarget, isFunction(target) else { continue }
            var read: ResultRead = []
            var written = Set<String>()
            var next = index + 1
            while next < instructions.count, !blockStarts.contains(instructions[next].address),
                  let detail = instructions[next].detail {
                let used = detail.readRegisterKeys
                for (key, bit) in keys where used.contains(key) && !written.contains(key) { read.insert(bit) }
                written.formUnion(detail.writtenRegisterKeys)
                let flow = instructions[next].controlFlow
                if !provenNonThrowing, !written.contains("x21"),
                   flow == .return || (flow == .branch && instructions[next].branchTarget == nil) {
                    read.insert(.x21)
                }
                if flow != .sequential { break }
                next += 1
            }
            if !read.isEmpty { reads[target, default: []].formUnion(read) }
        }
        return reads
    }

    /// Each in-image function whose callers prove its result is one integer
    /// or pointer in x0: some caller reads x0 after calling it and none reads
    /// x1, v0 or v1. A caller reading two registers, or both banks, proves no
    /// one register.
    /// A function that may throw proves none either: its exit can be a throw
    /// (an error in x21), and a stripped one has no `throws` to say so. A
    /// caller reading x21 after the call, or a body that leaves x21 changed,
    /// is that sign.
    static func callerProvenResults(
        _ summaries: [UInt64: CalleeRegisterSummary]
    ) -> [UInt64: Disassembler.SwiftReturnRegister] {
        var seen: [UInt64: ResultRead] = [:]
        for caller in summaries.keys.sorted() {
            for (callee, read) in summaries[caller]?.resultReads ?? [:] { seen[callee, default: []].formUnion(read) }
        }
        // Only x0: a float's width (Float or Double) is its type's, which a
        // function with no signature does not have, so v0 proves nothing
        // printable yet.
        return seen.filter { summaries[$0.key]?.clobberedCalleeSaved.contains("x21") == false }.compactMapValues { read in
            read == .x0 ? .integer : nil
        }
    }

    /// The functions some caller reads x1 after calling: each returns
    /// something there, so its x0 is one part of its result.
    static func secondWordResults(_ summaries: [UInt64: CalleeRegisterSummary]) -> Set<UInt64> {
        var results = Set<UInt64>()
        for summary in summaries.values {
            for (callee, read) in summary.resultReads where read.contains(.x1) { results.insert(callee) }
        }
        return results
    }

    /// The functions whose callers read x21 only as a possible forwarded
    /// error (`resultReads`: a caller that returns right after the call
    /// with x21 untouched) and at most x0 besides, whose own body leaves
    /// x21 alone. The x21 read keeps `callerProvenResults` from proving
    /// x0, but nothing in the image disproves a lone x0 result: clang's
    /// `bl pick2; add w0, w0, #1; ret` reads {x0, x21}, and `bl csum; ldp
    /// x29, x30, …; ret` reads {x21}.
    static func undecidedLoneResults(_ summaries: [UInt64: CalleeRegisterSummary]) -> Set<UInt64> {
        var seen: [UInt64: ResultRead] = [:]
        for caller in summaries.keys.sorted() {
            for (callee, read) in summaries[caller]?.resultReads ?? [:] { seen[callee, default: []].formUnion(read) }
        }
        return Set(seen.compactMap { callee, read in
            read.contains(.x21) && read.isSubset(of: [.x0, .x21])
                && summaries[callee]?.clobberedCalleeSaved.contains("x21") == false ? callee : nil
        })
    }

    /// The functions whose only doubt about a one-register result is their
    /// own body: it is not shown to restore x21, and no caller reads a
    /// second result word (x1 or v1) after calling it. Whether that x21 is
    /// a thrown error or a saved register the proof lost is the body's to
    /// answer (`Disassembler.savesErrorRegisterOnEntry`).
    static func ownErrorRegisterDoubts(_ summaries: [UInt64: CalleeRegisterSummary]) -> Set<UInt64> {
        var seen: [UInt64: ResultRead] = [:]
        for caller in summaries.keys.sorted() {
            for (callee, read) in summaries[caller]?.resultReads ?? [:] { seen[callee, default: []].formUnion(read) }
        }
        return Set(summaries.compactMap { start, summary in
            summary.clobberedCalleeSaved.contains("x21") && (seen[start] ?? []).isDisjoint(with: [.x1, .v1]) ? start : nil
        })
    }

    /// The functions the image says anything about the result of: a caller
    /// reads a register after calling it, or the body leaves x21 changed.
    static func resultEvidence(_ summaries: [UInt64: CalleeRegisterSummary]) -> Set<UInt64> {
        var evidence = Set<UInt64>()
        for caller in summaries.keys.sorted() {
            for (callee, read) in summaries[caller]?.resultReads ?? [:] where !read.isEmpty { evidence.insert(callee) }
        }
        for (start, summary) in summaries where summary.clobberedCalleeSaved.contains("x21") { evidence.insert(start) }
        return evidence
    }

    /// A callee's printed name says it takes its async context in x22: the
    /// function's own effects include `async` (`swiftasync`). An `async`
    /// inside a parameter or result type is not the callee's effect, and a
    /// name with no signature has no such role.
    static func isAsyncSignature(_ name: String?) -> Bool {
        guard let name, name.contains(" async") else { return false }
        return DisassembledFunction.splitSignature(name)?.isAsync == true
    }

    /// Carries argument reads through calls to in-image functions: each
    /// pending call reads the registers its target reads, among those the
    /// body had not written there. A target with no summary reads every one.
    /// This is the least fixpoint, from each body's own reads up, so a
    /// register counts only through a finite chain of calls that reads it,
    /// which every real read is. GP and FP masks only grow, so the finite
    /// register banks converge without a cap; the pending calls are
    /// then resolved and dropped.
    ///
    /// A helper whose body calls another in-image function counted as
    /// reading every unwritten register, and its callers passed it whatever
    /// those held: a Terminal helper reached x4 and x5 only through such a
    /// call, and a caller rendered it with two of its own arguments.
    ///
    /// `takesAsyncContext` gives the role of an import stub: true when the
    /// function bound to it takes its async context in x22
    /// (`isAsyncSignature`). A body that reaches an import with its
    /// caller's x22 (`handsContextToImport`) reads the context register when
    /// one of the imports it reaches has that role, before the fixpoint, so
    /// its callers inherit the read as they do any other: a veneer `b
    /// <async import>` hid the import from `bl veneer`, and the caller kept
    /// the context slot the import wrote. Which of several imports the
    /// unwritten x22 reached is not kept, so one with the role anywhere in
    /// the body counts. With no role given, no import takes x22.
    static func closeOverReads(
        _ summaries: inout [UInt64: CalleeRegisterSummary],
        takesAsyncContext: (UInt64) -> Bool = { _ in false }
    ) {
        let starts = summaries.keys.sorted()
        for start in starts where summaries[start]?.handsContextToImport == true {
            if summaries[start]?.callees.contains(where: takesAsyncContext) == true {
                summaries[start]?.readsContextRegister = true
                summaries[start]?.mayReadRegisters |= contextRegisterBit
            }
            summaries[start]?.handsContextToImport = false
        }
        var callers: [UInt64: [UInt64]] = [:]
        for start in starts {
            for target in Set((summaries[start]?.pendingReads ?? []).map(\.target)).sorted() {
                callers[target, default: []].append(start)
            }
        }
        var worklist = starts.filter { summaries[$0]?.pendingReads.isEmpty == false }
        var queued = Set(worklist)
        var next = 0
        while next < worklist.count {
            let start = worklist[next]
            next += 1
            queued.remove(start)
            guard let summary = summaries[start] else { continue }
            var reads = summary.argumentReads
            var readsFramePointer = summary.readsFramePointer
            var readsContextRegister = summary.readsContextRegister
            var readsSelfRegister = summary.readsSelfRegister
            var mayRead = summary.mayReadRegisters
            var possibleFloats = summary.mayReadFloatArguments
            var opaqueInputs = summary.hasOpaqueInputTransfer
            for call in summary.pendingReads {
                mayRead |= (summaries[call.target]?.mayReadRegisters ?? allRegisterBits) & call.unwrittenRegisters
                possibleFloats |= (summaries[call.target]?.mayReadFloatArguments ?? 0xff) & call.unwrittenFloatArguments
                let targetReads = summaries[call.target]?.argumentReads ?? RegisterSet(0 ..< argumentKeys.count)
                // Forwarding a finite provider's proved word leaves the source
                // count unknown through an ordinary BL. This is not the
                // positive alias/frame proof and adds no formal parameter.
                let forwardsGP = (summaries[call.target]?.provenArgumentReads ?? []).contains {
                    call.unwritten & (1 << $0) != 0
                }
                let forwardsFP = (summaries[call.target]?.provenFloatArgumentReads ?? []).contains {
                    $0 < 8 && call.unwrittenFloatArguments & (1 << $0) != 0
                }
                if forwardsGP || forwardsFP { opaqueInputs = true }
                // Registry membership is not a usable body summary. Missing
                // callees contribute an unknown extent alongside their MAY
                // reads; a present false fact remains a negative control.
                if call.unwritten != 0 || call.unwrittenFloatArguments != 0,
                   (summaries[call.target]?.hasOpaqueInputTransfer ?? true) {
                    opaqueInputs = true
                }
                for index in targetReads where call.unwritten & (1 << index) != 0 { reads.insert(index) }
                if call.unwritten & framePointerBit != 0, summaries[call.target]?.readsFramePointer ?? true {
                    readsFramePointer = true
                }
                if call.unwritten & contextRegisterBit != 0, summaries[call.target]?.readsContextRegister ?? true {
                    readsContextRegister = true
                }
                if call.unwritten & selfRegisterBit != 0, summaries[call.target]?.readsSelfRegister ?? true {
                    readsSelfRegister = true
                }
            }
            guard reads != summary.argumentReads || readsFramePointer != summary.readsFramePointer
                || readsContextRegister != summary.readsContextRegister
                || readsSelfRegister != summary.readsSelfRegister
                || mayRead != summary.mayReadRegisters
                || possibleFloats != summary.mayReadFloatArguments
                || opaqueInputs != summary.hasOpaqueInputTransfer
            else { continue }
            summaries[start] = summary.replacingReads(
                reads, readsFramePointer: readsFramePointer, readsContextRegister: readsContextRegister,
                readsSelfRegister: readsSelfRegister)
            summaries[start]?.mayReadRegisters = mayRead
            summaries[start]?.mayReadFloatArguments = possibleFloats
            summaries[start]?.hasOpaqueInputTransfer = opaqueInputs
            for caller in callers[start] ?? [] where queued.insert(caller).inserted {
                worklist.append(caller)
            }
        }
        for start in starts { summaries[start]?.pendingReads = [] }
        closeOverInputForwarders(&summaries, starts: starts)
    }

    /// A single direct branch or a canonical FP/LR frame around one direct
    /// call forwards its inputs unchanged. Other calls supply no such proof.
    /// Carry only proved inputs, with their floating-point widths, backwards
    /// from a decoded non-alias entry. Unrecognized calls keep their existing
    /// conservative policy, even when their possible reads close transitively.
    ///
    /// Seed no alias. A cycle, an unknown/interior target, a missing summary
    /// (including a bounded decode), or an undecoded entry cannot gain proof.
    /// Each resolved alias enters the queue once, so this needs neither
    /// recursion nor a depth cap and is bounded by the summary graph's size.
    private static func closeOverInputForwarders(
        _ summaries: inout [UInt64: CalleeRegisterSummary], starts: [UInt64]
    ) {
        var aliases: [UInt64: [UInt64]] = [:]
        for start in starts {
            guard let summary = summaries[start] else { continue }
            if let target = summary.inputForwardTarget {
                // Reclosing the same immutable summaries remains fail-closed:
                // a stale inherited proof cannot seed an alias cycle.
                summaries[start]?.provenArgumentReads = []
                summaries[start]?.provenFloatArgumentReads = []
                summaries[start]?.floatArgumentWidths = [:]
                guard summary.inputProofEntry == start,
                      summaries[target]?.inputProofEntry == target else { continue }
                aliases[target, default: []].append(start)
            }
        }
        // Only providers an alias actually reaches need queue space. Reuse the
        // caller's sorted entry list instead of sorting every summary again.
        var worklist = aliases.keys.sorted().filter { target in
            summaries[target]?.inputForwardTarget == nil
        }
        var resolved = Set(worklist)
        var next = 0
        while next < worklist.count {
            let target = worklist[next]
            next += 1
            guard let proof = summaries[target] else { continue }
            for start in aliases[target] ?? [] where resolved.insert(start).inserted {
                summaries[start]?.provenArgumentReads = proof.provenArgumentReads
                summaries[start]?.provenFloatArgumentReads = proof.provenFloatArgumentReads
                summaries[start]?.floatArgumentWidths = proof.floatArgumentWidths
                worklist.append(start)
            }
        }
    }

    private func replacingReads(
        _ reads: RegisterSet, readsFramePointer: Bool, readsContextRegister: Bool, readsSelfRegister: Bool
    ) -> CalleeRegisterSummary {
        var summary = CalleeRegisterSummary(
            argumentReads: reads, provenArgumentReads: provenArgumentReads,
            provenFloatArgumentReads: provenFloatArgumentReads, mayReadFloatArguments: mayReadFloatArguments, floatArgumentWidths: floatArgumentWidths,
            mayWriteFloatResult: mayWriteFloatResult, pendingReads: pendingReads,
            readsFramePointer: readsFramePointer,
            readsContextRegister: readsContextRegister, readsSelfRegister: readsSelfRegister,
            provenEntryRegisterReads: provenEntryRegisterReads, pendingEntryRegisterReads: pendingEntryRegisterReads,
            needsEntryPreservation: needsEntryPreservation,
            clobberedCalleeSaved: clobberedCalleeSaved,
            definitelyClobbered: definitelyClobbered, restoredFrom: restoredFrom, callees: callees,
            outgoingCalls: outgoingCalls, storesOnlyToStack: storesOnlyToStack, memoryEffect: memoryEffect,
            inputProofEntry: inputProofEntry, pureTailTarget: pureTailTarget, framedCallTarget: framedCallTarget,
            hasProvenReturnTargets: hasProvenReturnTargets, needsReturnPreservation: needsReturnPreservation,
            hasUnresolvedSwiftErrorCall: hasUnresolvedSwiftErrorCall,
            leavesOnlyThroughReturn: leavesOnlyThroughReturn)
        summary.mayWriteResult = mayWriteResult
        summary.resultReads = resultReads
        summary.provenAllocationSites = provenAllocationSites
        summary.terminalTargets = terminalTargets
        summary.mayReadRegisters = mayReadRegisters
        summary.callerFrameReach = callerFrameReach
        summary.frameReachCalls = frameReachCalls
        summary.frameReachPoints = frameReachPoints
        // Its body's stack reads are its own, whatever its callees read: a
        // callee whose register reads were widened by its calls lost the
        // flag here, so `fg(…)` read `fg()`.
        summary.readsIncomingStack = readsIncomingStack
        return summary
    }

    /// Close positive register uses only after call effects have settled.
    /// A caller forwards a role only when the actual register at the call
    /// has a MUST entry origin and a finite chain reaches an explicit use.
    /// Unknown callees and ungrounded cycles supply no positive evidence.
    static func closeOverProvenEntryReads(_ summaries: inout [UInt64: CalleeRegisterSummary]) {
        let starts = summaries.keys.sorted()
        var callers: [UInt64: [UInt64]] = [:]
        for start in starts {
            for target in Set((summaries[start]?.pendingEntryRegisterReads ?? []).map(\.target)).sorted() {
                callers[target, default: []].append(start)
            }
        }
        var worklist = starts.filter { summaries[$0]?.pendingEntryRegisterReads.isEmpty == false }
        var queued = Set(worklist)
        var next = 0
        while next < worklist.count {
            let start = worklist[next]
            next += 1
            queued.remove(start)
            guard let summary = summaries[start] else { continue }
            var reads = summary.provenEntryRegisterReads
            for call in summary.pendingEntryRegisterReads {
                guard let callee = summaries[call.target] else { continue }
                let inputs = callee.provenEntryRegisterReads
                reads |= call.origins(consumedBy: inputs)
            }
            guard reads != summary.provenEntryRegisterReads else { continue }
            summaries[start]?.provenEntryRegisterReads = reads
            for caller in callers[start] ?? [] where queued.insert(caller).inserted { worklist.append(caller) }
        }
        for start in starts { summaries[start]?.pendingEntryRegisterReads = [] }
    }

    /// Whether an instruction uses a callee-saved register (`key`, x29 or
    /// x22) as a value: as a memory base, or read by anything but a store of
    /// it to a stack-pointer address (the save a prologue makes, `stp x29,
    /// x30, [sp, #-16]!`).
    static func uses(_ key: String, in detail: StructuredInsn) -> Bool {
        let operands = detail.operands
        var memoryBase: String?
        for info in operands {
            if case .memory(let base?, let index, _) = info.operand {
                if base.key == key || index?.key == key { return true }
                memoryBase = base.key
            }
        }
        let readsIt = operands.contains { info in
            if case .register(let register) = info.operand, register.key == key { return info.access == 0 || info.isRead }
            return false
        } || detail.readRegisterKeys.contains(key)
        guard readsIt else { return false }
        let isStore = operands.contains { $0.operand.isMemory && $0.isWritten }
        return !(isStore && memoryBase == "sp")
    }

    /// Carries callee effects through calls: a function whose callees change
    /// a register may not hand it back either, and one whose epilogue is an
    /// outlined fragment gets back what that fragment reloads. Each summary
    /// whose callees change anything is rebuilt from their current effects
    /// (`recompute`), and its callers again whenever its own effect changes,
    /// until nothing changes. Every summary is then built from its callees'
    /// final effects, which is what makes it sound: by induction over a
    /// returning call's depth, each callee keeps the effect its caller
    /// assumed. A rebuild replaces the summary rather than merging with it,
    /// since a first summary built before its callees' effects were known is
    /// not a claim to keep: merged in, a function that writes x19 itself
    /// kept that clobber after its outlined epilogue was seen to reload it.
    ///
    /// A run still changing at the cap claims nothing for the functions
    /// waiting to be rebuilt and for every function that calls one of them,
    /// directly or not: those were built on effects that are now stale.
    /// The callback receives this body's existing, closed read facts and
    /// whether its exit preservation is still current. An entry-role-only
    /// refresh must replay positive uses, but can reuse that preservation.
    static func closeOverCalls(
        _ summaries: inout [UInt64: CalleeRegisterSummary],
        cap fixedCap: Int? = nil,
        rebuildingEntryRoles: Bool = true,
        recompute: (UInt64, (UInt64) -> CalleeEffect, CalleeRegisterSummary, Bool) -> CalleeRegisterSummary?
    ) {
        let starts = summaries.keys.sorted()
        if !rebuildingEntryRoles {
            // Unrequested positive facts are absent, never provisional facts
            // from before call effects settled. Leaves need this too.
            for start in starts {
                summaries[start]?.provenEntryRegisterReads = 0
                summaries[start]?.pendingEntryRegisterReads = []
                summaries[start]?.needsEntryPreservation = false
            }
        }
        var callers: [UInt64: [UInt64]] = [:]
        for start in starts {
            for callee in summaries[start]?.callees ?? [] where summaries[callee] != nil {
                callers[callee, default: []].append(start)
            }
        }
        var needsPreservation = Set(starts.filter { start in
            summaries[start]?.callees.contains {
                summaries[$0]?.definitelyClobbered.isEmpty == false || summaries[$0]?.readsFramePointer == true
                    || (summaries[start]?.needsReturnPreservation == true && summaries[$0]?.clobberedCalleeSaved.isEmpty == false)
            } == true
        })
        var worklist = starts.filter { start in
            needsPreservation.contains(start) || (rebuildingEntryRoles && (summaries[start]?.needsEntryPreservation == true
                || summaries[start]?.callees.contains {
                    summaries[$0]?.clobberedCalleeSaved.isEmpty == false
            } == true))
        }
        var queued = Set(worklist)
        var rounds = 0
        var next = 0
        // A run that settles rebuilds each function a few times at most; the
        // cap stops only one whose effects keep feeding each other (a cycle).
        let edges = callers.values.reduce(0) { $0 + $1.count }
        let cap = fixedCap ?? (summaries.count + (2 * calleeSavedKeys.count + 1) * edges + 64)
        while next < worklist.count {
            let start = worklist[next]
            next += 1
            queued.remove(start)
            rounds += 1
            guard rounds <= cap else {
                Probe.record(.summaryCap, at: start, ["pass": .label("call-clobbers")])
                var unsettled = Set([start] + Array(worklist[next...]))
                var pending = unsettled.sorted()
                while let next = pending.popLast() {
                    for caller in callers[next] ?? [] where unsettled.insert(caller).inserted {
                        pending.append(caller)
                    }
                }
                for function in unsettled.sorted() {
                    summaries[function] = summaries[function]?.claimingNothing()
                }
                return
            }
            guard let old = summaries[start] else { continue }
            // A body that cannot be summarised again claims nothing, rather
            // than keeping a summary built before its callees were known.
            // Consume before rebuilding: a recursive carried-effect change
            // below must be able to invalidate this body's next visit.
            let reusePreservation = needsPreservation.remove(start) == nil
            let rebuilt = recompute(start, { summaries[$0]?.effect ?? CalleeEffect() }, old, reusePreservation)
                ?? old.claimingNothing()
            var new = CalleeRegisterSummary(
                argumentReads: old.argumentReads,
                provenArgumentReads: old.provenArgumentReads,
                provenFloatArgumentReads: old.provenFloatArgumentReads,
                mayReadFloatArguments: old.mayReadFloatArguments,
                floatArgumentWidths: old.floatArgumentWidths,
                mayWriteFloatResult: old.mayWriteFloatResult,
                pendingReads: old.pendingReads,
                readsFramePointer: old.readsFramePointer,
                readsContextRegister: old.readsContextRegister,
                // Reads are closed over already (`closeOverReads`); a
                // rebuild for clobbers keeps them. Left to its default, a
                // function calling a clobbering fragment read as reading x20
                // again, and a temporary its caller parked there as `self`.
                readsSelfRegister: old.readsSelfRegister,
                provenEntryRegisterReads: rebuildingEntryRoles ? rebuilt.provenEntryRegisterReads : 0,
                pendingEntryRegisterReads: rebuildingEntryRoles ? rebuilt.pendingEntryRegisterReads : [],
                needsEntryPreservation: rebuildingEntryRoles && rebuilt.needsEntryPreservation,
                clobberedCalleeSaved: rebuilt.clobberedCalleeSaved,
                definitelyClobbered: rebuilt.definitelyClobbered,
                restoredFrom: rebuilt.restoredFrom,
                callees: old.callees,
                outgoingCalls: old.outgoingCalls,
                storesOnlyToStack: old.storesOnlyToStack, memoryEffect: old.memoryEffect,
                inputProofEntry: old.inputProofEntry, pureTailTarget: old.pureTailTarget, framedCallTarget: old.framedCallTarget,
                hasOpaqueInputTransfer: old.hasOpaqueInputTransfer,
                hasProvenReturnTargets: rebuilt.hasProvenReturnTargets, needsReturnPreservation: rebuilt.needsReturnPreservation,
                hasUnresolvedSwiftErrorCall: old.hasUnresolvedSwiftErrorCall,
                leavesOnlyThroughReturn: old.leavesOnlyThroughReturn)
            // The sites change no other summary, so they take no part in
            // the fixpoint's comparison: a change to them alone updates in
            // place.
            new.provenAllocationSites = old.provenAllocationSites
            new.terminalTargets = old.terminalTargets
            new.mayReadRegisters = old.mayReadRegisters
            new.readsIncomingStack = old.readsIncomingStack
            new.callerFrameReach = old.callerFrameReach
            new.frameReachCalls = old.frameReachCalls
            new.frameReachPoints = old.frameReachPoints
            guard new != old else {
                summaries[start]?.provenAllocationSites = rebuilt.provenAllocationSites
                continue
            }
            new.provenAllocationSites = rebuilt.provenAllocationSites
            new.mayWriteResult = old.mayWriteResult
            new.resultReads = old.resultReads
            summaries[start] = new
            var newCarriedEffect = new.effect
            var oldCarriedEffect = old.effect
            newCarriedEffect.entryValueClobbers = nil
            oldCarriedEffect.entryValueClobbers = nil
            let directClobbersChanged = new.clobberedCalleeSaved != old.clobberedCalleeSaved
            guard newCarriedEffect != oldCarriedEffect
                || (rebuildingEntryRoles && new.effect != old.effect)
                || directClobbersChanged else { continue }
            for caller in callers[start] ?? [] {
                let returnDependencyChanged = directClobbersChanged && summaries[caller]?.needsReturnPreservation == true
                if returnDependencyChanged { needsPreservation.insert(caller) }
                if newCarriedEffect == oldCarriedEffect && !returnDependencyChanged && !rebuildingEntryRoles { continue }
                // Promote a pending role refresh too: it may already be in
                // the queue when this callee first exposes a carried clobber
                // or changes an outlined reload's offset.
                if newCarriedEffect != oldCarriedEffect { needsPreservation.insert(caller) }
                guard !queued.contains(caller) else { continue }
                worklist.append(caller)
                queued.insert(caller)
            }
        }
    }
}

/// Which callee-saved registers a body hands back with their entry values.
///
/// Being stored somewhere is not being preserved: a function can spill x19,
/// overwrite it and never reload it. Over the CFG, each general register,
/// vector low 64 bits and 8-byte stack slot hold an abstract value: some register's entry
/// value, an address `entry sp + k`, or unknown. Moves copy values; `add`/`sub`
/// of an immediate move addresses; stores and loads through a known stack
/// address (pre- and post-index included) save and reload them; anything else
/// a register is written with is unknown. A load from entry sp or above that
/// no write since entry can have reached reads the caller's own bytes,
/// `incoming(k)`: what an outlined epilogue reloads. At every exit, a `ret`
/// or a tail branch out, a register holding anything but its own entry value
/// is not preserved. Joins keep only what every path agrees on, and an
/// unfinished fixpoint gives up on every written register.
enum Preservation {
    /// A vector key proves only its low 64 bits, never the upper lane.
    static let calleeSavedKeys = (19...29).map { "x\($0)" } + (8...15).map { "v\($0)" }

    /// MachineDetail's shared keys intentionally cover general registers only.
    /// A vector write also ends what this analysis knows of that register.
    /// Missing access flags cannot prove that an operand was left untouched.
    static func writtenRegisterKeys(in detail: StructuredInsn) -> Set<String> {
        var keys = detail.writtenRegisterKeys
        for info in detail.operands where info.isWritten || info.access == 0 {
            if let register = info.operand.register, register.kind == .vector {
                keys.insert(register.key)
            }
        }
        if writesUnmodeledRegister(detail) {
            keys.formUnion((0..<32).map { "v\($0)" })
        }
        return keys
    }

    private static func writesUnmodeledRegister(_ detail: StructuredInsn) -> Bool {
        detail.operands.contains {
            ($0.isWritten || $0.access == 0) && $0.operand.register?.kind == .other
        }
    }

    enum Value: Hashable {
        case returnAddress
        case entry(String)
        case stack(Int64)
        /// The eight bytes at entry sp + k, as they were at entry.
        case incoming(Int64)
        /// An address inside a dynamic stack allocation that hangs below
        /// entry sp + k: `sub x9, sp, x12; mov sp, x9` with x12 its size.
        /// A store through it reaches no save at or above k plus its own
        /// displacement and extent, the same bound the tracer's
        /// `.frameDynamic` uses.
        case below(Int64)
        /// A word loaded from memory outside the frame, named by its load
        /// instruction, and the steps of rounding it to 16 (`add #0xf`,
        /// `and #~0xf`): enough to match the size `___chkstk_darwin` probed
        /// with the size an allocation moves sp by. Two loads never share a
        /// name, so a reload is never the probed value.
        case size(UInt64)
        case sizePlus15(UInt64)
        case sizeRounded(UInt64)
        case unknown
    }

    /// A per-analysis MUST result, not a log: one unproved reachable exit
    /// invalidates the return-origin proof, including across later visits.
    final class ReturnAddressProof {
        var acceptsExits = true
        var needsPreservedRegisters = false

        func observeExit(_ instruction: Instruction, state: State) {
            let key: String?
            if instruction.controlFlow == .return { key = Preservation.returnRegister(instruction) }
            else { key = "x30" }
            if key.map({ state.value($0) == .returnAddress }) != true { acceptsExits = false }
        }
    }

    static func returnRegister(_ instruction: Instruction) -> String? {
        guard let detail = instruction.detail else { return nil }
        if detail.id == AARCH64_INS_RETAA || detail.id == AARCH64_INS_RETAB {
            return detail.operands.isEmpty ? "x30" : nil
        }
        guard detail.id == AARCH64_INS_RET else { return nil }
        if detail.operands.isEmpty { return "x30" }
        guard detail.operands.count == 1, let register = detail.operands[0].operand.register,
              register.kind == .gpr, register.widthBits == 64 else { return nil }
        return register.key
    }

    static func requiresReturnAddressTrace(_ instructions: [Instruction]) -> Bool {
        instructions.contains { instruction in
            guard let detail = instruction.detail else { return true }
            if instruction.controlFlow == .call { return true }
            if instruction.controlFlow == .return,
               detail.id != AARCH64_INS_RET || returnRegister(instruction) != "x30" { return true }
            return detail.writtenRegisterKeys.contains("x30") || detail.operands.contains {
                ($0.isWritten || $0.access == 0) && $0.operand.register?.key == "x30"
            }
        }
    }

    /// The frame addresses a register may hold: these offsets, or any
    /// address inside a dynamic allocation below `below`.
    typealias FrameReach = FrameRegisterOrigins

    /// Frame offsets `[floor, bound)` an escaped address can reach.
    typealias EscapeRange = FrozenFrameRange

    struct State: Equatable {
        var registerFacts = PreservationFrameRegisterFacts()
        var registers: [String: Value] {
            _read { yield registerFacts.exactValues }
            _modify { yield &registerFacts.exactValues }
        }
        // Each fact covers exactly eight bytes. A store at a different start
        // address can still overwrite part of that saved register.
        var slots: FrameFacts<WordFrameFact<Value>>
        // MAY provenance is independent of the must-value facts above: a
        // join can lose an exact address while retaining a feasible alias.
        var stackAliases: Set<String> {
            _read { yield registerFacts.aliasKeys }
            _modify { yield &registerFacts.aliasKeys }
        }
        var reach = FrozenFrameReach()
        // Compatibility properties forward to the sole durable owner.
        var stackAddressEscaped: Bool {
            get { reach.hasWhole }
            set { reach[.whole] = newValue ? ReachPresence() : nil }
        }
        var escapedRanges: Set<EscapeRange> {
            get { reach.frozenRanges }
            set { reach.frozenRanges = newValue }
        }
        // No write since entry can have reached entry sp or above, so a load
        // there with no slot fact still reads the caller's bytes. Any call,
        // any write of unknown extent and any store reaching that far ends it.
        var incomingIntact = true
        // Whether anything that escaped could address the frame record (the
        // entry x29 and x30 the prologue stores at the frame pointer). An
        // address of a local below the record names that local's object,
        // and no object of this frame overlaps the record; an escape of the
        // frame pointer itself, or of an address not proven below it, does.
        var recordReachable = false
        // The prologue's register save area: the frame offsets where an entry
        // x19–x28 was stored before x29 was set from sp. Exempting it needs a
        // proven frame record, so a function that never sets x29 has none.
        // Like the frame record, it is no object of this frame; a body spill
        // after the prologue may be a word of a local (frame_preserve_alias.s)
        // and is not here.
        var prologueSaves: Set<Int64> = []
        var prologueOpen = true
        // Every byte range the prologue stored, whatever the register: start
        // to width. Bytes of the save area it never stored are padding, where
        // LLVM places small locals (a byte flag at x29 - 0x41, an inout word
        // at x29 - 0x48), and an address there names that local.
        var prologueStores: [Int64: Int] = [:]
        // `___chkstk_darwin`'s proof, as the tracer keeps it (d9bbf74): the
        // size it probed (x9, a `.size` value), the registers a proven
        // allocation `stack - size` (or its 16-rounding) was computed into,
        // and the frame offset k the current sp hangs below once sp moved to
        // one. While sp holds that allocation, the next callee's stack starts
        // below k, so the frame above k survives a call.
        var probedSize: Value?
        var provenAllocations: [String: Int64] = [:]
        var probedBase: Int64?
        // For a frame alias whose exact value a join lost, the frame
        // addresses it may hold: x1 is `sub x1, x29, #0x48` on one path and
        // no frame address on the other, x25 a dynamic allocation on one and
        // no frame address on the other. Absent means any.
        var aliasReach: [String: FrameReach] {
            _read { yield registerFacts.finiteOrigins }
            _modify { yield &registerFacts.finiteOrigins }
        }

        init(
            registers: [String: Value], slots: FrameFacts<WordFrameFact<Value>>,
            stackAliases: Set<String> = ["sp"], stackAddressEscaped: Bool = false,
            escapedRanges: Set<EscapeRange> = [], incomingIntact: Bool = true,
            aliasReach: [String: FrameReach] = [:]
        ) {
            self.slots = slots; self.registers = registers
            self.stackAliases = stackAliases; self.incomingIntact = incomingIntact
            self.aliasReach = aliasReach
            for range in escapedRanges { reach[.range(range)] = ReachPresence() }
            if stackAddressEscaped { reach[.whole] = ReachPresence() }
        }

        mutating func setRegister(_ key: String, to value: Value, mayAliasStack: Bool = false) {
            provenAllocations[key] = nil
            registerFacts.installPreservation(key, value: value, mayAlias: mayAliasStack)
        }

        /// A store of entry `register`'s value at `slot`: a prologue save
        /// while the prologue is open and the register is x19–x28. Once x29
        /// holds a frame address (`add x29, sp, #k`, `mov x29, sp`) the
        /// prologue has ended, whichever instruction set it.
        mutating func notePrologueStore(at slot: Int64, bytes: Int) {
            if case .stack = value("x29") { prologueOpen = false }
            guard prologueOpen else { return }
            prologueStores[slot] = max(prologueStores[slot] ?? 0, bytes)
        }

        mutating func notePrologueSave(_ register: String, at slot: Int64) {
            if case .stack = value("x29") { prologueOpen = false }
            guard prologueOpen, register.hasPrefix("x"), let number = Int(register.dropFirst()),
                  (19 ... 28).contains(number), value(register) == .entry(register)
            else { return }
            prologueSaves.insert(slot)
        }

        func value(_ key: String) -> Value { registerFacts[key] ?? .unknown }

        /// The value of the eight bytes at entry sp + `address`.
        func load(at address: Int64) -> Value {
            if let value = slots[address] { return value }
            return address >= 0 && incomingIntact ? .incoming(address) : .unknown
        }

        /// What a callee's reloads (`CalleeEffect.restores`) hand back, read
        /// from this state at the call or tail branch: the callee's entry sp
        /// is the stack pointer here.
        func reloaded(_ effect: CalleeEffect) -> [String: Value] {
            var values: [String: Value] = [:]
            for (key, offset) in effect.restores {
                guard case .stack(let sp) = value("sp") else {
                    values[key] = .unknown
                    continue
                }
                let (address, overflow) = sp.addingReportingOverflow(offset)
                values[key] = overflow ? .unknown : load(at: address)
            }
            return values
        }

        /// A callee's clobbers and reloads, the reloads already read with
        /// `reloaded` before the call could change memory.
        mutating func apply(_ effect: CalleeEffect, reloaded: [String: Value], clobbersMayAliasStack: Bool) {
            for key in effect.clobbers { setRegister(key, to: .unknown, mayAliasStack: clobbersMayAliasStack) }
            for (key, value) in reloaded { setRegister(key, to: value) }
        }

        func merged(with other: State) -> State {
            var result = State(
                registers: [:],
                slots: slots.intersecting(with: other.slots),
                stackAliases: [],
                incomingIntact: incomingIntact && other.incomingIntact
            )
            result.recordReachable = recordReachable || other.recordReachable
            result.prologueSaves = prologueSaves.intersection(other.prologueSaves)
            result.prologueOpen = prologueOpen && other.prologueOpen
            result.prologueStores = prologueStores.merging(other.prologueStores, uniquingKeysWith: max)
            // A probe and its allocation are one straight-line sequence.
            result.provenAllocations = provenAllocations.filter { other.provenAllocations[$0.key] == $0.value }
            result.probedBase = probedBase == other.probedBase ? probedBase : nil
            result.registerFacts = registerFacts.mergedPreservation(with: other.registerFacts)
            result.reach = reach.union(other.reach)
            return result
        }

        /// The frame addresses `key` may hold here: a known stack address,
        /// a dynamic allocation's, nothing for a register that is no frame
        /// alias, and nil when it may be any.
        func frameReach(_ key: String) -> FrameReach? {
            registerFacts.origins(key)
        }

        /// The frame origins in `keys` reach code this body does not see.
        /// An exact address alone proves no object extent. Dynamic origins
        /// retain the existing below-allocation policy.
        mutating func markEscape<Keys: Sequence>(_ keys: Keys) where Keys.Element == String {
            // A saved entry value can be a field of an escaped local, so it
            // supplies no object boundary for an exact pointer. These starts
            // are consulted only by the legacy dynamic-origin policy.
            let entrySlots = slots.compactMap { offset, value -> Int64? in
                if case .entry = value { return offset }
                return nil
            }.sorted()
            let evidence = DynamicEscapeSaveEvidence(sortedEntryStarts: entrySlots)
            let record = saveAreaFloor()
            let padding = savePadding()
            for (key, _) in registerFacts.selected(keys) {
                // Keep each selected register's transaction separate: an Any
                // input must not erase a different input's bounded ranges.
                let input = registerFacts.escapeOrigins(key)
                switch input {
                case .none: break
                case .any: recordReachable = true
                case .finite(let offsets, let below):
                    // A dynamic allocation lies below sp, so below the record.
                    if let record {
                        if offsets.contains(where: { $0 >= record && !padding($0) }) || below.map({ $0 > record }) == true {
                            recordReachable = true
                        }
                    } else if !offsets.isEmpty || below != nil {
                        recordReachable = true
                    }
                }
                reach.recordEscape(input, against: evidence)
            }
        }

        mutating func invalidateSlotsForUnknownWrite(throughStackAlias: Bool) {
            incomingIntact = false
            if throughStackAlias {
                slots.removeAll()
                return
            }
            // A callee writes only through what escaped to it. When that is
            // only addresses of locals below the frame record, the record
            // keeps its entry values: writing it through a local's address
            // would also break the return the analysis already assumes.
            let record = recordReachable ? [] : frameRecord() + prologueSaveArea()
            defer { for (offset, value) in record { slots[offset] = value } }
            if stackAddressEscaped {
                slots.removeAll()
                return
            }
            // Caller-owned reach is an operation policy, not a durable escape.
            let effect = reach.effect(using: NoFrameQueryEvidence(), arithmetic: .checked, includingCallerOwned: true)
            slots.forget(effect, removing: .value)
        }

        /// The prologue's saves that still hold their entry values, in this
        /// function's own frame. None without a proven frame record, and none
        /// at or above entry sp: that memory is the caller's, and an incoming
        /// pointer may reach it (abi_frame_ownership.s).
        private func prologueSaveArea() -> [(Int64, Value)] {
            guard frameRecordBase() != nil else { return [] }
            return prologueSaves.filter { $0 < 0 }.sorted().compactMap { offset in
                guard case .entry(let register)? = slots[offset] else { return nil }
                return (offset, .entry(register))
            }
        }

        /// The lowest offset of the save area (the prologue's saves and the
        /// frame record), or nil while no frame record is proven.
        func saveAreaFloor() -> Int64? {
            guard let record = frameRecordBase() else { return nil }
            return ([record] + prologueSaves.filter { $0 < 0 }).min()
        }

        /// Whether a frame offset is save-area padding: below the frame record
        /// and inside no byte range the prologue stored. Such a byte is no
        /// save, so an address of it is a local's (the owner's policy: the
        /// saves are no local's object). Every save at or above the floor was
        /// stored by the prologue, which `saveAreaFloor` is made of.
        func savePadding() -> (Int64) -> Bool {
            guard let base = frameRecordBase() else { return { _ in false } }
            let ranges = prologueStores.sorted { $0.key < $1.key }
            return { offset in
                offset < base && !ranges.contains { start, bytes in
                    offset >= start && offset - start < Int64(bytes)
                }
            }
        }

        /// The frame pointer's offset while x29 holds a frame address whose
        /// slot still holds the entry x29: the frame record's base.
        func frameRecordBase() -> Int64? {
            guard case .stack(let fp) = value("x29"), case .entry("x29")? = slots[fp] else { return nil }
            return fp
        }

        /// The frame record's two words with their values, or none.
        private func frameRecord() -> [(Int64, Value)] {
            guard let fp = frameRecordBase() else { return [] }
            var record: [(Int64, Value)] = [(fp, .entry("x29"))]
            let (lr, overflow) = fp.addingReportingOverflow(8)
            if !overflow, let saved = slots[lr] { record.append((lr, saved)) }
            return record
        }

        /// A saved entry value below sp occupies storage the next callee can
        /// reuse. A pointer there can also expose other slots before it is
        /// overwritten; retain that possible reach after losing the value.
        mutating func forgetCalleeStack() {
            let boundary: Int64?
            if case .stack(let top) = value("sp") { boundary = top }
            else if let base = probedBase, case .below(base) = value("sp") { boundary = base }
            else { boundary = nil }
            var exposedFramePointer = false
            slots.forget(.calleeStack(below: boundary), removing: .value) { value in
                switch value {
                case .stack, .below: exposedFramePointer = true
                default: break
                }
            }
            if boundary.map({ $0 > 0 }) ?? true { incomingIntact = false }
            if exposedFramePointer { stackAddressEscaped = true; recordReachable = true }
        }

        mutating func invalidateSlots(at address: Int64, bytes: Int) {
            let (end, overflow) = address.addingReportingOverflow(Int64(bytes))
            guard bytes > 0, !overflow else {
                incomingIntact = false
                slots.removeAll()
                return
            }
            if end > 0 { incomingIntact = false }
            let effect = FrameMemoryEffect(.finite(lower: address, upper: end), arithmetic: .checked)
            slots.forget(effect, removing: .value)
        }
    }

    /// For each exit (a `ret`, or a tail branch out), the callee-saved
    /// registers that hold their entry values there on every path. Nil when
    /// the body is not fully decoded or the fixpoint is capped: nothing is
    /// claimed then. An exit no path from the entry reaches is absent.
    static func entryValuesAtExits(
        blocks: [BasicBlock], entry: UInt64, addresses: Set<UInt64>,
        excluding excludedEdges: Set<CFGEdge> = [],
        callEffect: (Instruction) -> CalleeEffect = { _ in CalleeEffect() },
        exitEffect: (Instruction) -> CalleeEffect = { _ in CalleeEffect() },
        clobbersMayAliasStack: Bool = true
    ) -> [UInt64: Set<String>]? {
        exitValues(
            blocks: blocks, entry: entry, addresses: addresses, excluding: excludedEdges,
            callEffect: callEffect, exitEffect: exitEffect, clobbersMayAliasStack: clobbersMayAliasStack
        )?.mapValues { values in Set(values.filter { $0.value == .entry($0.key) }.keys) }
    }

    /// For each exit, what each callee-saved register holds there on every
    /// path (a register absent is unknown). Nil when the body is not fully
    /// decoded or the fixpoint is capped: nothing is claimed then.
    ///
    /// `callEffect` names registers a call does not hand back despite the
    /// ABI (a callee that may throw redefines x21; an outlined fragment can
    /// write any of them, or reload them from this frame). Its clobbers may
    /// hold a frame address afterwards unless `clobbersMayAliasStack` is
    /// false. `excluding` drops edges whose paths are accounted for elsewhere
    /// (a throw merged into a shared epilogue); exits are judged without
    /// them. `exitEffect` is what a tail branch's target does after this body
    /// exits through it.
    static func exitValues(
        blocks: [BasicBlock], entry: UInt64, addresses: Set<UInt64>,
        excluding excludedEdges: Set<CFGEdge> = [],
        callEffect: (Instruction) -> CalleeEffect = { _ in CalleeEffect() },
        exitEffect: (Instruction) -> CalleeEffect = { _ in CalleeEffect() },
        callInputs: (Instruction) -> Set<String>? = { _ in nil },
        clobbersMayAliasStack: Bool = true,
        onStackMove: ((UInt64, Bool) -> Void)? = nil,
        returnAddressProof: ReturnAddressProof? = nil
    ) -> [UInt64: [String: Value]]? {
        let calleeSaved = calleeSavedKeys
        var initial = State(registers: ["sp": .stack(0)], slots: [:])
        for key in calleeSaved { initial.registers[key] = .entry(key) }
        if returnAddressProof != nil { initial.registers["x30"] = .returnAddress }
        let blockAt = Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        var inState: [UInt64: State] = [entry: initial]
        // States only shrink, so the last visit of an exit is the smallest;
        // intersecting every visit yields it without tracking which was last.
        var exits: [UInt64: [String: Value]] = [:]
        var worklist = [entry]
        var visits = 0
        while let start = worklist.popLast() {
            visits += 1
            guard visits <= 64 * max(blocks.count, 1) else {
                Probe.record(.summaryCap, at: entry, ["pass": .label("preservation")])
                returnAddressProof?.acceptsExits = false
                return nil
            }
            guard let block = blockAt[start], var state = inState[start] else {
                returnAddressProof?.acceptsExits = false
                return nil
            }
            for insn in block.instructions {
                guard let detail = insn.detail else {
                    returnAddressProof?.acceptsExits = false
                    return nil
                }
                let internalBranch = insn.branchTarget.map(addresses.contains) == true
                let isExit = insn.controlFlow == .return
                    || ((insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch)
                        && !internalBranch && block.switchCases == nil)
                if isExit {
                    returnAddressProof?.observeExit(insn, state: state)
                    var exitState = state
                    let effect = exitEffect(insn)
                    exitState.apply(
                        effect, reloaded: exitState.reloaded(effect), clobbersMayAliasStack: clobbersMayAliasStack)
                    var values: [String: Value] = [:]
                    for key in calleeSaved where exitState.value(key) != .unknown { values[key] = exitState.value(key) }
                    exits[insn.address] = exits[insn.address].map { $0.filter { values[$0.key] == $0.value } } ?? values
                    continue
                }
                if insn.controlFlow == .call {
                    var effect = callEffect(insn)
                    if let proof = returnAddressProof {
                        for key in calleeSaved where state.value(key) == .returnAddress {
                            proof.needsPreservedRegisters = true
                            if effect.entryValueClobbers?.contains(key) == true, effect.restores[key] == nil {
                                effect.clobbers.insert(key)
                            }
                        }
                    }
                    applyCall(
                        effect, inputs: callInputs(insn), to: &state,
                        clobbersMayAliasStack: clobbersMayAliasStack)
                    continue
                }
                let spBefore = state.value("sp")
                apply(detail, site: insn.address, to: &state)
                // A move whose value stays `below(k)` is a move too: the second
                // allocation of a chain hangs below the same base as the first
                // (a move of sp from a register, in a GoodLinks function).
                if let onStackMove, state.value("sp") != spBefore || detail.writtenRegisterKeys.contains("sp") {
                    var proven = false
                    if let base = state.probedBase, case .below(base) = state.value("sp") { proven = true }
                    onStackMove(insn.address, proven)
                }
            }
            for successor in block.successors where addresses.contains(successor) {
                if let end = block.instructions.last?.address,
                   excludedEdges.contains(CFGEdge(from: end, to: successor)) { continue }
                let merged = inState[successor].map { $0.merged(with: state) } ?? state
                if merged != inState[successor] {
                    inState[successor] = merged
                    worklist.append(successor)
                }
            }
        }
        return exits
    }

    /// What a call does to the state: `effect` is the callee's, and
    /// `callInputs` the registers it can take an input in (nil when it may
    /// take any).
    @discardableResult
    static func applyCall(
        _ effect: CalleeEffect, inputs callInputs: Set<String>?, to state: inout State, clobbersMayAliasStack: Bool
    ) -> CalleeMemoryEffect.FramePlan? {
        if effect.isStackProbe {
            // It reads x9 and writes the 16 bytes below sp, nothing else.
            if case .size? = Optional(state.value("x9")) { state.probedSize = state.value("x9") }
            else if case .sizeRounded = state.value("x9") { state.probedSize = state.value("x9") }
            else { state.probedSize = nil }
            if case .stack(let top) = state.value("sp") {
                state.invalidateSlots(at: top &- 16, bytes: 16)
            } else if let base = state.probedBase, case .below(base) = state.value("sp") {
                state.slots.forget(.calleeStack(below: base), removing: .value)
            } else {
                state.forgetCalleeStack()
            }
            let probed = state.probedSize
            for key in ["x9", "x16", "x17", "x30"] { state.setRegister(key, to: .unknown) }
            state.probedSize = probed
            return nil
        }
        state.probedSize = nil
        // The callee reads its reloads before it can write anything.
        let reloaded = state.reloaded(effect)
        let memory = effect.memoryEffect.framePlan { register in
            if case .stack(let offset) = state.value(register.key) { return offset }
            return nil
        }
        // A callee may mutate any save whose address it can
        // reach. sp/x29 alone are ordinary frame bookkeeping;
        // any other frame alias can be an outgoing argument,
        // including an outlined fragment's nonstandard input.
        // A callee that keeps the calling convention (`callInputs`)
        // takes inputs only in the argument registers, x8, and
        // Swift's x20 and x21; x22 is an async context, never a
        // stack address. A frame alias parked in another
        // callee-saved register, the sp a dynamic allocation
        // restores (`mov x22, sp; …; bl String.init; mov sp,
        // x22`), is no argument to it. An outlined fragment may
        // take any register, so a call to an unknown in-image
        // target escapes every alias.
        // Borrowed Set views feed lazy selection; no compatibility Set copy.
        let inputs = state.registerFacts.aliasKeys.lazy.filter { key in
            callInputs.map { $0.contains(key) } ?? (key != "sp" && key != "x29")
        }
        if effect.readsFramePointer && state.stackAliases.contains("x29") {
            state.stackAddressEscaped = true
            state.recordReachable = true
        }
        state.markEscape(inputs)
        if let memory {
            state.markEscape(memory.inputs.map(\.key))
            for store in memory.stores { state.invalidateSlots(at: store.start, bytes: Int(store.bytes)) }
        } else {
            state.forgetCalleeStack()
            state.invalidateSlotsForUnknownWrite(throughStackAlias: false)
        }
        // The callee keeps the ABI: x19–x29, sp and the low 64 bits of v8–v15 survive it.
        for index in 0...18 { state.setRegister("x\(index)", to: .unknown) }
        state.setRegister("x30", to: .unknown)
        for index in Array(0...7) + Array(16...31) { state.setRegister("v\(index)", to: .unknown) }
        state.apply(effect, reloaded: reloaded, clobbersMayAliasStack: clobbersMayAliasStack)
        return memory
    }

    /// The registers an unknown ABI-conforming callee may consume: general
    /// and vector arguments, x8, and Swift's x20 and x21. A double can carry
    /// pointer bits in its low word, and a short-vector parameter above that
    /// too. A known integer-only arity stays the precise path.
    static let abiCallInputs: Set<String> = Set((0...8).map { "x\($0)" } + (0...7).map { "v\($0)" } + ["x20", "x21"])

    /// The memory operand's address and the base's value after writeback.
    private static func access(_ detail: StructuredInsn, in state: State) -> (address: Int64?, base: String?, after: Value?) {
        guard let memory = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base?, let index, let displacement) = memory.operand, index == nil,
              case .stack(let k) = state.value(base.key)
        else { return (nil, nil, nil) }
        guard let plan = FrameCoordinatePlanner.exactAccess(
            .point(k), displacement: displacement, postIndex: detail.postIndex,
            writeback: detail.writeback, trailingImmediate: detail.operands.last?.operand.immediateValue)
        else { return (nil, nil, nil) }
        let after: Value? = if case .point(let shifted)? = plan.after { .stack(shifted) } else { nil }
        return (plan.start, base.key, after)
    }

    /// An access through an address inside a dynamic allocation below k
    /// (`Value.below`), with no index register: the highest offset it can
    /// start at, k plus a nonnegative displacement, and the base's value
    /// after writeback.
    private static func dynamicAccess(_ detail: StructuredInsn, in state: State) -> (limit: Int64, base: String, after: Value?)? {
        guard let memory = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base?, let index, let displacement) = memory.operand, index == nil,
              case .below(let k) = state.value(base.key)
        else { return nil }
        guard let plan = FrameCoordinatePlanner.belowAccess(
            .below(k), displacement: displacement, postIndex: detail.postIndex,
            writeback: detail.writeback, trailingImmediate: detail.operands.last?.operand.immediateValue)
        else { return nil }
        let after: Value? = if case .below(let shifted)? = plan.after { .below(shifted) } else { nil }
        return (plan.start, base.key, after)
    }

    /// `dynamicAccess` for a writeback through sp while it holds a dynamic
    /// allocation, nil for any other access.
    private static func spWriteback(_ detail: StructuredInsn, in state: State) -> (limit: Int64, base: String, after: Value?)? {
        guard detail.writeback || detail.postIndex, memoryBase(of: detail)?.kind == .stackPointer else { return nil }
        return dynamicAccess(detail, in: state)
    }

    /// The transfer, then the stack-probe bookkeeping around it: size
    /// values named by their load (`site`), the proven allocation a
    /// `sub xD, xS, size` computes, and the base sp hangs below once it moves
    /// to one.
    private static func apply(_ detail: StructuredInsn, site: UInt64, to state: inout State) {
        let operands = detail.operands
        func register(_ index: Int) -> PhysReg? {
            operands.indices.contains(index) ? operands[index].operand.register : nil
        }
        let spBefore = state.value("sp")
        // A proven allocation: `sub xD, xS, xN` with xS sp's exact frame
        // offset k (or the allocation sp already hangs below k at) and xN the
        // probed size or its 16-rounding.
        var provenBase: Int64?
        if detail.id == AARCH64_INS_SUB, operands.count == 3, let source = register(1), let size = register(2),
           source.widthBits == 64, operands[2].shift.1 == 0, let probed = state.probedSize {
            let sizeValue = state.value(size.key)
            let matches: Bool = switch (probed, sizeValue) {
            case (.size(let a), .size(let b)), (.size(let a), .sizeRounded(let b)), (.sizeRounded(let a), .sizeRounded(let b)): a == b
            default: false
            }
            if matches {
                switch state.value(source.key) {
                case .stack(let k): provenBase = k
                case .below(let k) where k == state.probedBase && state.value(source.key) == state.value("sp"): provenBase = k
                default: break
                }
            }
        }
        // `mov sp, xN` (an `add sp, xN, #0`) from a proven allocation.
        var spSource: String?
        if let destination = register(0), destination.kind == .stackPointer, let source = register(1),
           source.kind == .gpr, operands.count == 2 || (operands.count == 3 && operands[2].shiftedImmediate == 0) {
            spSource = source.key
        }
        let sourceBase = spSource.flatMap { state.provenAllocations[$0] }
        // A word loaded from outside the frame, before the transfer reads it.
        let loadsOutsideFrame = detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR
            ? (register(0).map { $0.kind == .gpr && $0.widthBits == 64 } ?? false)
                && access(detail, in: state).address == nil && !detail.writeback && !detail.postIndex
            : false
        let addSource = detail.id == AARCH64_INS_ADD ? register(1).map { state.value($0.key) } : nil
        let andSource = detail.id == AARCH64_INS_AND ? register(1).map { state.value($0.key) } : nil
        applyTransfer(detail, to: &state)
        if let destination = register(0), state.value(destination.key) == .unknown {
            if loadsOutsideFrame {
                state.setRegister(destination.key, to: .size(site))
            } else if case .size(let s)? = addSource, operands.count == 3, operands[2].shiftedImmediate == 15 {
                state.setRegister(destination.key, to: .sizePlus15(s))
            } else if case .sizePlus15(let s)? = andSource, operands.count == 3,
                      operands[2].operand.immediateValue.map({ UInt64(bitPattern: $0) == ~UInt64(15) }) == true {
                state.setRegister(destination.key, to: .sizeRounded(s))
            }
        }
        if let base = provenBase, let destination = register(0) { state.provenAllocations[destination.key] = base }
        if state.value("sp") != spBefore {
            // sp moved from itself (the pop of outgoing stack arguments,
            // `add sp, sp, #0x10`, or a writeback through sp) keeps its
            // proof: the transfer bounded the new sp from the probed one. An
            // sp taken from another register's allocation proves nothing.
            let fromItself = (detail.writeback || detail.postIndex) && Self.memoryBase(of: detail)?.kind == .stackPointer
                || ((detail.id == AARCH64_INS_ADD || detail.id == AARCH64_INS_SUB)
                    && operands.count == 3 && register(1)?.kind == .stackPointer)
            var shifted: Int64?
            if fromItself, let base = state.probedBase, case .below(base) = spBefore,
               case .below(let k) = state.value("sp") { shifted = k }
            state.probedBase = sourceBase ?? (register(0)?.kind == .stackPointer ? provenBase : nil) ?? shifted
        }
    }

    private static func applyTransfer(_ detail: StructuredInsn, to state: inout State) {
        // SVE z registers overlap v registers, and other unmodeled register
        // groups may overlap several. Invalidate before modeled load/copy
        // paths can return, retaining possible aliases already in the bank.
        if writesUnmodeledRegister(detail) {
            let mayAliasStack = state.stackAliases.contains { $0.hasPrefix("v") }
                || !detail.readRegisterKeys.isDisjoint(with: state.stackAliases)
            for number in 0..<32 {
                state.setRegister("v\(number)", to: .unknown, mayAliasStack: mayAliasStack)
            }
        }
        let operands = detail.operands
        let hasStackBase = operands.contains { info in
            guard case .memory(let base?, _, _) = info.operand else { return false }
            return state.stackAliases.contains(base.key)
        }
        // A writeback through a base that is no known stack address still
        // moves that base. An sp inside a dynamic allocation (a push of
        // outgoing stack arguments) moves within it, as the store and load
        // paths below record. Another register walking a buffer by
        // writeback would raise its bound on every loop iteration, so it
        // stays unknown.
        if detail.writeback, access(detail, in: state).address == nil, spWriteback(detail, in: state) == nil,
           let memory = operands.first(where: { $0.operand.isMemory }),
           case .memory(let base?, _, _) = memory.operand {
            state.setRegister(base.key, to: .unknown, mayAliasStack: state.stackAliases.contains(base.key))
        }
        func register(_ index: Int) -> PhysReg? {
            index < operands.count ? operands[index].operand.register : nil
        }
        switch detail.id {
        case AARCH64_INS_MOV, AARCH64_INS_FMOV:
            // INS aliases MOV. A proven upper-half insertion does not touch
            // the low word's value, but it may add a frame address to the
            // register's independent may-alias facts.
            if operands.count == 2, let destination = register(0),
               destination.kind == .vector, destination.widthBits == 128,
               let index = operands[0].vectorIndex {
                let bits: Int
                switch operands[0].vectorArrangement {
                case AARCH64LAYOUT_VL_B: bits = 8
                case AARCH64LAYOUT_VL_H: bits = 16
                case AARCH64LAYOUT_VL_S: bits = 32
                case AARCH64LAYOUT_VL_D: bits = 64
                default: bits = 0
                }
                if bits > 0, index >= 64 / bits, index < 128 / bits {
                    if let source = register(1), state.stackAliases.contains(source.key) {
                        // One low-word value cannot bound two different lane
                        // pointers. Lose an exact low pointer rather than
                        // hide what the new upper pointer may reach.
                        switch state.value(destination.key) {
                        case .stack, .below:
                            state.setRegister(destination.key, to: .unknown, mayAliasStack: true)
                        default:
                            state.stackAliases.insert(destination.key)
                            state.aliasReach[destination.key] = nil
                        }
                    }
                    return
                }
            }
            // Full-width bit copies keep the low lane. A lane insert or a
            // narrow scalar move does not prove all 64 bits were copied.
            if let destination = register(0), let source = register(1),
               operands.allSatisfy({ $0.vectorIndex == nil }),
               (destination.widthBits == 64 && source.widthBits == 64
                || destination.kind == .vector && source.kind == .vector
                   && destination.widthBits == 128 && source.widthBits == 128) {
                state.registerFacts.copyPreservation(from: source.key, to: destination.key)
                return
            }
        case AARCH64_INS_ADD, AARCH64_INS_SUB:
            if let destination = register(0), let source = register(1), destination.widthBits == 64,
               operands.count == 3, let immediate = operands[2].shiftedImmediate,
               case .stack(let k) = state.value(source.key) {
                state.setRegister(destination.key, to: .stack(FrameCoordinatePlanner.shiftedPoint(k, by: immediate, subtracting: detail.id == AARCH64_INS_SUB)))
                return
            }
            // Within a dynamic allocation: a constant moves the bound by
            // as much at most.
            if let destination = register(0), let source = register(1), destination.widthBits == 64,
               operands.count == 3, let immediate = operands[2].shiftedImmediate,
               case .below(let k) = state.value(source.key) {
                let up = detail.id == AARCH64_INS_ADD ? max(immediate, 0) : 0
                state.setRegister(destination.key, to: .below(FrameCoordinatePlanner.shiftedPoint(k, by: up, subtracting: false)))
                return
            }
            // An address inside a dynamic allocation plus an offset in a
            // register stays inside it: `add x1, x27, x24` with x24 a field
            // offset read from metadata projects a field of the value the
            // buffer holds (the tracer's `allocationBase` reads the same).
            if detail.id == AARCH64_INS_ADD, let destination = register(0), destination.widthBits == 64,
               operands.count == 3, let lhs = register(1), let rhs = register(2) {
                let pair: (PhysReg, PhysReg)? = switch (state.value(lhs.key), state.value(rhs.key)) {
                case (.below, _): (lhs, rhs)
                case (_, .below): (rhs, lhs)
                default: nil
                }
                if let (base, offset) = pair, !state.stackAliases.contains(offset.key),
                   case .below(let k) = state.value(base.key) {
                    state.setRegister(destination.key, to: .below(k))
                    return
                }
            }
            // A stack address less a size in a register: the allocation
            // `sub x9, x9, x12` makes, below that address.
            if detail.id == AARCH64_INS_SUB, let destination = register(0), let source = register(1),
               destination.widthBits == 64, operands.count == 3, let size = register(2),
               operands[2].shift.1 == 0, !state.stackAliases.contains(size.key) {
                switch state.value(source.key) {
                case .stack(let k), .below(let k):
                    state.setRegister(destination.key, to: .below(k))
                    return
                default:
                    break
                }
            }
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STNP,
             AARCH64_INS_STRB, AARCH64_INS_STURB, AARCH64_INS_STRH, AARCH64_INS_STURH:
            let (address, base, after) = access(detail, in: state)
            let count = detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP ? 2 : 1
            // Even a pointer stored before a later save can expose that
            // future save. Do not tie escape lifetime to existing slot facts.
            for offset in 0..<count {
                if let source = register(offset), state.stackAliases.contains(source.key) {
                    state.markEscape([source.key])
                }
            }
            if let address {
                for offset in 0..<count {
                    guard let source = register(offset) else { continue }
                    let bytes: Int
                    switch detail.id {
                    case AARCH64_INS_STRB, AARCH64_INS_STURB: bytes = 1
                    case AARCH64_INS_STRH, AARCH64_INS_STURH: bytes = 2
                    default: bytes = source.widthBits / 8
                    }
                    let slot = address &+ Int64(offset * bytes)
                    state.invalidateSlots(at: slot, bytes: bytes)
                    state.notePrologueStore(at: slot, bytes: bytes)
                    // A GPR word or a vector's low 64 bits can save an entry
                    // value. A Q store invalidated all 16 bytes first; its
                    // upper word is not part of the low-lane proof.
                    if (bytes == 8 && source.kind == .gpr)
                        || (bytes >= 8 && source.kind == .vector) {
                        state.slots[slot] = state.value(source.key)
                        state.notePrologueSave(source.key, at: slot)
                    }
                }
            } else if let (limit, base, after) = dynamicAccess(detail, in: state) {
                // Inside a dynamic allocation below k: nothing at or above
                // k plus the access's own reach.
                let bytes = Int64(count * ((register(0)?.widthBits ?? 64) / 8))
                let (end, overflow) = limit.addingReportingOverflow(bytes)
                if overflow {
                    state.invalidateSlotsForUnknownWrite(throughStackAlias: true)
                } else {
                    if end > 0 { state.incomingIntact = false }
                    state.slots.forget(FrameMemoryEffect(.startsBelow(end), arithmetic: .checked), removing: .value)
                }
                if let after { state.setRegister(base, to: after) }
                return
            } else {
                state.invalidateSlotsForUnknownWrite(throughStackAlias: hasStackBase)
            }
            if let base, let after { state.setRegister(base, to: after) }
            return
        case AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP:
            let (address, base, after) = access(detail, in: state)
            let dynamic = address == nil ? spWriteback(detail, in: state) : nil
            let count = detail.id == AARCH64_INS_LDP ? 2 : 1
            for offset in 0..<count {
                guard let destination = register(offset) else { continue }
                let bytes = destination.widthBits / 8
                if let address, bytes == 8 || (destination.kind == .vector && bytes == 16) {
                    state.setRegister(destination.key, to: state.load(at: address &+ Int64(offset * bytes)))
                } else {
                    state.setRegister(destination.key, to: .unknown)
                }
            }
            if let base, let after { state.setRegister(base, to: after) }
            else if let dynamic, let after = dynamic.after { state.setRegister(dynamic.base, to: after) }
            return
        default:
            break
        }
        // An unsupported memory write (or missing memory access flags) has no
        // proven extent. Forget the saves when its base points into the frame.
        // Flags are used only to decline; supported stores use actual widths.
        if operands.contains(where: { $0.operand.isMemory && ($0.isWritten || $0.access == 0) }) {
            state.invalidateSlotsForUnknownWrite(throughStackAlias: hasStackBase)
        }
        // An unmodelled transform of a frame address loses its exact offset,
        // not its ability to alias the frame. Keep that MAY fact at joins too.
        let readsStackAlias = state.registerFacts.containsSelected(detail.readRegisterKeys) { key, _ in
                state.registerFacts.mayAlias(key)
            } || operands.contains { info in
                guard let reg = info.operand.register else { return false }
                return (info.isRead || info.access == 0) && state.stackAliases.contains(reg.key)
            }
        if operands.contains(where: { $0.operand.isMemory && ($0.isWritten || $0.access == 0) }), readsStackAlias {
            state.stackAddressEscaped = true
            state.recordReachable = true
        }
        // A load of fewer than eight bytes reads data, not an address: the
        // frame base it was read through gives its destination no frame
        // alias (`ldrb w15, [x29, #0x58]; strb w15, [sp, #0x130]` is a Bool
        // argument copied, no escape). Only a writeback base stays an alias.
        let narrowLoad = Self.narrowLoads.contains(detail.id)
        let writebackBase: String? = narrowLoad && (detail.writeback || detail.postIndex)
            ? operands.lazy.compactMap { info -> String? in
                if case .memory(let base?, _, _) = info.operand { return base.key }
                return nil
            }.first
            : nil
        for key in writtenRegisterKeys(in: detail) {
            // The unmodeled overlapping bank was already invalidated above,
            // including aliases that an SVE register spelling cannot name.
            if writesUnmodeledRegister(detail) && key.hasPrefix("v") { continue }
            let mayAlias = readsStackAlias && (!narrowLoad || key == writebackBase)
            state.setRegister(key, to: .unknown, mayAliasStack: mayAlias)
        }
    }

    /// The base register of an instruction's memory operand.
    private static func memoryBase(of detail: StructuredInsn) -> PhysReg? {
        for info in detail.operands {
            if case .memory(let base?, _, _) = info.operand { return base }
        }
        return nil
    }

    /// Loads of one, two or four bytes, zero- or sign-extended.
    private static let narrowLoads: Set<aarch64_insn> = [
        AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_LDRH, AARCH64_INS_LDURH,
        AARCH64_INS_LDRSB, AARCH64_INS_LDURSB, AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
        AARCH64_INS_LDRSW, AARCH64_INS_LDURSW,
    ]
}

/// Where the x20 a body was called with may live, and whether the body reads
/// it: `CalleeRegisterSummary.readsSelfRegister`.
///
/// A forward may-analysis over the CFG. The incoming x20 starts in x20 and
/// moves with the body: a 64-bit `mov` copies it to another register, an
/// eight-byte store to a known frame address spills it to that slot, and an
/// eight-byte load from such a slot (the epilogue's restore, or -Onone's
/// `str x20, [sp, #8]; ldr x20, [sp, #8]`) brings it back. Frame addresses
/// come from `Preservation`'s state, run alongside, so sp adjustments,
/// pre- and post-index writeback and x29-based addresses all resolve to
/// offsets from entry sp. Joins keep a register or slot that holds it on
/// any path.
///
/// Anything else that touches a register or slot holding it reads it: an
/// arithmetic use, a memory base or index, a narrow copy, a store to an
/// address that is not a known frame slot, a load overlapping such a slot
/// at another width, a call that takes one of those registers as an
/// input, or a `ret` with it in a result register. A load the body cannot place reads it when its address may reach
/// a slot holding it; so does a call while an escaped frame address may
/// reach one. A call to an in-image function with x20 still holding it reads
/// it only if that function does (`forwardedAt`, resolved by
/// `closeOverReads`).
extension Preservation {
    struct SelfRegisterFlow: Equatable {
        /// The body may read its incoming x20.
        var reads = false
        /// The in-image calls and tail branches, by address, where x20 may
        /// still hold it.
        var forwardedAt: Set<UInt64> = []
        /// Positive evidence is separate from the MAY flow above.
        var provenReads: UInt32 = 0
        var pendingProvenReads: [CalleeRegisterSummary.EntryRegisterForward] = []
        var needsEntryPreservation = false
    }

    /// The registers a function returns its result in.
    private static let resultKeys: Set<String> = Set((0...7).map { "x\($0)" })

    private struct SelfState: Equatable {
        var frame: State
        /// Incoming argument values still present on EVERY path here. This
        /// positive mask is separate from the summary's conservative reads.
        var untouchedArguments: UInt32 = 0xff
        /// Registers that may hold the incoming x20.
        var registers: Set<String> = ["x20"]
        /// Eight-byte frame slots (offsets from entry sp) that may hold it.
        var slots = MayFrameSlots()

        func merged(with other: SelfState) -> SelfState {
            SelfState(
                frame: frame.merged(with: other.frame),
                untouchedArguments: untouchedArguments & other.untouchedArguments,
                registers: registers.union(other.registers),
                slots: slots.mayUnion(with: other.slots))
        }

        /// A slot holding it overlaps `[address, address + bytes)`.
        func overlaps(_ address: Int64, bytes: Int64) -> Bool {
            slots.containsValue(affectedBy: .legacySelfRead(start: address, bytes: bytes))
        }

        /// An escaped frame address may reach a slot holding it.
        var escapeReachesSlot: Bool {
            guard !slots.isEmpty else { return false }
            if frame.reach.hasWhole { return true }
            let effect = frame.reach.effect(using: NoFrameQueryEvidence(), arithmetic: .wrapping)
            return slots.containsValue(affectedBy: effect)
        }
    }

    /// Nil when the body is not fully decoded or the fixpoint is capped:
    /// nothing is claimed then.
    ///
    /// `callInputs` gives the registers a call or tail branch can take an
    /// input in, nil when it may take any. `forwards` marks those to an
    /// in-image function of unknown arity: x20 there is judged by the
    /// target's own summary, and the call goes into `forwardedAt` instead.
    static func selfRegisterFlow(
        blocks: [BasicBlock], entry: UInt64, addresses: Set<UInt64>,
        callEffect: (Instruction) -> CalleeEffect,
        callInputs: (Instruction) -> Set<String>?,
        forwards: (Instruction) -> Bool
    ) -> SelfRegisterFlow? {
        var frame = State(registers: ["sp": .stack(0)], slots: [:])
        for index in 19...29 { frame.registers["x\(index)"] = .entry("x\(index)") }
        let blockAt = Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        var inState: [UInt64: SelfState] = [entry: SelfState(frame: frame)]
        var flow = SelfRegisterFlow()
        // A MUST origin can disappear when a second predecessor arrives.
        // Replace each block's proof on revisits; do not OR transient proofs
        // into the final result before the dataflow reaches its fixpoint.
        var blockReads: [UInt64: UInt32] = [:]
        var blockForwards: [UInt64: [CalleeRegisterSummary.EntryRegisterForward]] = [:]
        var worklist = [entry]
        var visits = 0
        while let start = worklist.popLast() {
            visits += 1
            guard visits <= 64 * max(blocks.count, 1) else {
                Probe.record(.summaryCap, at: entry, ["pass": .label("self-register")])
                return nil
            }
            guard let block = blockAt[start], var state = inState[start] else { return nil }
            var provenReads: UInt32 = 0
            var pendingProvenReads: [CalleeRegisterSummary.EntryRegisterForward] = []
            for insn in block.instructions {
                guard let detail = insn.detail else { return nil }
                provenReads |= explicitArgumentReads(detail, untouched: state.untouchedArguments)
                let internalBranch = insn.branchTarget.map(addresses.contains) == true
                let isTailBranch = (insn.controlFlow == .branch || insn.controlFlow == .conditionalBranch)
                    && !internalBranch && block.switchCases == nil
                if insn.controlFlow == .call || isTailBranch {
                    // An indirect target register is read as a value.
                    for key in detail.readRegisterKeys { provenReads |= entryBit(state.frame.value(key)) }
                    if !state.registers.isDisjoint(with: detail.readRegisterKeys) { flow.reads = true }
                    if forwards(insn) {
                        if let target = insn.branchTarget {
                            let call = CalleeRegisterSummary.EntryRegisterForward(target: target, values: state.frame.registers)
                            if !call.isEmpty { pendingProvenReads.append(call) }
                        }
                        if state.registers.contains("x20") { flow.forwardedAt.insert(insn.address) }
                        // An in-image function may be an outlined fragment,
                        // which takes an input in any register.
                        if !state.registers.subtracting(["x20"]).isEmpty { flow.reads = true }
                    } else if let inputs = callInputs(insn) {
                        if !state.registers.isDisjoint(with: inputs) { flow.reads = true }
                    } else if !state.registers.isEmpty {
                        flow.reads = true
                    }
                    if isTailBranch { continue }
                    let effect = callEffect(insn)
                    let entryClobbers: Set<String>
                    if forwards(insn) {
                        if let clobbers = effect.entryValueClobbers { entryClobbers = clobbers }
                        else {
                            // Missing in-image bodies may be outlined fragments.
                            // Until their direct preservation is known, they
                            // cannot carry a MUST incoming register value.
                            entryClobbers = Set(calleeSavedKeys)
                            flow.needsEntryPreservation = true
                        }
                    } else { entryClobbers = [] }
                    let spBefore = state.frame.value("sp")
                    let memory = applyCall(effect, inputs: callInputs(insn), to: &state.frame, clobbersMayAliasStack: true)
                    // A failed entry-value proof does not invent a new frame
                    // alias. Retain the existing MAY origins while dropping
                    // exact values; known outlined reloads were applied above.
                    for key in entryClobbers where effect.restores[key] == nil {
                        let mayAlias = state.frame.stackAliases.contains(key)
                        state.frame.setRegister(key, to: .unknown, mayAliasStack: mayAlias)
                    }
                    state.untouchedArguments = 0
                    if let memory {
                        // Literal stores read no old memory. A whole word
                        // replaces self there; partial writes retain MAY bits.
                        for store in memory.stores where store.bytes == 8 { state.slots.remove(store.start) }
                    } else if state.escapeReachesSlot { flow.reads = true }
                    for index in 0...18 { state.registers.remove("x\(index)") }
                    state.registers.remove("x30")
                    // A register the callee reloads from this frame holds
                    // what that slot holds. A clobbered one may still hold
                    // the value it had, so it keeps its membership.
                    for (key, offset) in effect.restores.sorted(by: { $0.key < $1.key }) {
                        var address: Int64?
                        if case .stack(let sp) = spBefore {
                            let (sum, overflow) = sp.addingReportingOverflow(offset)
                            address = overflow ? nil : sum
                        }
                        if let address, !state.overlaps(address, bytes: 8) {
                            state.registers.remove(key)
                        } else if address != nil || !state.slots.isEmpty {
                            state.registers.insert(key)
                        }
                    }
                    continue
                }
                if insn.controlFlow == .return {
                    // Returned: `mov x0, x20; …; ret` is an initializer
                    // handing back the self it was given.
                    if !state.registers.isDisjoint(with: resultKeys) { flow.reads = true }
                    for key in resultKeys { provenReads |= entryBit(state.frame.value(key)) }
                    for key in detail.readRegisterKeys { provenReads |= entryBit(state.frame.value(key)) }
                    continue
                }
                provenReads |= explicitEntryReads(detail, in: state.frame)
                if transfer(detail, to: &state) { flow.reads = true }
                apply(detail, site: insn.address, to: &state.frame)
                for info in detail.operands {
                    guard let register = info.operand.register, register.kind == .gpr else { continue }
                    if (info.isWritten || info.access == 0), register.number < 8 {
                        state.untouchedArguments &= ~(1 << register.number)
                    }
                    if info.access == 0 {
                        // Missing access flags cannot prove an old register
                        // survived an otherwise unmodelled instruction.
                        let mayAlias = state.frame.stackAliases.contains(register.key)
                        state.frame.setRegister(register.key, to: .unknown, mayAliasStack: mayAlias)
                    }
                }
            }
            blockReads[start] = provenReads
            blockForwards[start] = pendingProvenReads
            for successor in block.successors where addresses.contains(successor) {
                let merged = inState[successor].map { $0.merged(with: state) } ?? state
                if merged != inState[successor] {
                    inState[successor] = merged
                    worklist.append(successor)
                }
            }
        }
        for start in blockReads.keys.sorted() {
            flow.provenReads |= blockReads[start] ?? 0
            flow.pendingProvenReads.append(contentsOf: blockForwards[start] ?? [])
        }
        return flow
    }

    private static func explicitArgumentReads(_ detail: StructuredInsn, untouched: UInt32) -> UInt32 {
        var reads: UInt32 = 0
        func consume(_ register: PhysReg) {
            if register.kind == .gpr, register.number < 8 { reads |= untouched & (1 << register.number) }
        }
        for info in detail.operands {
            switch info.operand {
            case .register(let register) where info.isRead: consume(register)
            case .memory(let base, let index, _):
                if let base { consume(base) }
                if let index { consume(index) }
            default: break
            }
        }
        return reads
    }

    private static func entryBit(_ value: Value) -> UInt32 {
        guard case .entry(let key) = value, key.first == "x",
              let index = Int(key.dropFirst()), (19...29).contains(index) else { return 0 }
        return 1 << index
    }

    /// Full-word moves and exact frame spills transport an entry value;
    /// they do not prove it is an input. Only explicit GPR consumption at a
    /// known origin counts. Possible slot overlap and unknown calls never do.
    private static func explicitEntryReads(_ detail: StructuredInsn, in frame: State) -> UInt32 {
        let operands = detail.operands
        func register(_ index: Int) -> PhysReg? {
            index < operands.count ? operands[index].operand.register : nil
        }
        if detail.id == AARCH64_INS_MOV || detail.id == AARCH64_INS_FMOV,
           operands.count == 2, operands.allSatisfy({ $0.vectorIndex == nil }),
           let destination = register(0), let source = register(1),
           destination.widthBits == 64, source.widthBits == 64 { return 0 }

        var spill0: String?
        var spill1: String?
        switch detail.id {
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STNP:
            if access(detail, in: frame).address != nil {
                if let source = register(0), source.kind == .gpr, source.widthBits == 64 { spill0 = source.key }
                if detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP,
                   let source = register(1), source.kind == .gpr, source.widthBits == 64 { spill1 = source.key }
            }
        default: break
        }
        var reads: UInt32 = 0
        func consume(_ key: String) {
            guard key != spill0 && key != spill1 else { return }
            reads |= entryBit(frame.value(key))
        }
        for info in operands {
            switch info.operand {
            case .register(let register) where register.kind == .gpr && info.isRead:
                consume(register.key)
            case .memory(let base, let index, _):
                if let base { consume(base.key) }
                if let index { consume(index.key) }
            default: break
            }
        }
        for key in detail.readRegisterKeys { consume(key) }
        return reads
    }

    /// Moves the incoming x20 through one instruction that is no call or
    /// exit, with `state.frame` as it was before it. True when the
    /// instruction reads it.
    private static func transfer(_ detail: StructuredInsn, to state: inout SelfState) -> Bool {
        let operands = detail.operands
        func register(_ index: Int) -> PhysReg? {
            index < operands.count ? operands[index].operand.register : nil
        }
        var reads = false
        var memoryBase: PhysReg?
        for info in operands {
            guard case .memory(let base, let index, _) = info.operand else { continue }
            // Used as an address.
            if let base, state.registers.contains(base.key) { reads = true }
            if let index, state.registers.contains(index.key) { reads = true }
            memoryBase = base
        }
        // Whether an access the body cannot place may reach a slot holding it.
        func unplacedReachesSlot() -> Bool {
            guard !state.slots.isEmpty else { return false }
            if let memoryBase, state.frame.stackAliases.contains(memoryBase.key) { return true }
            return state.escapeReachesSlot
        }
        switch detail.id {
        case AARCH64_INS_MOV:
            if let destination = register(0), let source = register(1),
               destination.kind == .gpr, destination.widthBits == 64,
               source.kind == .gpr, source.widthBits == 64 {
                if state.registers.contains(source.key) { state.registers.insert(destination.key) }
                else { state.registers.remove(destination.key) }
                return reads
            }
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STNP,
             AARCH64_INS_STRB, AARCH64_INS_STURB, AARCH64_INS_STRH, AARCH64_INS_STURH:
            let address = access(detail, in: state.frame).address
            let count = detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP ? 2 : 1
            var spilled: [Int64] = []
            for offset in 0..<count {
                guard let source = register(offset) else { continue }
                let bytes: Int
                switch detail.id {
                case AARCH64_INS_STRB, AARCH64_INS_STURB: bytes = 1
                case AARCH64_INS_STRH, AARCH64_INS_STURH: bytes = 2
                default: bytes = source.widthBits / 8
                }
                let slot = address.map { $0 &+ Int64(offset * bytes) }
                if source.kind == .gpr, state.registers.contains(source.key) {
                    // A spill to a known slot moves it; anything else (a
                    // narrow store, a store into memory the body cannot
                    // place) uses its value.
                    if let slot, bytes == 8 { spilled.append(slot) } else { reads = true }
                } else if let slot, bytes == 8 {
                    // An exact overwrite ends it there; a partial one leaves
                    // the rest of it.
                    state.slots.remove(slot)
                }
            }
            state.slots.formUnion(spilled)
            // Writeback leaves an address in the base.
            for key in detail.writtenRegisterKeys { state.registers.remove(key) }
            return reads
        case AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP:
            let address = access(detail, in: state.frame).address
            let count = detail.id == AARCH64_INS_LDP ? 2 : 1
            var loaded: [(key: String, holdsIt: Bool)] = []
            for offset in 0..<count {
                guard let destination = register(offset) else { continue }
                let whole = destination.kind == .gpr && destination.widthBits == 64
                let bytes = Int64(max(destination.widthBits / 8, 1))
                if let address {
                    let start = address &+ Int64(offset) * bytes
                    if whole, state.slots.contains(start) {
                        loaded.append((destination.key, true))
                        continue
                    }
                    // Part of it, at another width or alignment.
                    if state.overlaps(start, bytes: bytes) { reads = true }
                    loaded.append((destination.key, false))
                } else if unplacedReachesSlot() {
                    if whole { loaded.append((destination.key, true)) } else { reads = true }
                } else {
                    loaded.append((destination.key, false))
                }
            }
            // Writeback leaves an address in the base.
            for key in detail.writtenRegisterKeys { state.registers.remove(key) }
            for (key, holdsIt) in loaded {
                if holdsIt { state.registers.insert(key) } else { state.registers.remove(key) }
            }
            return reads
        default:
            break
        }
        // Any other read of a register holding it uses its value.
        for info in operands {
            if case .register(let register) = info.operand, register.kind == .gpr,
               info.access == 0 || info.isRead, state.registers.contains(register.key) {
                reads = true
            }
        }
        if !state.registers.isDisjoint(with: detail.readRegisterKeys) { reads = true }
        // Any other memory read that may reach a slot holding it.
        if operands.contains(where: { $0.operand.isMemory && ($0.isRead || $0.access == 0) }) {
            if let address = access(detail, in: state.frame).address {
                // The widest access (`ld1` of four q registers) is 64 bytes.
                if state.overlaps(address, bytes: 64) { reads = true }
            } else if unplacedReachesSlot() {
                reads = true
            }
        }
        for key in detail.writtenRegisterKeys { state.registers.remove(key) }
        return reads
    }
}
