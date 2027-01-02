import Ccapstone
import Foundation
import Synchronization

/// Operators retained in source-level symbolic expressions. These are kept
/// deliberately small and side-effect free: when an instruction falls outside
/// this set, value tracking still degrades to `.unknown` rather than guessing.
public enum AbstractBinaryOperator: Equatable, Sendable {
    case add
    case subtract
    case multiply
    /// Signed integer division (`sdiv`), or float division.
    case divide
    case remainder
    /// `udiv` and its remainder. Kept apart from `divide` so an unsigned
    /// division is never rendered as the signed `/` it disagrees with at every
    /// negative input; the renderer marks it unless the operand is a proven UInt.
    case unsignedDivide
    case unsignedRemainder
    case bitAnd
    case bitOr
    case bitXor
    case shiftLeft
    case shiftRight
    case arithmeticShiftRight
    case multiplyHigh
    case unsignedMultiplyHigh
    // Comparisons, produced by a flag-setting compare + `cset`/`b.cond`.
    // `equal`/`notEqual` are sign-agnostic. The signed vs unsigned distinction is
    // preserved (not merged) because collapsing an unsigned machine comparison
    // onto a signed operator misreads a range check — see U1 in
    // docs/research/decompiler-comparison.md. The unsigned variants come from the
    // ARM64 condition code (LO/HS/HI/LS); the signed ones from LT/GE/GT/LE.
    case equal
    case notEqual
    case less
    case lessEqual
    case greater
    case greaterEqual
    case unsignedLess
    case unsignedLessEqual
    case unsignedGreater
    case unsignedGreaterEqual

    /// Whether this operator is any comparison (signed, unsigned, or equality).
    public var isComparison: Bool {
        switch self {
        case .equal, .notEqual, .less, .lessEqual, .greater, .greaterEqual,
             .unsignedLess, .unsignedLessEqual, .unsignedGreater, .unsignedGreaterEqual:
            return true
        default:
            return false
        }
    }

    /// Whether this is an unsigned-only comparison (carries the machine's unsigned
    /// semantics; renders specially so a signed reading is never fabricated).
    public var isUnsignedComparison: Bool {
        switch self {
        case .unsignedLess, .unsignedLessEqual, .unsignedGreater, .unsignedGreaterEqual:
            return true
        default:
            return false
        }
    }

    /// The signed comparison with the same shape (`unsignedLess` → `less`), for
    /// rendering when the operands' signedness makes the signed reading correct.
    public var signedForm: AbstractBinaryOperator {
        switch self {
        case .unsignedLess: return .less
        case .unsignedLessEqual: return .lessEqual
        case .unsignedGreater: return .greater
        case .unsignedGreaterEqual: return .greaterEqual
        default: return self
        }
    }

    public var symbol: String {
        switch self {
        case .add: "+"
        case .subtract: "-"
        case .multiply: "*"
        case .divide, .unsignedDivide: "/"
        case .remainder, .unsignedRemainder: "%"
        case .bitAnd: "&"
        case .bitOr: "|"
        case .bitXor: "^"
        case .shiftLeft: "<<"
        // The register bit pattern does not inherit the source operand's
        // signedness. Preserve the machine operation even in UInt returns.
        case .shiftRight: ">>\u{1D41}"
        case .arithmeticShiftRight: ">>\u{02E2}"
        case .multiplyHigh: "mulh\u{02E2}"
        case .unsignedMultiplyHigh: "mulh\u{1D41}"
        case .equal: "=="
        case .notEqual: "!="
        case .less: "<"
        case .lessEqual: "<="
        case .greater: ">"
        case .greaterEqual: ">="
        // Fallback symbols; the boolean-simplification path renders unsigned
        // comparisons via the type-aware decision (range idiom / UInt cast) and
        // rarely falls back here. These keep the operator honest if it does.
        case .unsignedLess: "<"
        case .unsignedLessEqual: "<="
        case .unsignedGreater: ">"
        case .unsignedGreaterEqual: ">="
        }
    }
}

/// Unary operators retained in symbolic expressions — the floating-point and
/// bitwise inversions the compiler emits as single instructions (`fneg`,
/// `fsqrt`, `fabs`, `mvn`), and the numeric conversions (`scvtf`, `fcvtzs`,
/// `fcvt`). Like the binary set this stays small and pure; an unmodelled
/// instruction still degrades to `.unknown`.
public enum AbstractUnaryOperator: Equatable, Sendable {
    case negate
    case squareRoot
    case absoluteValue
    case bitwiseNot
    /// Reverse bytes independently within each 16/32/64-bit chunk of the
    /// operand's bit pattern. Register-width normalization stays explicit.
    case byteSwap(bits: Int)
    /// Leading zeros of the operand's low `bits` (`clz`).
    case leadingZeros(bits: Int)
    /// The bits after the sign bit of the low `bits` that equal it (`cls`).
    case leadingSignBits(bits: Int)
    /// The operand's low `bits` in reverse order (`rbit`).
    case bitReverse(bits: Int)
    /// An integer or a float converted to a float of `bits` width (`scvtf`,
    /// `ucvtf`, `fcvt`): `Double(x)` at 64, `Float(x)` at 32.
    case toFloat(bits: Int)
    /// `ucvtf`: the operand's bits as an unsigned integer, converted. As
    /// `Double(x)` it reads as a signed conversion, which differs whenever
    /// bit 63 is set.
    case unsignedToFloat(bits: Int)
    /// A float truncated toward zero to an integer of `bits` width (`fcvtzs`,
    /// `fcvtzu`): `Int(x)`, `UInt32(x)`.
    case toInteger(signed: Bool, bits: Int)
    /// The float of `bits` width whose IEEE bit pattern is the operand, an
    /// immediate or deferred literal load: a float operation's constant
    /// operand. Bare, it read as the
    /// integer it is spelled as (`t / 0x4059000000000000`, for `t / 100.0`).
    case floatConstant(bits: Int)
    /// A float's IEEE bits of `bits` width read as an integer (`fmov x8,
    /// d0`): `a.bitPattern`. Everything done to it is integer arithmetic, a
    /// constant beside it is an integer, and its sign is the reading
    /// instruction's.
    case bitPattern(bits: Int)
    /// An integer's low `bits` read as the float of that width (`fmov d0,
    /// x0`): `Double(bitPattern: i)`. The mirror of `bitPattern`.
    case floatFromBits(bits: Int)
    /// A scalar FP value and its physical precision. `upperZero` proves
    /// that the rest of its low 64-bit register word is zero in every FPCR
    /// merging mode; it makes no claim about the high 64 bits of Vn.
    case floatResult(bits: Int, upperZero: Bool)
    /// The one stored scalar a call's nominal result is made of, by its
    /// field path (`d`, `i.n`): the operand is the call's result, and the
    /// register holds this field of it, not a scalar the callee returns.
    case resultField(String)
    /// The signed 32-bit word at the start of the record the operand
    /// points to (`ldrsw x8, [x12]` where x12 is a vtable slot's value):
    /// a relative pointer, meaningful only added back to the operand.
    case relativeWord
    /// The code a coro function pointer record names: the operand, a
    /// vtable slot's value, plus its own first word (`ldrsw x8, [x12];
    /// add x8, x8, x12`). A callee-allocated coroutine's slot holds the
    /// record, not code.
    case descriptorCode
}

/// A small abstract-value lattice for CFG-aware data-flow. Alongside constants
/// and addresses it retains bounded arithmetic expressions, which is enough to
/// turn common Objective-C ivar updates and scalar returns back into source-like
/// statements without pretending to recover arbitrary machine computation.
public indirect enum AbstractValue: Equatable, Sendable {
    case unknown
    case immediate(UInt64)
    case address(UInt64)
    /// The return value (x0) of the call at this instruction address — lets a
    /// result flow into a later call's argument as a nested expression.
    case callResult(UInt64)
    /// The second word (x1) of the two-word result of the call at this
    /// address, for a callee whose signature returns a `Swift.String`: with
    /// `.callResult` of the same call in x0, the whole String.
    case callResultHigh(UInt64)
    /// What the untyped-throwing call at this instruction address left in
    /// x21 (swifterror): that call's error, or nil when it returned. Nothing
    /// is known of the error itself.
    case callError(UInt64)
    /// What the typed-throwing call at this instruction address left in
    /// x21: non-zero where it threw, zero where it returned. A flag and
    /// nothing else: the error itself travels in the result's registers
    /// or through a buffer, so this names no value and renders as none.
    /// It exists so two selects on the same flag can be read as one
    /// outcome (`forward`: `csel x21, …; csinc x0, …` on `cmp x21, #0`).
    case callThrew(UInt64)
    /// What the call at this instruction address left in x21, where x21
    /// was zero before it and the callee is not shown to keep it: non-zero
    /// where the call threw, zero where it returned. A callee that throws
    /// nothing hands the zero back, so this holds whatever the callee is.
    /// Whether a non-zero is the error or a typed call's flag is not
    /// known, so this names no value and renders as none.
    case callLeftError(UInt64)
    /// The error register with no one call's error in it: zero, or
    /// non-zero where a call before this point threw. x21 holds it on
    /// entry to a function whose signature throws, where the caller armed
    /// it, and a register holds it where paths meet with different error
    /// register values. It names no call and no value, and renders as none.
    case armedErrorRegister
    /// A named source-level method argument. Objective-C's explicit arguments
    /// begin in x2 (after `self` and `_cmd`), so metadata can seed these without
    /// guessing and keep `arg0` alive through register moves and stack spills.
    case argument(Int)
    /// The *contents* of the given address, loaded by an `ldr` from a known
    /// base. Only meaningful once something resolves what lives there (an
    /// `__objc_selrefs` slot, say); callers that can't resolve it should treat
    /// it as `.unknown`.
    case loaded(UInt64)
    /// Raw bits of a narrow absolute load. It is not a pointer slot; retaining
    /// the byte count lets enrichment read a final half/single literal without
    /// borrowing bytes from the next object or section.
    case loadedBits(address: UInt64, bytes: Int)
    /// The word at `offset` in the object the pointer stored at `slot`
    /// points to: the second load of `ldur x8, [meta, #-0x8]; ldr x8, [x8,
    /// #0x28]`, a value-witness slot. Whether the image's bytes fix it
    /// (both pointers fixups in read-only memory) is the resolver's to
    /// decide; as a value it is unknown.
    case loadedThrough(slot: UInt64, offset: Int)
    /// The word at `offset` in what `base` points to, for a call's result
    /// and one load through it: `bl type metadata accessor for X; ldur x8,
    /// [x0, #-0x8]; ldr x8, [x8, #0x10]` reads X's value-witness table and
    /// its initializeWithCopy. Unknown as a value; the enrichment names a
    /// call through it.
    case loadedFrom(AbstractValue, offset: Int)
    /// A generic function's type parameter's metadata, as its entry receives
    /// it after the formals (`pick<T>(_:_:_:)`: T's in x3).
    case genericMetadata(String)
    /// The witness table a generic function receives for the protocol
    /// requirement at this index of its generic signature (the requirements
    /// that are protocol conformances, in signature order), after its
    /// metadata arguments. Unknown as a value; a call through one of its
    /// slots is named by the enrichment, which proves which protocol each
    /// table is for.
    case genericWitnessTable(Int)
    /// The witness table of a class-bound existential argument, which
    /// arrives in the register after the object (`any P` where `P:
    /// AnyObject`): argument `n` is the object. Unknown as a value; a call
    /// through one of its words is named by the enrichment.
    case existentialWitnessTable(argument: Int)
    /// The `self` pointer as it arrives at a Swift instance method — x20 under
    /// the Swift calling convention.
    ///
    /// Seeded at entry ONLY when the function is known to be an instance method
    /// of a known type. That is not a guess: x20 is an ordinary callee-saved
    /// register in a C or ObjC function, holds a metatype in a static method,
    /// and holds a heap-boxed capture context in a closure invocation function.
    /// Seeding it on any of those would attach a nominal type's field names to a
    /// pointer that is not that type.
    case selfPointer
    /// The address of a field of `self` — `add x0, x20, #0x20` forms
    /// `&self.breed`. Distinct from `.selfPointer` at offset 0 so that a
    /// zero-offset field access is still recognisable as one.
    case selfField(offset: Int)
    /// A value loaded from a field of `self`. Distinct from `selfField`, which
    /// is the field's address; this lets an ivar/object value flow into a later
    /// message-send argument as `self->_name`.
    case selfFieldValue(offset: Int)
    /// An entry field of a register-passed value `self`, saved across a call.
    /// It is the incoming scalar, not necessarily the current field of a
    /// consuming method: `self.a = x` can change what `self.a` means later.
    /// Renderers bind this value at entry before using it after the call.
    case entrySelfFieldValue(offset: Int)
    /// The function pointer at a byte offset into `self`'s class metadata vtable —
    /// the target of a `ldr x8,[x20]; ldr x8,[x8,#off]; blr x8` dispatch. Named
    /// against `self`'s type via `VTableIndex` at enrichment time.
    case selfVTableMethod(offset: Int)
    /// The word a register loaded from `self + 0` before a call: no longer
    /// `self`'s field 0 (the call may have written it), but still the
    /// pointer that was there. For a class instance that is its isa, and
    /// metadata does not change, so a load through it still reaches the
    /// vtable and the generic arguments. Unknown as a value.
    case selfIsaSnapshot
    /// A field, at a byte offset, of a struct argument passed by value in
    /// registers (an HFA). Renders as `arg<n>.field`; seeded for a nonmutating
    /// method whose parameter is a small floating-point aggregate. Also the
    /// value a load read from a field of a class argument
    /// (`ValueTracer.argumentObjectFields`): there it is mutable memory, and
    /// a store or a call forgets the mutable field name. By-value entry
    /// fields remain unchanged by memory writes.
    case argumentField(argument: Int, offset: Int)
    /// A value merged from the two arms of a control-flow diamond — the phi at a
    /// join. Renders as `condition ? whenTrue : whenFalse`, reconstructing a
    /// ternary / nil-coalescing. Produced only when the deciding condition is
    /// itself recoverable; otherwise the join keeps dropping to `.unknown`.
    case select(condition: AbstractValue, whenTrue: AbstractValue, whenFalse: AbstractValue)
    /// The array `_allocateUninitializedArray` returns at this call address, with
    /// its element count. The caller then stores the elements into it; those are
    /// gathered (by store offset) so the literal renders as `[e0, e1, …]`.
    case arrayLiteral(site: UInt64, count: Int)
    /// A pure symbolic expression whose inputs are themselves proven values.
    /// Expression construction is bounded by `ValueTracer.expression` so loops
    /// and long instruction chains cannot create unbounded trees.
    case binary(AbstractBinaryOperator, AbstractValue, AbstractValue)
    /// A pure unary expression — `-x`, `sqrt(x)`, `abs(x)`, `~x`. Bounded by the
    /// same depth cap as `.binary`.
    case unary(AbstractUnaryOperator, AbstractValue)
    /// Consecutive raw eight-byte words packed into a wider SIMD register. Clang
    /// commonly moves two Objective-C stack arguments at once through `q0`.
    case aggregate([AbstractValue])
    /// A frame-relative address: the stack pointer on function entry, plus this
    /// (usually negative) offset.
    ///
    /// Keying stack slots off a symbolic frame base rather than a literal `sp`
    /// value is what lets them survive the prologue's `sub sp, sp, #k` and
    /// `stp …, [sp, #-k]!` — after those, the same local is at a different `sp`
    /// offset, but the same frame offset.
    case frame(Int64)
    /// A loop-carried induction variable, identified by a small id (rendered
    /// `i`, `j`, …). Seeded at a loop header by the induction-variable pass when a
    /// slot has a proven constant initial value and a proven `i ± c` recurrence
    /// across the back-edge; otherwise the slot stays `.unknown` (declined). This
    /// is the φ the earlier phases deferred, now with a consumer: it lets a loop
    /// header condition reconstruct with a name (`i < n`) instead of raw
    /// registers.
    case local(Int)
    /// The incoming x8: the address of the caller-owned buffer an indirectly
    /// returned value (a struct wider than four words, a large payload enum, a
    /// generic or existential result) is written into. Seeded only under the
    /// supported ordinary result ABI; fragments and other register ABIs can
    /// use x8 as data. It matters only once read; a body that writes x8 first
    /// simply overwrites the seed.
    case indirectResultPointer
    /// The buffer a typed-throwing function's caller passes for the error,
    /// where the error does not travel in the result's registers: beside
    /// an indirect result it is a pointer after the formals, and a throw
    /// stores the error through it (swift/lib/IRGen/GenCall.cpp, the
    /// `addOpaquePointerParameter` after the error result). Unknown as a
    /// value; a store through it is the error thrown.
    case typedErrorBuffer
    /// The incoming destination for one tuple result element. It arrives
    /// ahead of the formals, either alone beside a direct result or with
    /// another destination in the following register.
    case tupleResultBuffer(element: Int)
    /// The address of a stack buffer whose size is computed at run time:
    /// what a register holds when sp is moved to it after a
    /// `___chkstk_darwin` probe (`sub x22, x9, x8; mov sp, x22`). Named by
    /// the address of that move.
    case stackBuffer(UInt64)
    /// `x8 + constant`: the address of a byte offset inside the result buffer.
    case indirectResultField(offset: Int)
    /// The eight bytes at `offset` of the value the call at `site` returned
    /// indirectly into the caller's frame. Produced only when the callee is
    /// proven to read its incoming x8 and its result size is known, so a later
    /// load from that frame slot renders as a field of the call's result rather
    /// than as a stale local.
    case indirectCallResultWord(site: UInt64, offset: Int)
    /// The async context pointer of the function being analysed (x22 at an
    /// async entry or continuation funclet; the first word of x22 at an
    /// await-return funclet). Seeded only for a function the async funclet
    /// index placed in a chain with a known kind.
    case asyncContext
    /// At an await-return funclet, x22 holds the *callee's* context, whose
    /// first word is the caller's own (`asyncContext`).
    case asyncCalleeContext
    /// The continuation loaded from `asyncContext + 8` (ResumeParent): the
    /// address an async function returns to. A `br` through it is the
    /// function's return.
    case asyncResumeParent
    /// A pointer-width value loaded from a slot of the function's own async
    /// context whose stored value was not proven. Renders `?`.
    case asyncContextSlot(Int)
    /// The direct result of the await that the resume funclet numbered
    /// `ordinal` continues: x0 (or v0) at that funclet's entry, seeded only when
    /// the awaited callee's signature proves a single-register result.
    case awaitResult(Int)
    /// x20 at the entry of the await-return funclet numbered `ordinal`,
    /// where the awaited callee's signature throws an untyped error: that
    /// error, or nil where the callee returned. An async function hands its
    /// error back in x20.
    case awaitError(Int)
    /// x20 at the entry of the await-return funclet numbered `ordinal`,
    /// where the awaited callee's signature throws a typed error: a flag,
    /// nonzero where the callee threw. On that path x0 is the error's
    /// payload, or undefined where the error went through a buffer, and
    /// never the result (`AbstractValue.awaitResult`).
    case awaitThrew(Int)
}

/// What is known about how a callee delivers its result, keyed by call site.
/// Decides what a call does to the caller's frame when x8 points into it, and
/// whether a call that forwards the caller's own x8 fills the caller's result.
public enum CalleeResultConvention: Equatable, Sendable {
    /// The callee provably never reads its incoming x8 (its whole body was
    /// inspected, or it is a fixed-ABI runtime/libc entry point), so x8 at the
    /// call is a scratch value and nothing under it is written.
    case direct
    /// The callee provably reads its incoming x8 and writes its result through
    /// it; `sizeBytes` is the result's size when metadata gives it.
    case indirect(sizeBytes: Int?)
}

/// The result-buffer state reaching one `ret` of an x8-indirect function.
public struct IndirectResultExit: Equatable, Sendable {
    /// One store through the incoming x8 that reaches the exit on every path.
    public struct Store: Equatable, Sendable {
        public var bytes: Int
        public var value: AbstractValue
    }
    /// Set when the whole buffer was filled by the call at this site (the caller
    /// forwarded its own x8 to a callee proven to write through it).
    public var whole: UInt64? = nil
    /// Set when the whole buffer was initialized by the `initializeWithCopy`
    /// value witness called at this site, with the incoming result pointer
    /// as its destination and nothing known in the buffer before. It says
    /// the storage is initialized, never what value it holds: the source
    /// can change after the copy. The witness's type is the consumer's to
    /// compare with the declared result.
    public var copyInitialized: UInt64? = nil
    /// Byte offset → the store reaching the exit. Partial on purpose: a field
    /// stored on only one path is absent, and the consumer must decline.
    public var stores: [Int: Store] = [:]
    /// The result pointer escaped (into a call argument, into memory, into
    /// untracked arithmetic), or a whole-buffer fill was partially overwritten,
    /// so nothing about the buffer's contents is provable at this exit.
    public var poisoned: Bool = false
}

/// Register state that metadata proves at a method's entry point.
public enum MethodEntryConvention: Sendable, Equatable {
    /// Swift instance method: `self` is x20, and each provably single-register
    /// scalar parameter occupies the register named in `scalarArguments`
    /// (register key → source argument index — integers in x0…, floats in v0…).
    /// The map is empty when any parameter isn't provably single-register (they
    /// are left unseeded rather than mislabeled).
    /// `genericMetadata` names a register holding type metadata the method
    /// receives after its formals (register key -> name): `Self` for the
    /// metadata of a generic struct whose `self` arrives by address.
    case swiftInstance(scalarArguments: [String: Int], existentialTables: [String: Int] = [:],
                       genericMetadata: [String: String] = [:], genericWitnessTables: [String: Int] = [:])
    /// Objective-C class or instance method: `self` is x0, `_cmd` is x1, and
    /// explicit selector arguments begin in x2.
    case objectiveC(argumentCount: Int, scalarArguments: [String: Int]? = nil)
    /// An Objective-C initializer has the same register convention, but a
    /// metadata-proven `init…` entry lets a super-initializer result become the
    /// method's new `self` for subsequent ivar accesses.
    case objectiveCInitializer(argumentCount: Int, scalarArguments: [String: Int]? = nil)
    /// A Swift free function or static method whose parameters are all
    /// single-register scalars, mapped by `scalarArguments` (register key →
    /// source argument index — integers in x0…, floats in v0…). Seeded only under
    /// that proof (see `swiftScalarArgumentRegisters`) so a multi-register
    /// parameter never shifts the mapping and mislabels a register.
    /// `genericMetadata` names the registers holding a generic function's
    /// type parameters' metadata (register key -> parameter name), and
    /// `genericWitnessTables` the registers holding its witness tables
    /// (register key -> index among its protocol requirements).
    case swiftFunction(scalarArguments: [String: Int], genericMetadata: [String: String] = [:],
                       genericWitnessTables: [String: Int] = [:], existentialTables: [String: Int] = [:],
                       argumentFields: [String: [Int]] = [:])
    /// A nonmutating instance method of a small homogeneous floating-point
    /// aggregate struct: `self` (and any HFA parameters) are passed by value in
    /// consecutive SIMD registers, so `seededRegisters` maps each register key to
    /// the field value it holds (`.selfFieldValue` for `self`, `.argumentField`
    /// for a parameter). Used ONLY when the body proves `self` is not the x20
    /// pointer form (mutating/indirect), so a register never gets a fabricated
    /// field.
    case swiftValueInstance(seededRegisters: [String: AbstractValue])
    /// An async funclet: `base` is the ordinary convention of the entry funclet
    /// (its parameters really are in registers there; nil for a resume
    /// funclet), and `seededRegisters` adds what the async ABI fixes: x22 as
    /// the context, and the awaited result at an await-return funclet.
    indirect case asyncFunclet(base: MethodEntryConvention?, seededRegisters: [String: AbstractValue])

    var isObjectiveCInitializer: Bool {
        if case .objectiveCInitializer = self { return true }
        return false
    }
}

/// The five header words of a stack block literal (Block_private.h:
/// isa, flags and reserved, invoke, descriptor) as the frame holds them
/// just before a call receives the block's address.
struct StackBlockHeader: Equatable, Sendable {
    let isa: AbstractValue
    let flagsWord: AbstractValue
    let flags: AbstractValue
    let reserved: AbstractValue
    let invoke: AbstractValue
    let descriptor: AbstractValue
}

/// The values reaching one call, snapshotted just before it executes.
public struct CallSite: Equatable, Sendable {
    /// x0–x7, trailing unknowns trimmed.
    public var arguments: [AbstractValue] = []
    /// v0–v7, untrimmed. Read only where the callee's signature lays a
    /// floating-point parameter out (see `swiftCallArgumentSlots`).
    public var floatArguments: [AbstractValue] = []
    /// Fresh contiguous scalar values written at the current stack pointer
    /// before the call. These are possible AAPCS64 stack arguments; consumers
    /// add them only when a resolved variadic call shape proves they belong to
    /// the source call.
    public var stackArguments: [AbstractValue] = []
    /// The bytes the store into each `stackArguments` slot wrote, 0 where
    /// unknown. Apple arm64 packs stack arguments to their own alignment, so
    /// one eight-byte slot can hold two four-byte arguments, and clang
    /// merges their stores into one: a slot is one argument only where its
    /// store matches it.
    public var stackArgumentWidths: [Int] = []
    /// The stores that begin inside one of those slots and not at its
    /// start, by byte offset from sp, each with the bytes it wrote: a
    /// UInt16 at sp + 2 behind a UInt8 at sp. Only within the slots
    /// `stackArguments` holds.
    public var packedStackArguments: [Int: PackedStackArgument] = [:]
    /// x20 — `self` under the Swift calling convention. Meaningless for a
    /// non-Swift callee, where x20 is just another callee-saved register, so
    /// only render it once the callee is known to be Swift.
    public var selfValue: AbstractValue = .unknown
    /// x21 — the Swift error result register.
    public var errorValue: AbstractValue = .unknown
    /// x8 — AAPCS64's indirect result buffer, used for returns too large for x0.
    public var indirectResult: AbstractValue = .unknown
    /// xN for `objc_retain_xN`, the one argument it takes.
    public var retainedValue: AbstractValue = .unknown
    /// x20 at the call whether or not it was written for this call: the
    /// receiver of a callee proven to take `self` there (a class instance
    /// member), which a value left in x20 from an earlier call still is.
    public var x20Value: AbstractValue = .unknown
    /// A provider-bound super send from an initializer, with a resolved
    /// init-family selector and the current receiver in the objc_super pair.
    var isObjCSuperInitCandidate = false
    /// The immediate superclass named by a bound Super2 send's proven
    /// objc_super header. Nil if the header or its class reference is unknown.
    var objcSuperReceiverClass: String?
    /// A bound Super2 send whose objc_super pair is proven `super`: self,
    /// and the method's own class (its metaclass in a class method) loaded
    /// from `__objc_superrefs`. Any other pair is no `super` send: a legacy
    /// objc_msgSendSuper searches from the pair's class itself, and the
    /// receiver or class can be anything (sprint #128).
    var provesObjCSuperSend = false
    var savesOriginalObjCSelf = false
    /// The caller also uses the result as its replacement receiver.
    var adoptsObjCSuperResult = false
    /// Complete frame words at a block address passed to this call. A later
    /// call cannot reuse this witness after an intervening write or escape.
    var stackBlockHeaders: [Int64: StackBlockHeader] = [:]

    /// Whether nothing at all was inferred (so there's nothing worth showing).
    public var isEmpty: Bool {
        arguments.isEmpty && floatArguments.allSatisfy { $0 == .unknown }
            && stackArguments.isEmpty && selfValue == .unknown
            && errorValue == .unknown && indirectResult == .unknown && retainedValue == .unknown
            && x20Value == .unknown
    }
}

/// A memory access into `self`, for field naming.
/// A store the tracer does not otherwise model: memory outside the frame, the
/// async context, an array literal and the indirect result. `base` is the
/// base register's value before the store (unknown when not proven), and
/// each stored value is the source register's, `bytes` wide, at
/// `displacement + index * bytes`. A register index makes the address
/// unknown, recorded as `indexed`. The register names are the instruction's,
/// for a value the tracer did not prove.
/// One store into the outgoing stack area: what it wrote, and how many
/// bytes.
public struct PackedStackArgument: Sendable, Equatable {
    public var value: AbstractValue
    public var bytes: Int
}

/// One access to a constant address: a load from it, a store to it, or
/// its formation as a value (`adrp` then `add`). A page base alone
/// (`adrp`) forms no address: the access that follows names it.
public struct DataReference: Sendable, Equatable {
    public enum Kind: String, Sendable { case read, write, address }
    public let address: UInt64
    public let kind: Kind
}

/// One load from the function's own frame: where, the slot's frame
/// offset and the bytes read.
public struct FrameLoad: Sendable, Equatable {
    public let address: UInt64
    public let slot: Int64
    public let bytes: Int
}

/// The word a 64-bit load or store reaches: a frame word by its offset in
/// the tracer's frame coordinates, or a word of the function's own async
/// context by its byte offset.
public enum WordAccess: Sendable, Equatable {
    case frame(Int64)
    case context(Int)
}

/// A plain load or store of frame bytes: where it starts, in the tracer's
/// frame coordinates, and how many bytes (both words of a pair).
public struct FrameAccess: Sendable, Equatable {
    public let offset: Int64
    public let bytes: Int
    public let isStore: Bool
}

public struct MemoryWrite: Sendable, Equatable {
    /// What the tracer proved the address is: `frame` (sp, or a register it
    /// followed from sp), `context` (an async context), `array` (an array
    /// literal), `result` (the indirect-result buffer), or `address` when
    /// nothing models it.
    public let kind: String
    public let base: AbstractValue
    public let baseRegister: String
    public let valueRegisters: [String?]
    public let displacement: Int64
    /// An index register added to the base, shifted left by `indexShift`
    /// (`[x20, x8, lsl #3]`). An extended index sets `indexed` instead.
    public let indexRegister: String?
    /// The index register's value, when proven.
    public let index: AbstractValue
    public let indexShift: Int
    public let indexed: Bool
    public let bytes: Int
    public let values: [AbstractValue]
}

public struct SelfFieldAccess: Sendable, Equatable {
    /// Byte offset from the start of the instance.
    public var offset: Int
    /// Access width. Comes from the instruction id and register width —
    /// `aarch64_op_mem` carries no width at all.
    public var bytes: Int
    public var isWrite: Bool
    /// The value stored by a write, when the data-flow lattice can prove it.
    public var storedValue: AbstractValue? = nil
    /// Both values of a paired store (`stp`), in field order. Scalar stores
    /// leave this nil and continue to use `storedValue`.
    public var storedValues: [AbstractValue]? = nil
    /// True when the instruction forms the field's ADDRESS rather than loading
    /// it (`add x0, x20, #0x20` -> `&self.breed`).
    public var isAddressOf: Bool = false
    /// A paired load's register width: its first register reads the first
    /// `registerBytes` of the access and its second the rest. Nil for any
    /// other access.
    public var registerBytes: Int? = nil
}

/// A named loop-carried variable's proven constant value on entry.
public struct LoopInitialization: Sendable, Equatable {
    public var name: String
    /// The constant entry value; 0 when the entry is an argument.
    public var value: UInt64
    public var stackOffset: Int64?
    /// The incoming argument the counter starts from (`var i = arg0`), or
    /// nil when it starts from `value`.
    public var argument: Int?
    public init(name: String, value: UInt64, stackOffset: Int64? = nil, argument: Int? = nil) {
        self.name = name; self.value = value; self.stackOffset = stackOffset; self.argument = argument
    }
}

/// The modeled state immediately before an explicitly requested branch.
/// Capture records local MAY facts. It says nothing about earlier funclets,
/// and a child capture does not establish the reach of the child's Parent.
struct AsyncBranchWitness: Equatable, Sendable {
    enum ContextRegister: Equatable, Sendable {
        case ownerBase
        case childBase
        case unproven
    }

    struct LocalCapture: OptionSet, Sendable {
        let rawValue: UInt8
        static let owner = Self(rawValue: 1 << 0)
        static let child = Self(rawValue: 1 << 1)
    }

    let x22: ContextRegister
    let continuationAddress: UInt64?
    let ownerSlots: [Int: AbstractValue]
    let localCapture: LocalCapture
}

/// Everything one pass over a function recovers.
public struct FunctionAnalysis: Sendable {
    /// Set when the tracer gave up at one of its bounds and claims nothing
    /// for the function: the bound's name (`fixpoint cap`, `state budget`).
    /// An analysis that merely found nothing leaves it nil, so the two
    /// never read the same.
    var abandoned: String? = nil
    public var callSites: [UInt64: CallSite] = [:]
    /// Dataflow witnesses used only when recovering Objective-C self adoption.
    var objcSelfReads: Set<UInt64> = []
    var objcSelfRebindings: [UInt64: UInt64] = [:]
    // MAY facts. Forgetting a frame value at a call does not clear bytes.
    var objcOriginalSelfFrame = [FrameMemoryExtent]()
    var objcOriginalSelfMayBeAnywhereInFrame = false
    var objcFrameReadEffects: [UInt64: FrameMemoryEffect] = [:]
    /// The whole-word loads of one frame slot that delivered a call's
    /// result: every store reaching the slot wrote that result, and nothing
    /// that could rewrite the slot ran in between. Which call is not kept:
    /// the reader asks only whether the load could have read the receiver.
    var objcFrameLoadsOfCallResult: Set<UInt64> = []
    var objcFrameAddressMayHaveEscaped = false
    var objcPrivateFrameAddressSpilled = false
    var objcCallMayReadIncomingStack = false
    /// Register-derived call/tail-call targets at indirect control-flow sites.
    /// A value such as `.loaded(slot)` is still only an address provenance fact;
    /// the Mach-O enrichment pass decides whether that slot provably contains a
    /// known function pointer before publishing a target name or graph edge.
    public var indirectControlFlowTargets: [UInt64: AbstractValue] = [:]
    /// Unconditional branches with a register snapshot. Once symbolization
    /// proves that the target is outside the function, these become tail calls.
    public var branchSites: [UInt64: CallSite] = [:]
    /// The branch-taken comparison at a flags-based conditional branch (`b.eq`,
    /// `b.lt`, …), reconstructed from the tracked NZCV flags and the branch's
    /// condition code. Compare-and-branch forms (`cbz`/`tbz`) instead recover
    /// their tested register directly. Lets the structurer render source-named
    /// conditions in place of raw registers.
    public var branchConditions: [UInt64: AbstractValue] = [:]
    /// For a conditional branch on the overflow or the carry flag: the
    /// addition or subtraction whose flags it reads, with its operands as
    /// they stood there. What a folded overflow guard is a check of.
    var overflowTestedOperations: [UInt64: AbstractValue] = [:]
    /// Known call-result producers read by a conditional branch whose complete
    /// comparison declined. This is dependency evidence, not a condition claim:
    /// a saved call result still has its original evaluation point when the
    /// other comparison operand is unknown and the structurer uses text.
    public var unresolvedBranchCallResults: [UInt64: Set<UInt64>] = [:]
    /// Proven loop induction body updates, keyed by the loop header's branch
    /// instruction — statements (`total += i`, `i += 1`) emitted in order
    /// (accumulate then advance) on the loop-back transfer. Only set for proven
    /// linear/accumulator recurrences
    /// (see `resolveLoopInductions`).
    public var loopUpdates: [UInt64: [String]] = [:]
    /// The register that holds a loop's named counter, by the header's
    /// branch, when the counter is a register and its update is in
    /// `loopUpdates`. The other named updates are stack slots.
    public var loopCounterRegisters: [UInt64: Int] = [:]
    /// For the branch that closes a straight-line loop: what each register
    /// the loop carries becomes on every lap, in terms of the registers'
    /// values when the lap began (`x0 = (x0 + mem64[x8])`), in an order
    /// that reads each register before it is assigned
    /// (`ValueTracer.loopRegisterUpdates`).
    public var loopRegisterUpdates: [UInt64: [String]] = [:]
    /// Entry bindings keyed by the header branch. Render immediately before
    /// entering its structured loop, including each nested-loop invocation.
    public var loopInitializations: [UInt64: [LoopInitialization]] = [:]
    /// The same bindings keyed by the last instruction of each block that
    /// enters the loop from outside it, where that instruction comes before
    /// every block of the loop: the flat views declare them there.
    public var loopEntryDeclarations: [UInt64: [LoopInitialization]] = [:]
    /// x0 immediately before a return or unconditional branch. The enrichment
    /// pass uses Objective-C return types and resolved tail helpers to decide
    /// which of these are honest source-level returns.
    public var exitValues: [UInt64: AbstractValue] = [:]
    /// Per whole-word load from a slot of this frame: the slot's frame
    /// offset. The load is a fact, whatever wrote the slot (a callee given
    /// its address) and whether or not its content is known.
    public var frameWordReads: [UInt64: Int64] = [:]
    /// Each load from this frame that names its slot. Not every load is here (a vector
    /// structure load is not), so an absent slot is not proven unread.
    public var frameLoads: [FrameLoad] = []
    /// x21 at each `ret`: in a throwing Swift function, the error it returns.
    public var exitErrorValues: [UInt64: AbstractValue] = [:]
    /// The calls whose x21 afterwards is a `.callError` token: the
    /// function's untyped-throwing calls. With more than one, a renderer
    /// numbers their errors, since a flat listing does not scope them.
    public var callErrorSites: Set<UInt64> = []
    /// For a `ret` whose block several paths reach: x21 at the `ret` along each
    /// path, keyed by the last instruction of the predecessor block it comes
    /// from. A throw that falls into the normal epilogue merges with the
    /// return there, and only the per-path value tells them apart.
    public var exitErrorValuesByPredecessor: [UInt64: [UInt64: AbstractValue]] = [:]
    /// x0 and v0 at the same `ret` along each path, keyed the same way: a
    /// throwing path's x0 is no result, so the normal paths alone give it.
    public var exitValuesByPredecessor: [UInt64: [UInt64: AbstractValue]] = [:]
    public var exitFloatValuesByPredecessor: [UInt64: [UInt64: AbstractValue]] = [:]
    /// The result buffer at the same `ret` along each path that wrote it,
    /// escaped it or poisoned it, keyed the same way. A path that left it
    /// alone has no entry. A throwing path never initializes the buffer,
    /// so the normal paths alone say what the success outcome returns.
    public var exitIndirectResultsByPredecessor: [UInt64: [UInt64: IndirectResultExit]] = [:]
    /// x20 at a proven async return whose block several paths reach, along
    /// each path, keyed like `exitErrorValuesByPredecessor`: a rethrow and
    /// the success return can share one `br` through ResumeParent.
    public var exitAsyncErrorValuesByPredecessor: [UInt64: [UInt64: AbstractValue]] = [:]
    /// Every proven async return, whatever x20 held there.
    public var asyncReturnBranches: Set<UInt64> = []
    /// x20 at each proven async return (a `br` through ResumeParent): an
    /// async throwing function hands its error back in x20, zero for none.
    public var exitAsyncErrorValues: [UInt64: AbstractValue] = [:]
    /// v0 (the d0/s0 floating-point return register) immediately before a
    /// return. A `Double`/`Float`-returning function delivers its result here,
    /// not in x0, so the enrichment pass reads this one for those return types.
    public var exitFloatValues: [UInt64: AbstractValue] = [:]
    /// x1 immediately before a return. A `yield_once` coroutine (a `_modify` or
    /// `_read` accessor) returns the continuation pointer in x0 and its first
    /// yielded value in x1 (Swift lowers the ramp result as `{ continuation,
    /// yields… }`, continuation first — see IRGen `expandCoroutineResult`). For a
    /// stored-property `_modify` that value is `&self.field`, so the enrichment
    /// pass reads this to render the yield.
    public var exitYieldValues: [UInt64: AbstractValue] = [:]
    /// x2 immediately before a return: the second direct piece of a
    /// `yield_once` ramp's yield, after x1 (IRGen expands each yield in
    /// order behind the continuation). Read only for such a ramp.
    public var exitSecondYieldValues: [UInt64: AbstractValue] = [:]
    /// Call address → the address x23 holds there, when it is one: the
    /// allocator a callee-allocated (`yield_once_2`) coroutine's ramp and
    /// continuation both take. Absent for any other x23.
    public var coroutineAllocators: [UInt64: UInt64] = [:]
    /// Instruction address → the access it makes into `self`.
    public var selfFieldAccesses: [UInt64: SelfFieldAccess] = [:]
    /// Offset of `self` → the widths of the stores that left their source
    /// register named as the field there (`.selfFieldValue`): such a value
    /// is that many bytes, whatever the field's size.
    public var selfFieldAliasWidths: [Int: Set<Int>] = [:]
    /// Array-literal construction site → the values stored into it, by byte
    /// offset. Reconstructs `[e0, e1, …]` from the `_allocateUninitializedArray` +
    /// element-store + `_finalizeUninitializedArray` lowering.
    public var arrayElements: [UInt64: [Int: AbstractValue]] = [:]
    /// Store address → the write, for stores no other fact describes.
    public var memoryWrites: [UInt64: MemoryWrite] = [:]
    /// A 64-bit load or store of one register → the word it reaches, where
    /// the tracer placed it in the frame or in the function's own async
    /// context. Recorded by the snapshot pass, once for each instruction,
    /// from its block's converged state.
    public var wordAccesses: [UInt64: WordAccess] = [:]
    /// A plain load or store → the frame bytes it reaches, at any width.
    /// Recorded by the snapshot pass, as `wordAccesses` is.
    public var frameAccesses: [UInt64: FrameAccess] = [:]
    /// Instruction address → the constant addresses it reads, writes or
    /// forms (`DataReference`). A pair access has one entry per word.
    public var dataReferences: [UInt64: [DataReference]] = [:]
    /// `ret` address → the stores through the incoming x8 that reach it. Only
    /// meaningful for a function that reads its incoming x8 (the enrichment pass
    /// checks that separately); for any other function the map is empty.
    public var exitIndirectResults: [UInt64: IndirectResultExit] = [:]
    /// Every pointer-width store into a slot of the function's own async
    /// context: slot byte offset → the values stored there, one per store site.
    /// The chain pass keeps a slot only when exactly one store reaches it.
    public var asyncSlotStores: [Int: [AbstractValue]] = [:]
    /// Definite own-context values immediately before each entry branch.
    /// Used to prove initialized slots at suspension, never to seed entry.
    public var asyncSlotFactsAtBranches: [UInt64: [Int: AbstractValue]] = [:]
    var asyncBranchWitnesses: [UInt64: AsyncBranchWitness] = [:]
    /// An incomplete analysis cannot establish absence of context mutations.
    /// Completed snapshots set this false, then flag unbounded memory writes.
    public var asyncUnboundedMemoryWrites = true
}

/// An abstract interpreter over a function's basic blocks. Propagates constants,
/// addresses, frame-relative stack slots, and `self` through registers, and
/// snapshots the argument registers at each call.
public struct ValueTracer: Sendable {
    /// Per-call-site callee result conventions (see `CalleeResultConvention`).
    /// A site absent from the map has an unknown callee, which is treated
    /// pessimistically: a forwarded x8 poisons the result, and a frame slot
    /// under x8 is clobbered from that offset up.
    public var calleeConventions: [UInt64: CalleeResultConvention]

    /// The low-level tracer's ordinary-entry ABI model. A nonstandard entry
    /// supplies no result-buffer meaning for incoming x8. The disassembler
    /// decides this separately for each entry from its ABI/preservation facts.
    let entryHasResultBuffer: Bool

    /// Proven scalar precision of existing SIMD entry seeds. The ABI supplies
    /// only these low bits; the rest of the physical register stays unknown.
    var entryFloatWidths: [String: Int] = [:]

    /// Values proven to sit in slots of the function's own async context when
    /// a funclet is entered: slot byte offset → value. Built by a pass over the
    /// whole funclet chain (see `Disassembler.asyncChainSlots`) and consulted
    /// by a pointer-width load from `asyncContext + offset`.
    let asyncContextSlots: [Int: AbstractValue]
    /// Only the chain pass requests entry transfer facts; ordinary analysis
    /// avoids scanning/copying slot state at every async branch.
    var asyncSlotFactBranches: Set<UInt64> = []
    /// Opt-in branch observations from the converged tracer state.
    var asyncWitnessBranches: Set<UInt64> = []
    /// The fixpoint's worklist bound, per block. Past it the analysis claims
    /// nothing (`values.fixpoint-cap`). Injectable so a test can force it.
    var iterationsPerBlock = 64
    /// The loop-induction pass's own bound: `(body blocks + 1) ×` this many
    /// block visits.
    var loopBodyIterationsPerBlock = 8
    /// The facts the fixpoint's block states may hold together, about 65
    /// bytes each. Past it the analysis claims nothing (`values.state-budget`).
    /// The largest real functions measured hold 3.9M (CoreML, 431k
    /// instructions) and 1.4M (MetalPerformanceShadersGraph). Injectable so
    /// a test can force it.
    var stateFactBudget = 8_000_000

    /// Callee address → the callee-saved registers its body writes without
    /// saving (`CalleeRegisterSummary`): an outlined fragment reached by `bl`
    /// does not preserve them, so they are forgotten after a call to it.
    var calleeClobbers: [UInt64: Set<String>] = [:]
    /// A decoded body's result banks it never writes, including through
    /// calls or outgoing branches. Such a call keeps the physical input;
    /// it does not produce a new logical result in that bank.
    var calleeUnwrittenResults: [UInt64: CalleeRegisterSummary.ResultRead] = [:]
    var calleeMemoryEffects: [UInt64: CalleeMemoryEffect] = [:]
    /// Site address → the outlined fragment's instructions that run before
    /// the site's own (`Disassembler.inliningOutlinedFragments`), each at the
    /// site's address. The site is what the fragment does there: its call,
    /// tail call, last instruction or return.
    var inlinedPrefixes: [UInt64: [Instruction]] = [:]

    /// The registers a call may leave changed that AAPCS64 says it keeps:
    /// its callee's own clobbers, and what an inlined fragment wrote before
    /// it. A pass that reads the instructions rather than the tracer's
    /// states asks this, since a fragment's prefix is in no instruction list.
    func clobbers(atCall insn: Instruction) -> Set<String> {
        var keys = insn.branchTarget.flatMap { calleeClobbers[$0] } ?? []
        for prefix in inlinedPrefixes[insn.address] ?? [] { keys.formUnion(prefix.detail?.writtenRegisterKeys ?? []) }
        return keys
    }

    /// The function's blocks with each inlined site's prefix before it.
    private func expandingInlinedPrefixes(_ blocks: [BasicBlock]) -> [BasicBlock] {
        guard !inlinedPrefixes.isEmpty else { return blocks }
        return blocks.map { block in
            guard block.instructions.contains(where: { inlinedPrefixes[$0.address] != nil }) else { return block }
            return BasicBlock(
                startAddress: block.startAddress,
                instructions: block.instructions.flatMap { (inlinedPrefixes[$0.address] ?? []) + [$0] },
                successors: block.successors, switchCases: block.switchCases)
        }
    }

    /// In-image call targets whose bodies write no field of any object
    /// (`CalleeRegisterSummary.writesNoFields`).
    var fieldPreservingCallees: Set<UInt64> = []
    /// Argument index → offset → width of the fields a load through that
    /// class argument may name (`Disassembler.wholeWordFieldWidths`). Only a
    /// load of exactly a field's width reads that field.
    var argumentObjectFields: [Int: [Int: Int]] = [:]
    /// Trivial scalar fields of a register-passed value `self` whose incoming
    /// values may be bound at entry when a later call invalidates the current
    /// field name. Only a complete local field layout supplies these offsets.
    var valueSelfSnapshotOffsets: Set<Int> = []
    /// `self` is a value whose fields arrived in registers (x20, when it is
    /// seeded at all, is class metadata): a field of it is an entry word,
    /// which no store can change.
    var selfFieldsAreEntryWords = false
    /// Loader-owned slots bound to `___chkstk_darwin`: a `blr` through one
    /// is the stack probe, which preserves everything but x9 and the flags.
    var stackProbeSlots: Set<UInt64> = []
    /// The sp moves the function's own preservation summary proves move to a
    /// probed allocation (`CalleeRegisterSummary.provenAllocationSites`).
    var summaryProvenAllocations: Set<UInt64> = []
    /// The incoming x0–x28 each in-image callee may read
    /// (`CalleeRegisterSummary.mayReadRegisters`): a register it never reads
    /// passes it no pointer.
    var calleeReadRegisters: [UInt64: UInt32] = [:]
    /// Loader-owned slots holding `swift_isaMask`'s address: `ldr x9,
    /// [slot]; ldr x9, [x9]; and x8, x9, isa` is the class metadata of an
    /// object whose class inherits from Objective-C.
    var isaMaskSlots: Set<UInt64> = []

    /// Callees that use the caller's x29 as a pointer
    /// (`CalleeRegisterSummary.readsFramePointer`): a call to one may write
    /// anywhere in this frame, above or below the frame record x29 holds.
    var framePointerUsers: Set<UInt64> = []
    /// Callees that may write above their entry sp, with how many bytes
    /// (`CalleeRegisterSummary.callerFrameReach`), or make an address there
    /// (`frameReachPoints`): a call to one may write this frame's
    /// `[sp, sp + bytes)`, and the slot at each `sp + point` escapes, with
    /// no address of either passed.
    var callerFrameReach: [UInt64: (bytes: Int64, points: [Int64])] = [:]

    /// Call targets that are functions of this image. The known C arity a
    /// callee's name gives is evidence only for the library function of
    /// that name, not for an in-image function that shares it.
    var inImageCallTargets: Set<UInt64> = []

    /// Callees that use the caller's x22 as a pointer
    /// (`CalleeRegisterSummary.readsContextRegister`): a call to one may write
    /// the async context x22 holds, though no argument hands it over.
    var contextRegisterUsers: Set<UInt64> = []

    /// Additional results proven void by a resolved indirect target or an
    /// Objective-C receiver's declared signature. A selector name alone is
    /// never proof of its return convention.
    var voidCallSites = Set<UInt64>()
    /// The calls proven to reach a class's destroying destructor, which
    /// returns its receiver. Nil where no image says (a bare tracer): the
    /// printed name then decides.
    var classDeinitCallSites: Set<UInt64>?
    var callReturnsVoid: (@Sendable (_ callee: String, CallSite) -> Bool)?
    /// Whether the call's result is a struct of two 64-bit integers, its
    /// first word in x0 and its second in x1.
    var callReturnsTwoIntegerWords: (@Sendable (_ callee: String, CallSite) -> Bool)?
    /// Whether the call's result is a struct of two doubles, its first
    /// member in d0 and its second in d1.
    var callReturnsTwoDoubles: (@Sendable (_ callee: String, CallSite) -> Bool)?
    /// The names a two-word result's members get. An Objective-C method's
    /// type encoding gives their types and order, never their names, and
    /// the method's printed signature calls them `x0` and `x1`:
    /// `- (struct { long long x0; long long x1; })pair`.
    static let resultWordNames = ["x0", "x1"]
    /// Checks the selector and search-class provenance of an objc_super pair.
    var provesObjCSuperInitializer: (@Sendable (_ selectorSlot: UInt64, _ searchClass: AbstractValue) -> Bool)?
    var provenObjCSuperReceiverClass: (@Sendable (_ searchClass: AbstractValue) -> String?)?
    /// Whether a Super2 pair's class is the method's own class (or
    /// metaclass) loaded from one of its `__objc_superrefs` slots.
    var provesObjCSuperSearchClass: (@Sendable (_ searchClass: AbstractValue) -> Bool)?

    /// A generic witness table, or a table reached from one through at
    /// most three base-protocol words (`.loadedFrom(table, word)`).
    static func isGenericWitnessTablePath(_ value: AbstractValue, depth: Int = 0) -> Bool {
        switch value {
        case .genericWitnessTable: return true
        case .loadedFrom(let inner, let word):
            return depth < 3 && word >= 8 && word % 8 == 0 && isGenericWitnessTablePath(inner, depth: depth + 1)
        default: return false
        }
    }

    static func objcSuperHeaderOffset(
        bound: Bool, callee: String?, address: AbstractValue
    ) -> Int64? {
        guard bound, callee == "objc_msgSendSuper2",
              case .frame(let offset) = address, offset <= Int64.max - 8 else { return nil }
        return offset
    }

    static func objcSuperHeaderClass(
        receiver: AbstractValue, searchClass: AbstractValue,
        resolve: (AbstractValue) -> String?
    ) -> String? {
        guard receiver == .selfPointer else { return nil }
        return resolve(searchClass)
    }
    var objcInitializerSelectors: [UInt64: String] = [:]
    var objcProvenNullaryStubSites: Set<UInt64> = []
    var objcSuperResultAdoptions: Set<UInt64> = []

    /// Where a Swift callee's printed result type puts the whole result.
    enum CallResultBank: Sendable, Equatable {
        case integer, floating, scalarFloating(bits: Int), notOneRegister, unknown
        /// A struct whose whole value is one 8-byte integer field, down a
        /// path of such wrappers: x0 is that field of the result.
        case integerField(path: String)
        /// The same for one floating-point field of `bits`, in v0.
        case floatingField(path: String, bits: Int)

        var isFloating: Bool {
            switch self {
            case .floating, .scalarFloating, .floatingField: true
            default: false
            }
        }

        /// What x0 holds after the call at `site`.
        func integerValue(at site: UInt64) -> AbstractValue {
            switch self {
            case .floating, .scalarFloating, .floatingField: .unknown
            case .integerField(let path): .unary(.resultField(path), .callResult(site))
            case .integer, .notOneRegister, .unknown: .callResult(site)
            }
        }

        func floatingValue(at site: UInt64) -> AbstractValue? {
            switch self {
            case .floatingField(let path, let bits):
                guard [16, 32, 64].contains(bits) else { return .unknown }
                return .unary(.floatResult(bits: bits, upperZero: bits == 64),
                              .unary(.resultField(path), .callResult(site)))
            case .scalarFloating(let bits):
                guard [16, 32, 64].contains(bits) else { return .unknown }
                // The ABI promises the scalar, not zeroes in unused upper bits.
                return .unary(.floatResult(bits: bits, upperZero: bits == 64), .callResult(site))
            case .floating: return .callResult(site)
            default: return nil
            }
        }
    }
    /// For a callee whose Swift signature names its result: x0 alone, v0
    /// alone, or neither one register (a struct's words, a payload enum, a
    /// generic value). `.unknown` claims nothing.
    var callResultBank: (@Sendable (_ callee: String) -> CallResultBank)?
    /// The name `.genericMetadata` carries for the metadata of a method's
    /// own generic `Self`.
    static let selfMetadataName = "Self"
    /// The words of an opaque existential container that hold witness
    /// tables: +0x20 for one protocol, then one more per protocol of a
    /// composition, up to eight.
    static let existentialTableWords = 0x20 ..< 0x60
    /// Self's type parameters by the byte offset of each one's metadata in
    /// Self's metadata (`VTableIndex.valueGenericParameters`), for a load
    /// through a seeded `Self`.
    var selfMetadataArguments: [Int: String] = [:]
    /// The general register an entry receives its typed-error buffer in
    /// (`AbstractValue.typedErrorBuffer`), where that is proven.
    var typedErrorBufferRegister: Int?

    /// Call sites whose callee is `swift_task_alloc`, for a pass that traces
    /// a funclet before its calls are named.
    var taskAllocationSites: Set<UInt64> = []

    /// The size of the function's own async context, from its async
    /// function pointer record: a write inside it cannot reach another
    /// allocation, the child context included.
    var ownContextSize: Int?

    /// Whether x21 on entry is the caller's armed error register: the
    /// function's own signature throws.
    var entryArmsErrorRegister = false

    private func seedingTypedErrorBuffer(_ state: State) -> State {
        var state = state
        if entryArmsErrorRegister { state[.x(21)] = .armedErrorRegister }
        if let register = typedErrorBufferRegister { state[.x(register)] = .typedErrorBuffer }
        for (register, element) in tupleResultBufferElements.enumerated() {
            state[.x(register)] = .tupleResultBuffer(element: element)
        }
        return state
    }
    /// The tuple element for each proven leading destination register,
    /// starting at x0. The element index need not equal the register index.
    var tupleResultBufferElements: [Int] = []

    public init(calleeConventions: [UInt64: CalleeResultConvention] = [:], asyncContextSlots: [Int: AbstractValue] = [:],
                entryHasResultBuffer: Bool = true) {
        self.calleeConventions = calleeConventions
        self.asyncContextSlots = asyncContextSlots
        self.entryHasResultBuffer = entryHasResultBuffer
    }

    /// A place the tracer keeps a fact: a register, a frame, context or
    /// result-buffer word, the flags, or a marker. These were string keys
    /// (`"x3"`, `"stack@-16"`); hashing, building and re-parsing them was
    /// about half the tracer's time (docs/IR.md, step 3). `description` is
    /// the former spelling.
    enum Location: Hashable, Sendable, CustomStringConvertible {
        case x(Int)
        case v(Int)
        case sp
        case zero
        case nzcv
        case otherRegister(Int)
        /// A frame word by offset, its stored width, and the copy of a store
        /// at or above sp kept as a possible outgoing stack argument.
        case stack(Int64)
        case stackWidth(Int64)
        /// The register file that stored a frame word: `.immediate(0)` a
        /// general register, `.immediate(bits)` a float register of that
        /// width. Absent, the store is not known (an entry argument, a copy).
        case stackFile(Int64)
        case outgoing(Int64)
        /// A word of the function's own async context, by byte offset.
        case contextSlot(Int)
        /// The awaited callee's context's first word: its parent.
        case calleeParent
        /// A store through the incoming x8 (`resultKey`), and the
        /// whole-buffer and poison markers. `bytes` is an access width, and
        /// `Int32` keeps the key at 16 bytes, the size of the string keys.
        case result(offset: Int, bytes: Int32)
        case resultWhole
        case resultPoison
        /// Some result contents have been observed on a predecessor path.
        case resultTracked
        case flags
        case flagsWidth
        /// x20 was written since the last call (see `selfFreshKey`).
        case selfFresh
        /// The escape markers (see "Escaped frame memory").
        case frameEscaped(Int64)
        case frameBelow(Int64)
        case frameEscapedAll
        /// sp was moved below offset k by a non-constant amount: `frame(k) - n`
        /// there is a dynamic allocation, not a pointer back into the frame.
        case frameDynamic(Int64)
        /// The size x9 held at a `___chkstk_darwin` call, while no call or
        /// memory write since can have changed what a load of it reads.
        case probedSize
        /// sp's value right after a probed allocation moved it from the
        /// exact frame offset k: `frame(k) - size`, kept while sp holds it.
        case probedAllocation
        case contextEscaped(Int64)
        case calleeContextEscaped
        /// Latent MAY origin of an opaque call result, not an escaped address.
        /// Payload: a signed lower bound's bits, or explicit unknown for all.
        case projectedFrameOrigin(UInt64)

        init(_ register: PhysReg) {
            switch register.kind {
            case .gpr: self = .x(register.number)
            case .vector: self = .v(register.number)
            case .stackPointer: self = .sp
            case .zero: self = .zero
            case .nzcv: self = .nzcv
            case .other: self = .otherRegister(register.number)
            }
        }

        /// A register or frame word spelled as the entry-convention seeds
        /// spell it (`x2`, `v0`, `sp`, `stack@16`).
        init?(key: String) {
            if key == "sp" { self = .sp; return }
            if key.hasPrefix("stack@") {
                guard let offset = Int64(key.dropFirst("stack@".count)) else { return nil }
                self = .stack(offset)
                return
            }
            guard let first = key.first, first == "x" || first == "v", key.count > 1,
                  key.dropFirst().allSatisfy(\.isNumber), let number = Int(key.dropFirst())
            else { return nil }
            self = first == "x" ? .x(number) : .v(number)
        }

        var description: String {
            switch self {
            case .x(let n): "x\(n)"
            case .v(let n): "v\(n)"
            case .sp: "sp"
            case .zero: "xzr"
            case .nzcv: "nzcv"
            case .otherRegister(let n): "reg\(n)"
            case .stack(let k): "stack@\(k)"
            case .stackWidth(let k): "stack-width@\(k)"
            case .stackFile(let k): "stack-file@\(k)"
            case .outgoing(let k): "outgoing@\(k)"
            case .contextSlot(let k): "ownctx@\(k)"
            case .calleeParent: "callee-context.parent"
            case .result(let offset, let bytes): "result@\(offset)/\(bytes)"
            case .resultWhole: "result.whole"
            case .resultPoison: "result.poison"
            case .resultTracked: "result.tracked"
            case .flags: "nzcv.flags"
            case .flagsWidth: "nzcv.width"
            case .selfFresh: "swiftself.fresh"
            case .frameEscaped(let k): "frame.escaped@\(k)"
            case .frameBelow(let k): "frame.below@\(k)"
            case .frameEscapedAll: "frame.escaped"
            case .frameDynamic(let k): "frame.dynamic@\(k)"
            case .probedSize: "stack.probed-size"
            case .probedAllocation: "stack.probed-allocation"
            case .contextEscaped(let k): "context.escaped@\(k)"
            case .calleeContextEscaped: "callee-context.escaped"
            case .projectedFrameOrigin(let site): "projection-frame@\(String(site, radix: 16))"
            }
        }

        /// Physical-register identities are distinct from reconstructed flags.
        /// Preserve all raw associated numbers, including manually seeded keys.
        var isMachineRegister: Bool {
            switch self {
            case .x, .v, .sp, .zero, .nzcv, .otherRegister: true
            default: false
            }
        }

        /// A general or vector register named by number (`x3`, `v0`).
        var isNumberedRegister: Bool {
            switch self {
            case .x, .v: true
            default: false
            }
        }
    }

    /// A projection can return its container or a payload at a nonnegative
    /// offset from its first word. This is a MAY write footprint, never a
    /// source value or an identity-return/arity contract.
    enum ProjectedFrameOrigin: Equatable {
        case atOrAbove(Int64), whole

        init?(_ payload: AbstractValue?) {
            switch payload {
            case .immediate(let bits)?: self = .atOrAbove(Int64(bitPattern: bits))
            case .unknown?: self = .whole
            default: return nil
            }
        }
        var payload: AbstractValue {
            switch self {
            case .atOrAbove(let lower): .immediate(UInt64(bitPattern: lower))
            case .whole: .unknown
            }
        }
        func union(_ other: Self) -> Self {
            switch (self, other) {
            case (.whole, _), (_, .whole): .whole
            case (.atOrAbove(let a), .atOrAbove(let b)): .atOrAbove(min(a, b))
            }
        }
        var writeEffect: FrameMemoryEffect {
            switch self {
            case .atOrAbove(let lower): FrameMemoryEffect(.atOrAbove(lower), arithmetic: .checked)
            case .whole: FrameMemoryEffect(arithmetic: .checked, everything: true)
            }
        }
    }

    /// Registers/other spaces and one shared owner of current-frame facts.
    /// The compatibility projection is lazy; no frame entries live in `other`.
    struct State: Equatable, Sequence, ExpressibleByDictionaryLiteral {
        typealias Element = (key: Location, value: AbstractValue)
        private var other: [Location: AbstractValue] = [:]
        fileprivate var nonRegisterEntries: [Location: AbstractValue] { other }
        var registerFacts = TraceFrameRegisterFacts()
        var frame = FrameFacts<TraceFrameFact>()
        var reach = TraceFrameReach()
        init() {}
        init(dictionaryLiteral elements: (Location, AbstractValue)...) {
            for (key, value) in elements { self[key] = value }
        }
        private static func component(_ key: Location) -> (Int64, FrameFactField)? {
            switch key {
            case .stack(let offset): return (offset, .value)
            case .stackWidth(let offset): return (offset, .width)
            case .stackFile(let offset): return (offset, .bank)
            case .outgoing(let offset): return (offset, .outgoing)
            default: return nil
            }
        }
        private static func location(_ offset: Int64, _ field: FrameFactField) -> Location {
            switch field {
            case .value: return .stack(offset)
            case .width: return .stackWidth(offset)
            case .bank: return .stackFile(offset)
            case .outgoing: return .outgoing(offset)
            }
        }
        private static func reachKey(_ key: Location) -> TraceReachKey? {
            switch key {
            case .frameEscaped(let offset): return .point(offset)
            case .frameBelow(let bound): return .below(bound)
            case .frameEscapedAll: return .all
            case .frameDynamic(let bound): return .dynamic(bound)
            default: return nil
            }
        }
        private static func reachLocation(_ key: TraceReachKey) -> Location {
            switch key {
            case .point(let offset): return .frameEscaped(offset)
            case .below(let bound): return .frameBelow(bound)
            case .all: return .frameEscapedAll
            case .dynamic(let bound): return .frameDynamic(bound)
            }
        }
        subscript(_ key: Location) -> AbstractValue? {
            get {
                if let (offset, field) = Self.component(key) { return frame[offset, field] }
                if let marker = Self.reachKey(key) { return reach[marker] }
                return key.isMachineRegister ? registerFacts[key] : other[key]
            }
            set {
                if let (offset, field) = Self.component(key) { frame[offset, field] = newValue }
                else if let marker = Self.reachKey(key) { reach[marker] = newValue }
                else if key.isMachineRegister { registerFacts[key] = newValue }
                else { other[key] = newValue }
            }
        }
        func projectedOrigin(at site: UInt64) -> ProjectedFrameOrigin? {
            ProjectedFrameOrigin(self[.projectedFrameOrigin(site)])
        }
        mutating func keepProjectedOrigin(_ origin: ProjectedFrameOrigin, at site: UInt64) {
            self[.projectedFrameOrigin(site)] = (projectedOrigin(at: site)?.union(origin) ?? origin).payload
        }
        var count: Int { other.count + registerFacts.exactCount + frame.componentCount + reach.logicalCount }
        var isEmpty: Bool { count == 0 }
        mutating func removeAll() { other.removeAll(); registerFacts.reset(); frame.removeAll(); reach.reset() }
        func intersecting(with state: State) -> State {
            var result = State()
            result.other = other.filter { state.other[$0.key] == $0.value }
            result.registerFacts = registerFacts.intersectingExact(with: state.registerFacts)
            result.frame = frame.intersecting(with: state.frame)
            result.reach = reach.equalPayloadIntersection(state.reach)
            return result
        }
        func filter(_ predicate: (Element) throws -> Bool) rethrows -> State {
            var result = State()
            for element in self {
                if try predicate(element) { result[element.key] = element.value }
            }
            return result
        }
        struct Iterator: IteratorProtocol {
            private var registers: Dictionary<Location, AbstractValue>.Iterator
            private var other: Dictionary<Location, AbstractValue>.Iterator
            private var frame: FrameFacts<TraceFrameFact>.ComponentIterator
            private var reach: TraceReachStorage.Entries.Iterator
            init(_ state: State) {
                registers = state.registerFacts.exactValues.makeIterator()
                other = state.other.makeIterator()
                frame = state.frame.components.makeIterator()
                reach = state.reach.entries.makeIterator()
            }
            mutating func next() -> Element? {
                if let item = registers.next() { return item }
                if let item = other.next() { return item }
                if let item = frame.next() { return (State.location(item.offset, item.field), item.value) }
                if let item = reach.next() { return (State.reachLocation(item.key), item.payload) }
                return nil
            }
        }
        func makeIterator() -> Iterator { Iterator(self) }
        struct Keys: Sequence {
            let state: State
            struct Iterator: IteratorProtocol {
                var base: State.Iterator
                mutating func next() -> Location? { base.next()?.key }
            }
            func makeIterator() -> Iterator { Iterator(base: state.makeIterator()) }
        }
        struct Values: Sequence {
            let state: State
            struct Iterator: IteratorProtocol {
                var base: State.Iterator
                mutating func next() -> AbstractValue? { base.next()?.value }
            }
            func makeIterator() -> Iterator { Iterator(base: state.makeIterator()) }
        }
        var keys: Keys { Keys(state: self) }
        var values: Values { Values(state: self) }
    }

    /// What a call's immutable contracts prove, whatever the register state. The
    /// tracer revisits each call on every fixpoint lap and in every later
    /// pass; parsing the name out of the annotation each time was a quarter
    /// of call transfer on Clarc, so `analyze` builds these once per call.
    struct CallFacts: Sendable {
        let callee: String
        /// False for a call to an in-image function whose name may be a
        /// library function's: the tables kept by name are no evidence for it.
        let knownArityApplies: Bool
        let namedABIContract: Bool
        /// Reads through the frame addresses it receives and never writes them.
        let readsOnly: Bool
        /// Writes no field of any object: a retain, or an exclusivity
        /// access marker. A release is not one, since the deinit it can run
        /// may write anything.
        let writesNoFields: Bool
        /// The registers that may hand the callee a pointer: the parameters of
        /// a runtime entry point with a fixed C arity, anything else's x0–x8
        /// and x20, and x22 for a callee whose own signature is `async`
        /// (`takesAsyncContext`).
        let passedRegisters: [Location]
        /// The callee's printed signature carries the `async` effect, so it
        /// takes its context in x22 (`swiftasync`). The storage x22 points at
        /// is the callee's to write, whether it is an allocated context or
        /// the caller's frame. An `async` inside a parameter or result type
        /// is not the callee's effect, and a callee with no signature has no
        /// such role: for both x22 stays callee-saved state.
        let takesAsyncContext: Bool
        let passesNoStackArguments: Bool
        /// The demangled name carries ` throws`.
        let throwsByName: Bool
        /// The signature prints a thrown type (`throws(E)`): a concrete or
        /// generic error, which comes back in x0 or through a buffer, with
        /// x21 only the flag. Plain `throws` returns the error in x21.
        let throwsTypedError: Bool
        /// The callee's own signature is plain `throws` (or throws an
        /// existential error) and it is not async: its error, if any, is
        /// the box it leaves in x21.
        let throwsUntypedError: Bool
        let provablyDoesNotThrow: Bool
        /// A runtime call that returns its x0 argument (`objc_retain`).
        let returnsArgument: Bool
        /// A destroying `deinit`: it returns the object it took in x20.
        let returnsReceiver: Bool
        /// `objc_retain_xN`: the register it retains and returns.
        let retainedRegister: Int?
        let allocatesArray: Bool
        /// A Swift signature returning `()`, or a setter.
        let returnsVoidByName: Bool
        /// A Swift signature whose result is `Never`: the callee has no
        /// success value. The result, not the thrown type: `throws(Never)
        /// -> Int` returns an Int.
        let returnsNeverByName: Bool
        let hasTupleResult: Bool
        /// A Swift signature returning a String (or `String?`), whose second
        /// word comes back in x1.
        let returnsString: Bool
        /// What the SDK declares a C function returns (`SDKCPrototypes`):
        /// `v`, `i`, `f`, `d`, or `s` for a value no one register holds.
        /// Nil for a type the table could not classify.
        let cResult: Character?

        init(_ insn: Instruction) {
            self.init(callee: DisassembledFunction.calleeName(of: insn) ?? "",
                      arcIdentityContract: insn.facts.arcIdentityContract, bodyPreservesSwiftError: insn.facts.bodyPreservesSwiftError,
                      nonThrowingABIContract: insn.facts.nonThrowingABIContract, namedABIContract: insn.facts.namedABIContract, bodyProjectsBoxedExistential: insn.facts.bodyProjectsBoxedExistential)
        }

        /// `knownArityApplies` is false for a call to an in-image function,
        /// whose name may be a library function's without its arity.
        init(callee: String, knownArityApplies: Bool = true, arcIdentityContract: Bool = false, bodyPreservesSwiftError: Bool = false,
             nonThrowingABIContract: Bool = false, namedABIContract: Bool = false, bodyProjectsBoxedExistential: Bool = false) {
            self.callee = callee
            let applies = knownArityApplies
                && (!DisassembledFunction.isARCReferenceHelper(callee) || arcIdentityContract)
            self.knownArityApplies = applies
            let namedABI = DisassembledFunction.isARCReferenceHelper(callee) ? arcIdentityContract : namedABIContract
            self.namedABIContract = namedABI
            readsOnly = bodyProjectsBoxedExistential
            let knownArity = applies ? DisassembledFunction.knownCArity(of: callee, namedABIContract: namedABI) : nil
            let asyncSignature = callee.contains(" async")
                && DisassembledFunction.splitSignature(callee)?.isAsync == true
            takesAsyncContext = asyncSignature
            var unboundedInputs: [Location] = [.x(0), .x(1), .x(2), .x(3), .x(4), .x(5), .x(6), .x(7), .x(8), .x(20)]
            if asyncSignature { unboundedInputs.append(.x(22)) }
            passedRegisters = knownArity.map { arity in
                (0..<arity).map { Location.x($0) }
                    + (SwiftIntrinsicSignatures.resultThroughX8.contains(callee) ? [Location.x(8)] : [])
            } ?? unboundedInputs
            passesNoStackArguments = applies && ValueTracer.passesNoStackArguments(callee, namedABIContract: namedABI)
            throwsByName = callee.contains(" throws")
            throwsTypedError = DisassembledFunction.splitSignature(callee)?.thrownType
                .map { !Self.existentialErrorTypes.contains($0) } ?? false
            throwsUntypedError = !throwsTypedError && !asyncSignature
                && DisassembledFunction.splitSignature(callee)?.isThrowing == true
            provablyDoesNotThrow = bodyPreservesSwiftError || ((!DisassembledFunction.isARCReferenceHelper(callee) || arcIdentityContract)
                && (ValueTracer.hasNonThrowingLanguageContract(callee)
                    || ((nonThrowingABIContract || arcIdentityContract)
                        && ValueTracer.hasKnownNonThrowingABIName(callee))))
            let runtimeName = callee.hasPrefix("_") ? String(callee.dropFirst()) : callee
            returnsArgument = applies && arcIdentityContract && DisassembledFunction.returnsItsArgument(callee)
            retainedRegister = applies && arcIdentityContract ? ValueTracer.retainedRegister(runtimeName) : nil
            returnsReceiver = DisassembledFunction.isDestroyingDeinit(callee)
            // The name's contract is the library function's. A function
            // that only shares the name (`swift_endAccess` defined in the
            // image and writing a field) has none: across a call to one,
            // `c.n &- old` read `(arg0.n - arg0.n)`.
            writesNoFields = readsOnly || (applies && (retainedRegister != nil
                || (namedABI && ValueTracer.fieldPreservingRuntimeCalls.contains(runtimeName))))
            allocatesArray = DisassembledFunction.isArrayLiteralIntrinsic(callee, "_allocateUninitializedArray")
            returnsVoidByName = DisassembledFunction.splitSignature(callee)?.result == "()"
                || DisassembledFunction.swiftAccessorProperty(callee)?.isGetter == false
                || ValueTracer.voidRuntimeCalls.contains(runtimeName)
            returnsNeverByName = DisassembledFunction.splitSignature(callee)
                .map { $0.result == "Swift.Never" || $0.result == "Never" } ?? false
            hasTupleResult = DisassembledFunction.hasTupleResult(callee)
            // A getter prints its type after ` : `, with no arrow:
            // `CustomStringConvertible.description.getter : Swift.String`.
            let getterType = DisassembledFunction.swiftAccessorProperty(callee)?.isGetter == true
                ? callee.range(of: ".getter : ").map { String(callee[$0.upperBound...]) } : nil
            returnsString = (DisassembledFunction.splitSignature(callee)?.result ?? getterType)
                .map { Disassembler.twoWordStringTypes.contains($0) } ?? false
            cResult = applies ? Self.result(of: DisassembledFunction.cPrototype(of: callee, namedABIContract: namedABI)) : nil
        }

        /// Spellings of the untyped error: thrown as one of these, the error
        /// is the box in x21.
        static let existentialErrorTypes: Set<String> = ["any Swift.Error", "Swift.Error", "Error", "any Error"]

        /// A declaration's result, or nil for one the table could not
        /// classify (`x`), which claims nothing about x0 or v0.
        static func result(of prototype: DisassembledFunction.CPrototype?) -> Character? {
            guard let result = prototype?.result, result != "x" else { return nil }
            return result
        }
    }

    /// Runtime entry points that return nothing, so x0 after a call to one is
    /// whatever the callee left: swift/include/swift/Runtime/Error.h:71
    /// `swift_willThrow` and :116 `swift_willThrowTypedImpl`, and
    /// Concurrency.h:1137 `swift_job_run`, all `void`. As a value,
    /// `swift_willThrow`'s x0 joined the normal return: `return ((arg0 < 0) ?
    /// r1 : …)` with `r1 = swift_willThrow(r0)` (`throwselect.swift`).
    static let voidRuntimeCalls: Set<String> = ["swift_willThrow", "swift_willThrowTypedImpl", "swift_job_run"]

    /// `CallFacts` per callee name and ABI provenance for one run. A trusted
    /// runtime call must never donate its facts to a same-named foreign call.
    /// A few thousand names serve a hundred thousand calls
    /// (Clarc: 5,636 for 103,776).
    final class CallFactsCache: Sendable {
        private struct Key: Hashable {
            let callee: String
            let arcIdentityContract: Bool
            let bodyPreservesSwiftError: Bool
            let nonThrowingABIContract: Bool
            let namedABIContract: Bool
            let bodyProjectsBoxedExistential: Bool
        }
        private let store = Mutex<[Key: CallFacts]>([:])

        func facts(for callee: String, arcIdentityContract: Bool = false, bodyPreservesSwiftError: Bool = false,
                   nonThrowingABIContract: Bool = false, namedABIContract: Bool = false, bodyProjectsBoxedExistential: Bool = false) -> CallFacts {
            let key = Key(callee: callee, arcIdentityContract: arcIdentityContract, bodyPreservesSwiftError: bodyPreservesSwiftError,
                          nonThrowingABIContract: nonThrowingABIContract, namedABIContract: namedABIContract, bodyProjectsBoxedExistential: bodyProjectsBoxedExistential)
            if let hit = store.withLock({ $0[key] }) { return hit }
            let facts = CallFacts(callee: callee, arcIdentityContract: arcIdentityContract, bodyPreservesSwiftError: bodyPreservesSwiftError,
                                  nonThrowingABIContract: nonThrowingABIContract, namedABIContract: namedABIContract, bodyProjectsBoxedExistential: bodyProjectsBoxedExistential)
            store.withLock { $0[key] = facts }
            return facts
        }
    }

    /// Shared by the tracers of one run; without it each `analyze` derives
    /// its calls' facts itself.
    var callFactsCache: CallFactsCache?

    /// What the analysed function's own instructions fix, independent of any
    /// register state: computed once per `analyze` and handed to every
    /// transfer.
    struct FunctionFacts: Sendable {
        var frame = FrameLayout()
        var calls: [UInt64: CallFacts] = [:]

        init() {}

        init(_ function: DisassembledFunction, cache: CallFactsCache?, inImageTargets: Set<UInt64> = []) {
            frame = ValueTracer.frameLayout(function.instructions)
            for insn in function.instructions where insn.controlFlow == .call {
                let callee = DisassembledFunction.calleeName(of: insn) ?? ""
                if let target = insn.branchTarget, inImageTargets.contains(target), !DisassembledFunction.hasNamedABIContract(insn) {
                    calls[insn.address] = CallFacts(callee: callee, knownArityApplies: false,
                                                  arcIdentityContract: insn.facts.arcIdentityContract, bodyPreservesSwiftError: insn.facts.bodyPreservesSwiftError,
                                                  nonThrowingABIContract: insn.facts.nonThrowingABIContract, namedABIContract: insn.facts.namedABIContract, bodyProjectsBoxedExistential: insn.facts.bodyProjectsBoxedExistential)
                } else {
                    calls[insn.address] = cache?.facts(for: callee, arcIdentityContract: insn.facts.arcIdentityContract, bodyPreservesSwiftError: insn.facts.bodyPreservesSwiftError,
                                                       nonThrowingABIContract: insn.facts.nonThrowingABIContract, namedABIContract: insn.facts.namedABIContract, bodyProjectsBoxedExistential: insn.facts.bodyProjectsBoxedExistential)
                        ?? CallFacts(insn)
                }
            }
        }

        func call(_ insn: Instruction) -> CallFacts { calls[insn.address] ?? CallFacts(insn) }
    }

    /// Entry state: `sp` anchors the frame at offset 0. Receiver/argument
    /// registers are seeded only when runtime or Swift metadata establishes the
    /// method convention for this exact implementation address.
    /// The registers `entry` seeds before the first instruction, in register
    /// order, for the `analysis.entry` probe.
    static func entrySeeds(_ entry: MethodEntryConvention?, floatWidths: [String: Int] = [:],
                           entryHasResultBuffer: Bool = true) -> [(register: String, value: AbstractValue)] {
        initialState(entry: entry, floatWidths: floatWidths, entryHasResultBuffer: entryHasResultBuffer).compactMap { element -> (Int, String, AbstractValue)? in
            switch element.key {
            case .x(let n): (n, "x\(n)", element.value)
            case .v(let n): (100 + n, "v\(n)", element.value)
            default: nil
            }
        }.sorted { $0.0 < $1.0 }.map { ($0.1, $0.2) }
    }

    private static func initialState(entry: MethodEntryConvention?, asyncContextSlots: [Int: AbstractValue] = [:],
                                     floatWidths: [String: Int] = [:], entryHasResultBuffer: Bool = true) -> State {
        // The ordinary ABI reserves x8 for an indirect result. Machine
        // fragments need not use that ABI: their incoming x8 can be data.
        var state: State = [.sp: .frame(0)]
        if entryHasResultBuffer { state[.x(8)] = .indirectResultPointer }
        switch entry {
        case .swiftInstance(let scalarArguments, let existentialTables, let genericMetadata, let genericWitnessTables):
            state[.x(20)] = .selfPointer
            for (register, name) in genericMetadata { if let location = Location(key: register) { state[location] = .genericMetadata(name) } }
            for (register, index) in genericWitnessTables {
                if let location = Location(key: register) { state[location] = .genericWitnessTable(index) }
            }
            // Parameters occupy x0…/v0… independently of the `self` register
            // (x20), so an instance method's scalar arguments are seeded the same
            // way a free function's are.
            for (register, argument) in scalarArguments { if let location = Location(key: register) { state[location] = .argument(argument) } }
            for (register, argument) in existentialTables {
                if let location = Location(key: register) { state[location] = .existentialWitnessTable(argument: argument) }
            }
        case .objectiveC(let argumentCount, let typed), .objectiveCInitializer(let argumentCount, let typed):
            state[.x(0)] = .selfPointer
            // Metadata-typed locations: integer arguments in x2…, floating-point
            // ones in v0… on an independent counter, the rest on the entry stack
            // (only full 8-byte slots are supplied). A Double argument made every
            // later integer argument read one register early in the positional
            // layout below. An empty map seeds nothing: the layout is unproven.
            if let typed {
                for (location, argument) in typed {
                    if let location = Location(key: location) { state[location] = .argument(argument) }
                }
                break
            }
            // Untyped (an entry recovered from a symbol name): the all-integer
            // layout.
            // AAPCS64 has six argument registers left after self/_cmd. Further
            // ObjC arguments are stack-passed and intentionally remain unknown.
            for argument in 0 ..< min(max(argumentCount, 0), 6) {
                state[.x(argument + 2)] = .argument(argument)
            }
            // For ordinary integer/pointer Objective-C parameters, AAPCS64
            // spills explicit arguments after x7 into consecutive 8-byte slots
            // at the entry stack pointer. Aggregate/vector ABI cases remain a
            // deliberate limitation, but this recovers the overwhelmingly
            // common long selector signatures found in Apple frameworks.
            for argument in 6 ..< max(6, min(max(argumentCount, 0), 32)) {
                state[Self.stackKey(Int64(argument - 6) * 8)] = .argument(argument)
            }
        case .swiftFunction(let scalarArguments, let genericMetadata, let genericWitnessTables, let existentialTables, let argumentFields):
            // A struct parameter passed as its fields: each register holds
            // one field's value, `arg<n>.field` ([argument, offset]).
            for (register, field) in argumentFields where field.count == 2 {
                if let location = Location(key: register) { state[location] = .argumentField(argument: field[0], offset: field[1]) }
            }
            // No `self`/`_cmd` prefix: a Swift function's integer arguments occupy
            // x0…, its floating-point ones v0…. A proven all-scalar signature
            // never spills, so there is nothing past the eighth of each to recover.
            for (register, argument) in scalarArguments { if let location = Location(key: register) { state[location] = .argument(argument) } }
            for (register, name) in genericMetadata { if let location = Location(key: register) { state[location] = .genericMetadata(name) } }
            for (register, index) in genericWitnessTables {
                if let location = Location(key: register) ?? Self.incomingStackLocation(key: register) {
                    state[location] = .genericWitnessTable(index)
                }
            }
            for (register, argument) in existentialTables {
                if let location = Location(key: register) { state[location] = .existentialWitnessTable(argument: argument) }
            }
        case .swiftValueInstance(let seededRegisters):
            // `self` (and HFA parameters) arrive decomposed across SIMD registers;
            // each holds a field's value directly, so they read as `self.field` /
            // `arg<n>.field` with no x20 pointer.
            for (register, value) in seededRegisters { if let location = Location(key: register) { state[location] = value } }
        case .asyncFunclet(let base, let seededRegisters):
            state = initialState(entry: base, asyncContextSlots: asyncContextSlots, entryHasResultBuffer: entryHasResultBuffer)
            for (register, value) in seededRegisters { if let location = Location(key: register) { state[location] = value } }
            // ABI facts and entry seeds are mutable memory facts. They must
            // participate in the same invalidation and intersection as stores.
            state[contextSlotKey(8)] = .asyncResumeParent
            if seededRegisters.values.contains(.asyncCalleeContext) {
                state[calleeParentKey] = .asyncContext
            }
            for (offset, value) in asyncContextSlots {
                state[contextSlotKey(offset)] = value == .unknown ? nil : value
            }
        case nil:
            break
        }
        for (key, bits) in floatWidths {
            guard let location = Location(key: key), case .v(let number) = location,
                  (0..<32).contains(number), key == "v\(number)",
                  let value = state[location], value != .unknown else { continue }
            state[location] = [16, 32, 64].contains(bits)
                ? .unary(.floatResult(bits: bits, upperZero: bits == 64), value) : .unknown
        }
        return state
    }

    /// Map of call-instruction address → the values reaching that call.
    /// Calls where nothing could be inferred are omitted.
    ///
    /// A forward data-flow fixpoint over the CFG carries values across basic
    /// blocks (e.g. callee-saved x19–x28 holding `self`/locals), so an argument
    /// set before a branch is still recovered at a call after it.
    /// Recover call sites and `self` field accesses in one pass.
    ///
    /// - Parameter hasSelf: seed x20 with `self`. Pass true ONLY when the
    ///   function is known to be an instance method of a known type — see
    ///   `AbstractValue.selfPointer`.
    public func analyze(_ function: DisassembledFunction, hasSelf: Bool = false) -> FunctionAnalysis {
        analyze(function, entry: hasSelf ? .swiftInstance(scalarArguments: [:]) : nil)
    }

    /// Analyze with a metadata-proven Swift or Objective-C method entry state.
    public func analyze(
        _ function: DisassembledFunction,
        entry: MethodEntryConvention?
    ) -> FunctionAnalysis {
        analyze(function, entry: entry, cfg: function.controlFlowGraph)
    }

    /// Analyze using the graph owned by the current per-function pipeline.
    /// Materialize current instruction values, including newly attached facts;
    /// only topology is shared across enrichment rebuilds.
    func analyze(
        _ function: DisassembledFunction,
        entry: MethodEntryConvention?,
        cfg: FunctionCFG
    ) -> FunctionAnalysis {
        let blocks = expandingInlinedPrefixes(cfg.basicBlocks(of: function, consumer: "value-tracer"))
        return analyze(function, entry: entry, blocks: blocks)
    }

    /// Repeat semantic dataflow without duplicate claims. Prepare the current
    /// block view before muting so graph construction and use remain observable.
    func reanalyze(
        _ function: DisassembledFunction,
        entry: MethodEntryConvention?,
        cfg: FunctionCFG
    ) -> FunctionAnalysis {
        let blocks = expandingInlinedPrefixes(cfg.basicBlocks(of: function, consumer: "resolved-setter-retrace"))
        return Probe.muted { analyze(function, entry: entry, blocks: blocks) }
    }

    private func analyze(
        _ function: DisassembledFunction,
        entry: MethodEntryConvention?,
        blocks: [BasicBlock]
    ) -> FunctionAnalysis {
        guard !blocks.isEmpty else { return FunctionAnalysis() }
        let blockByStart = Dictionary(blocks.map { ($0.startAddress, $0) }, uniquingKeysWith: { a, _ in a })
        // The frame layout reads the function's own instructions: an address
        // a fragment takes is a boundary it misses, which only widens what an
        // escape forgets.
        let facts = FunctionFacts(function, cache: callFactsCache, inImageTargets: inImageCallTargets)

        var predecessors: [UInt64: [UInt64]] = [:]
        for block in blocks {
            for successor in block.successors where blockByStart[successor] != nil {
                predecessors[successor, default: []].append(block.startAddress)
            }
        }

        // Blocks the entry or a block without predecessors (a landing pad)
        // reaches over modelled edges. Anything else runs only through an
        // edge the CFG does not model, so, like a landing pad, it starts
        // from nothing every time.
        var reached: Set<UInt64> = [function.startAddress]
        var reachWork = [function.startAddress] + blocks.map(\.startAddress).filter { predecessors[$0] == nil }
        reached.formUnion(reachWork)
        while let next = reachWork.popLast() {
            for successor in blockByStart[next]?.successors ?? [] where blockByStart[successor] != nil {
                if reached.insert(successor).inserted { reachWork.append(successor) }
            }
        }

        // Forward fixpoint: block entry state = meet of predecessors' exit states.
        var inState: [UInt64: State] = [:]
        var escapeMarkers: [UInt64: State] = [:]
        var outState: [UInt64: State] = [:]
        // Per block that ends in `cbz`/`cbnz` on a register it spilled to an
        // exact frame slot with nothing writing either since: the edge where
        // that register is zero, on which the slot is zero too.
        var zeroEdges: [UInt64: ZeroEdge] = [:]
        // Per block that calls a function not proven non-throwing and
        // closes on a test of x21: the edge the error takes. It depends on
        // the instructions alone, so it is fixed before the first lap;
        // whether it holds for a callee with no typed `throws` is read
        // from the state on the edge (`errorEdgeHolds`).
        var errorEdges = Dictionary(blocks.compactMap { block in
            Self.errorEdge(of: block, facts: facts).map { (block.startAddress, $0) }
        }, uniquingKeysWith: { first, _ in first })
        // An await-return funclet of a typed-throwing callee: the edge its
        // x20 test sends the thrown outcome down, where x0 and its copies
        // are not the awaited result.
        if case .asyncFunclet(_, let seeds)? = entry, case .awaitThrew(let ordinal)? = seeds["x20"],
           let outcome = Self.awaitOutcomeBranch(in: function.instructions),
           let block = blocks.first(where: { $0.instructions.last?.address == outcome.branch }) {
            errorEdges[block.startAddress] = ErrorEdge(result: .awaitResult(ordinal), successor: outcome.thrown)
        }
        var worklist = blocks.map(\.startAddress)
        var queued = Set(worklist)
        var iterations = 0
        let cap = blocks.count * iterationsPerBlock + 16 // safety bound
        // Facts held across the stored block states. A function with
        // thousands of blocks and thousands of live frame words holds their
        // product: `WebKit::WebPreferences::features()` reached 50M facts
        // and 3.5 GB.
        var heldFacts = 0
        while let addr = worklist.first {
            worklist.removeFirst()
            queued.remove(addr)
            iterations += 1
            if iterations > cap {
                // The states are not a fixpoint: a block whose predecessors
                // were not all revisited holds an optimistic meet, and the
                // snapshot pass would replay it as proof. Claim nothing.
                Probe.record(.tracerFixpointCap, ["blocks": .int(blocks.count), "cap": .int(cap)])
                var nothing = FunctionAnalysis()
                nothing.abandoned = "fixpoint cap"
                return nothing
            }
            guard let block = blockByStart[addr] else { continue }
            let preds = predecessors[addr] ?? []
            // Only the function's entry receives the caller's ABI state. A block
            // with no predecessor may be an exception landing pad: its x0 is the
            // exception and its frame is the prologue's, not the entry's, so it
            // starts with nothing proven. And the entry keeps the caller as an
            // incoming edge when a loop branches back to it; met only with its
            // back edges, it lost its arguments and self.
            var incoming: [State] = []
            if reached.contains(addr) {
                incoming = preds.compactMap { pred in
                    outState[pred].map { Self.refined($0, along: zeroEdges[pred], error: errorEdges[pred], to: addr) }
                }
                if addr == function.startAddress { incoming.append(seedingTypedErrorBuffer(Self.initialState(entry: entry, asyncContextSlots: asyncContextSlots, floatWidths: entryFloatWidths, entryHasResultBuffer: entryHasResultBuffer))) }
                // None of its predecessors has run: not reached yet, so its
                // entry is unconstrained, not empty. Run from nothing, it
                // gained facts once a predecessor ran, entry states grew
                // after shrinking, and a loop that rotates values between
                // registers never settled (`values.fixpoint-cap`).
                if incoming.isEmpty, !preds.isEmpty { continue }
            }
            var blockEntry = Self.meet(incoming)
            // An escape the meet derives from a dropped address can stop being
            // derived on a later lap once the incoming values agree, and the
            // loop never settles. Escapes are MAY facts: once one reaches a
            // block it stays.
            for (key, value) in escapeMarkers[addr] ?? [:] where blockEntry[key] == nil { blockEntry[key] = value }
            escapeMarkers[addr] = blockEntry.filter { Self.isEscapeMarker($0.key) }
            heldFacts += blockEntry.count - (inState[addr]?.count ?? 0)
            inState[addr] = blockEntry
            var registers = blockEntry
            var spills: [String: Int64] = [:]
            for insn in block.instructions {
                spills = nextSpills(insn, after: spills, in: registers)
                transfer(
                    insn, into: &registers, record: nil, recordAccess: nil,
                    initializerEntry: entry?.isObjectiveCInitializer == true,
                    facts: facts
                )
            }
            let zeroEdge = Self.zeroEdge(of: block, spills: spills)
            let edgeChanged = zeroEdges[addr] != zeroEdge
            zeroEdges[addr] = zeroEdge
            if edgeChanged, outState[addr] != nil {
                for successor in block.successors
                where blockByStart[successor] != nil && !queued.contains(successor) {
                    worklist.append(successor)
                    queued.insert(successor)
                }
            }
            if !Self.sameFacts(outState[addr], registers) {
                heldFacts += registers.count - (outState[addr]?.count ?? 0)
                if heldFacts > stateFactBudget {
                    // An unfinished fixpoint proves nothing, as at the
                    // iteration cap.
                    Probe.record(.tracerStateBudget, ["blocks": .int(blocks.count), "budget": .int(stateFactBudget)])
                    var nothing = FunctionAnalysis()
                    nothing.abandoned = "state budget"
                    return nothing
                }
                outState[addr] = registers
                for successor in block.successors
                where blockByStart[successor] != nil && !queued.contains(successor) {
                    worklist.append(successor)
                    queued.insert(successor)
                }
            }
        }

        let asyncBranchWitnesses = snapshotAsyncBranches(
            blocks, blockByStart: blockByStart, inState: inState, entry: entry, facts: facts
        )

        // Value merging: a value that diverges across the two arms of a
        // conditional-branch diamond is that branch's select (`cond ? a : b`),
        // reconstructing a ternary / nil-coalescing. Enrich the merge blocks'
        // entry states before the snapshot pass replays them.
        resolveAcyclicSelects(
            blocks: blocks, entryAddress: function.startAddress, predecessors: predecessors,
            blockByStart: blockByStart, inState: &inState, outState: outState,
            entry: entry, facts: facts, zeroEdges: zeroEdges, errorEdges: errorEdges
        )
        // Loop-carried induction variables: a header slot with a proven constant
        // initial value and a proven `i ± c` recurrence across the back-edge is
        // named `.local(i)`, so the loop's exit comparison reconstructs with a
        // name (`i < n`) instead of raw registers, and its body update `i += c` is
        // recorded. Declines anything unproven.
        let convergedBeforeNaming = inState
        let loopBindings = resolveLoopInductions(
            blocks: blocks, predecessors: predecessors,
            blockByStart: blockByStart, inState: &inState, outState: outState,
            facts: facts
        )
        var loopExits: [UInt64: [Int]] = [:]
        let registerUpdates = loopRegisterUpdates(
            blocks: blocks, predecessors: predecessors, blockByStart: blockByStart,
            converged: convergedBeforeNaming, outState: outState, facts: facts,
            named: Set(loopBindings.updates.keys), exits: &loopExits)
        // After such a loop, a register it carries is named for itself where
        // the fixpoint lost it: `return x0` for the sum the lap builds in x0.
        let namesLoopExitRegisters = !loopExits.isEmpty
        if namesLoopExitRegisters {
            seedLoopExitRegisters(loopExits, predecessors: predecessors, blockByStart: blockByStart,
                                  inState: &inState, facts: facts)
        }

        // Snapshot pass: replay from each block's fixed entry state, recording
        // call arguments and self-field accesses.
        var result = FunctionAnalysis()
        result.asyncBranchWitnesses = asyncBranchWitnesses
        result.asyncUnboundedMemoryWrites = false
        result.loopUpdates = loopBindings.updates
        result.loopCounterRegisters = loopBindings.counterRegisters
        result.loopRegisterUpdates = registerUpdates
        result.loopInitializations = loopBindings.initializations
        result.loopEntryDeclarations = loopBindings.entries
        for block in blocks {
            var registers = inState[block.startAddress] ?? [:]
            for insn in block.instructions {
                let captureObjCSelf = provesObjCSuperInitializer != nil && objcSuperResultAdoptions.isEmpty
                let overwrittenSelf: Location? = if captureObjCSelf, let detail = insn.detail,
                   detail.id == AARCH64_INS_MOV,
                   let destination = detail.operands.first?.operand.register, destination.widthBits == 64,
                   registers[Location(destination)] == .selfPointer {
                    Location(destination)
                } else { nil }
                if captureObjCSelf, let detail = insn.detail,
                   detail.readRegisterKeys.contains(where: { key in
                       Location(key: key).map { registers[$0].map(Self.referencesOriginalObjCSelf) == true } ?? false
                   }) {
                    result.objcSelfReads.insert(insn.address)
                }
                if captureObjCSelf, let detail = insn.detail,
                   let read = objcFrameReadEffect(detail, in: registers) {
                    result.objcFrameReadEffects[insn.address] = read
                }
                // `ldr|ldur xN, […]`: one word into one general register,
                // the only register the load writes. What it delivered is
                // read after the transfer, as `overwrittenSelf` is. The
                // reader asks about loads from the frame only.
                let wordLoad: Location? = if captureObjCSelf, let detail = insn.detail,
                   detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR,
                   let destination = detail.operands.first?.operand.register, destination.widthBits == 64,
                   case .x = Location(destination) {
                    Location(destination)
                } else { nil }
                if captureObjCSelf, insn.controlFlow == .call {
                    let reads = objcCallReadEffects(facts.call(insn), at: insn.address, in: registers)
                    if reads.originalSelf { result.objcSelfReads.insert(insn.address) }
                    if !reads.frame.isEmpty { result.objcFrameReadEffects[insn.address] = reads.frame }
                    result.objcFrameAddressMayHaveEscaped = result.objcFrameAddressMayHaveEscaped || reads.publishesFrame
                    result.objcCallMayReadIncomingStack = result.objcCallMayReadIncomingStack || reads.stack
                    // The word a strong store releases, when it is a
                    // call's result: the replacement, not the receiver.
                    if let slot = Self.strongStoreSlot(facts.call(insn), in: registers),
                       case .callResult = Self.stackValue(at: slot, bytes: 8, in: registers) {
                        result.objcFrameLoadsOfCallResult.insert(insn.address)
                    }
                }
                if insn.controlFlow == .call, case .address(let allocator)? = registers[.x(23)] {
                    result.coroutineAllocators[insn.address] = allocator
                }
                if insn.branchTarget == nil,
                   insn.controlFlow == .call || insn.controlFlow == .branch,
                   let target = Self.indirectTarget(of: insn, in: registers),
                   target != .unknown {
                    result.indirectControlFlowTargets[insn.address] = target
                }
                if insn.controlFlow == .return || insn.controlFlow == .branch,
                   let value = registers[.x(0)], value != .unknown {
                    result.exitValues[insn.address] = value
                }
                if insn.controlFlow == .return,
                   let value = registers[.x(21)], value != .unknown {
                    result.exitErrorValues[insn.address] = value
                }
                if insn.controlFlow == .call, Self.leavesCallError(facts.call(insn)) {
                    result.callErrorSites.insert(insn.address)
                }
                // Also at a proven async return (a `br` through the context's
                // ResumeParent): a Double-returning async function delivers in
                // v0 there. Not at other branches: a recorded v0 would make the
                // enrichment pass run on a function it otherwise skips, and v0
                // before an ordinary tail call is the callee's argument.
                let isAsyncReturn = insn.controlFlow == .branch
                    && Self.indirectTarget(of: insn, in: registers) == .asyncResumeParent
                if isAsyncReturn { result.asyncReturnBranches.insert(insn.address) }
                if isAsyncReturn, let value = registers[.x(20)], value != .unknown {
                    result.exitAsyncErrorValues[insn.address] = value
                }
                // Preserve scalar precision until the return ABI supplies its view.
                // Packed vectors still project their known low lane here.
                if insn.controlFlow == .return || isAsyncReturn,
                   let value = registers[.v(0)].map({ Self.scalarView($0, bits: 64, interpretResult: false) }), value != .unknown {
                    result.exitFloatValues[insn.address] = value
                }
                // x1 at a return is the first yielded value of a `yield_once`
                // coroutine (`_modify`/`_read`); meaningless for an ordinary
                // return, so the enrichment reads it only for those accessors.
                if insn.controlFlow == .return,
                   let value = registers[.x(1)], value != .unknown {
                    result.exitYieldValues[insn.address] = value
                }
                if insn.controlFlow == .return,
                   let value = registers[.x(2)], value != .unknown {
                    result.exitSecondYieldValues[insn.address] = value
                }
                if insn.controlFlow == .return {
                    let exit = Self.indirectResultExit(registers)
                    if exit.poisoned || exit.whole != nil || exit.copyInitialized != nil || !exit.stores.isEmpty {
                        result.exitIndirectResults[insn.address] = exit
                    }
                }
                if insn.controlFlow == .branch {
                    if asyncSlotFactBranches.contains(insn.address) {
                        result.asyncSlotFactsAtBranches[insn.address] = Self.asyncOwnerSlots(in: registers)
                    }
                    let site = Self.snapshot(registers, saveSlots: facts.frame.saveSlots)
                    if !site.isEmpty { result.branchSites[insn.address] = site }
                }
                // A flags-based conditional branch: reconstruct its branch-taken
                // comparison from the tracked NZCV flags and the condition code.
                if insn.controlFlow == .conditionalBranch {
                    if let code = insn.detail?.conditionCode,
                       [AArch64CC_VS, AArch64CC_VC, AArch64CC_HS, AArch64CC_LO].contains(code),
                       let flags = registers[Self.flagsKey], case .binary(let operation, _, _) = flags,
                       operation == .add || operation == .subtract {
                        result.overflowTestedOperations[insn.address] = flags
                    }
                    if let condition = branchTakenCondition(insn, in: registers), condition != .unknown {
                        // `branchTakenCondition` reconstructs cbz/cbnz/tbz (which carry
                        // no condition code) from the tested register's tracked value,
                        // as well as the flag-based `b.cond` forms — so a compare-and-
                        // branch on a named value (`cbnz x8` where x8 is `self.next`)
                        // reconstructs like the flag branches, not just as raw `x8`.
                        result.branchConditions[insn.address] = condition
                    } else {
                        let producers = unresolvedBranchCallResults(insn, in: registers)
                        if !producers.isEmpty { result.unresolvedBranchCallResults[insn.address] = producers }
                    }
                }
                if let detail = insn.detail {
                    let references = dataReferences(detail, in: registers)
                    if !references.isEmpty { result.dataReferences[insn.address] = references }
                }
                if let detail = insn.detail, let access = wordAccess(detail, in: registers) {
                    result.wordAccesses[insn.address] = access
                }
                if let detail = insn.detail, let access = frameAccess(detail, in: registers) {
                    result.frameAccesses[insn.address] = access
                }
                if let detail = insn.detail, let write = memoryWrite(detail, in: registers) {
                    result.memoryWrites[insn.address] = write
                    if captureObjCSelf, write.values.contains(where: Self.containsFrame) {
                        if write.kind == "frame" { result.objcPrivateFrameAddressSpilled = true }
                        else { result.objcFrameAddressMayHaveEscaped = true }
                    }
                    if captureObjCSelf, Self.containsFrame(write.base) {
                        for (index, value) in write.values.enumerated() where Self.referencesOriginalObjCSelf(value) {
                            if case .frame(let base) = write.base, !write.indexed, write.indexRegister == nil,
                               case let (offset, false) = base.addingReportingOverflow(write.displacement),
                               case let (slot, false) = offset.addingReportingOverflow(Int64(index * write.bytes)) {
                                result.objcOriginalSelfFrame.append(.init(start: slot, bytes: Int64(write.bytes)))
                            } else {
                                result.objcOriginalSelfMayBeAnywhereInFrame = true
                            }
                        }
                    }
                } else if captureObjCSelf, let detail = insn.detail,
                          !Self.readOnlyMemoryIDs.contains(detail.id.rawValue),
                          detail.operands.contains(where: { $0.operand.isMemory }) {
                    // An unmodeled memory operation can store an input even
                    // when its access flags omit that effect (for example,
                    // exclusive stores and atomic read-modify-write).
                    let frameDestination: Bool = if case .stackSlot? = memoryTarget(detail, in: registers) {
                        true
                    } else {
                        false
                    }
                    for operand in detail.operands {
                        guard let register = operand.operand.register, let value = registers[Location(register)] else {
                            continue
                        }
                        if Self.containsFrame(value) {
                            if frameDestination { result.objcPrivateFrameAddressSpilled = true }
                            else { result.objcFrameAddressMayHaveEscaped = true }
                        }
                        if frameDestination && Self.referencesOriginalObjCSelf(value) {
                            result.objcOriginalSelfMayBeAnywhereInFrame = true
                        }
                    }
                }
                let before = Probe.isActive ? registers : nil
                let writes = before == nil ? nil : TracerWriteLog()
                TracerWriteLog.$current.withValue(writes) { transfer(
                    insn, into: &registers,
                    record: { result.callSites[$0] = $1 },
                    recordAccess: { result.selfFieldAccesses[$0] = $1 },
                    recordArrayElement: { result.arrayElements[$0, default: [:]][$1] = $2 },
                    recordSlotStore: { result.asyncSlotStores[$0, default: []].append($1) },
                    recordUnboundedMemoryWrite: { result.asyncUnboundedMemoryWrites = true },
                    recordFieldAlias: { result.selfFieldAliasWidths[$0, default: []].insert($1) },
                    recordFrameRead: { result.frameWordReads[$0] = $1 },
                    recordFrameLoad: { result.frameLoads.append($0) },
                    initializerEntry: entry?.isObjectiveCInitializer == true,
                    facts: facts
                ) }
                if namesLoopExitRegisters { Self.dropStaleLoopExitRegisters(&registers) }
                if let overwrittenSelf, case .callResult(let site)? = registers[overwrittenSelf] {
                    result.objcSelfRebindings[insn.address] = site
                }
                if let wordLoad, case .callResult? = registers[wordLoad] {
                    result.objcFrameLoadsOfCallResult.insert(insn.address)
                }
                if let before, let writes { Self.checkWritesModelled(insn, before: before, written: writes.keys) }
            }
        }
        let asyncReturnBranches = result.asyncReturnBranches
        for block in blocks where block.instructions.contains(where: {
            $0.controlFlow == .return || asyncReturnBranches.contains($0.address)
        }) {
            let preds = predecessors[block.startAddress] ?? []
            guard preds.count > 1 else { continue }
            for predecessor in preds {
                guard var registers = outState[predecessor].map({
                          Self.refined($0, along: zeroEdges[predecessor], error: errorEdges[predecessor],
                                       to: block.startAddress)
                      }),
                      let end = blockByStart[predecessor]?.instructions.last?.address else { continue }
                for insn in block.instructions {
                    if asyncReturnBranches.contains(insn.address) {
                        result.exitAsyncErrorValuesByPredecessor[insn.address, default: [:]][end] = registers[.x(20)] ?? .unknown
                        result.exitValuesByPredecessor[insn.address, default: [:]][end] = registers[.x(0)] ?? .unknown
                        result.exitFloatValuesByPredecessor[insn.address, default: [:]][end] = Self.scalarView(registers[.v(0)] ?? .unknown, bits: 64, interpretResult: false)
                        break
                    }
                    if insn.controlFlow == .return {
                        // Every path is recorded, unknown included, so a
                        // consumer can tell "all paths throw" from "some do".
                        result.exitErrorValuesByPredecessor[insn.address, default: [:]][end] = registers[.x(21)] ?? .unknown
                        result.exitValuesByPredecessor[insn.address, default: [:]][end] = registers[.x(0)] ?? .unknown
                        result.exitFloatValuesByPredecessor[insn.address, default: [:]][end] = Self.scalarView(registers[.v(0)] ?? .unknown, bits: 64, interpretResult: false)
                        // Recorded on the same terms as `exitIndirectResults`.
                        let buffer = Self.indirectResultExit(registers)
                        if buffer.poisoned || buffer.whole != nil || buffer.copyInitialized != nil || !buffer.stores.isEmpty {
                            result.exitIndirectResultsByPredecessor[insn.address, default: [:]][end] = buffer
                        }
                        break
                    }
                    transfer(insn, into: &registers, record: nil, recordAccess: nil,
                             initializerEntry: entry?.isObjectiveCInitializer == true, facts: facts)
                }
            }
        }
        return result
    }

    /// The frame offsets of addresses the function computes
    /// (`add xN, sp|x29, #k`, `sub xN, x29, #k`, `mov xN, sp`), sorted. Each is
    /// an observed coordinate, not necessarily a distinct variable or an
    /// object boundary. A linear scan, tracking sp and x29 through
    /// the prologue the way the tracer does; a base it misses only widens the
    /// invalidation, the safe direction.
    ///
    /// The prologue's callee-saved register saves (x19–x30 stored with their
    /// entry values before the first branch or call) bound regions too: the
    /// register save area belongs to no local. An async funclet saves x22, its
    /// context pointer, there; reaching it from an escaped local escaped the
    /// context.
    static func addressTakenFrameOffsets(_ instructions: [Instruction]) -> [Int64] {
        frameLayout(instructions).addressTakenOffsets
    }

    /// Address coordinates (`addressTakenFrameOffsets`) and the prologue's
    /// register save slots, which also cannot be outgoing stack arguments: a
    /// frame's save area is never its outgoing area.
    static func frameLayout(_ instructions: [Instruction]) -> FrameLayout {
        func immediate(_ text: Substring) -> Int64? {
            var t = text.trimmingCharacters(in: CharacterSet(charactersIn: " #]!"))
            let negative = t.hasPrefix("-")
            if negative { t.removeFirst() }
            let value = t.hasPrefix("0x") ? Int64(t.dropFirst(2), radix: 16) : Int64(t)
            return value.map { negative ? -$0 : $0 }
        }
        // nil once the scan loses track of the register: a register delta
        // (`sub sp, sp, x9`, a dynamic allocation) or a write it does not
        // model. A base it cannot place claims no offset, which only widens
        // the invalidation; a stale one placed every later local wrongly.
        var sp: Int64? = 0
        var fp: Int64?
        var offsets = Set<Int64>()
        var prologue = true
        var written = Set<String>()
        var saveSlots = Set<Int64>()
        for instruction in instructions {
            defer {
                if let flow = instruction.controlFlow, flow != .sequential { prologue = false }
                written.formUnion(instruction.detail?.writtenRegisterKeys ?? [])
            }
            if prologue, let detail = instruction.detail,
               detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR || detail.id == AARCH64_INS_STP {
                let count = detail.id == AARCH64_INS_STP ? 2 : 1
                let sources = detail.operands.prefix(count).compactMap(\.operand.register)
                if sources.count == count, sources.allSatisfy({ register in
                       register.kind == .gpr && register.widthBits == 64 && (19...30).contains(register.number)
                           && !written.contains(register.key)
                   }),
                   let memory = detail.operands.first(where: { $0.operand.isMemory }),
                   case .memory(let base?, nil, let displacement) = memory.operand {
                    let effective = detail.postIndex ? 0 : displacement
                    let slot: Int64? = base.kind == .stackPointer ? sp.map { $0 + effective }
                        : base.key == "x29" ? fp.map { $0 + effective } : nil
                    if let slot {
                        for index in 0..<count {
                            offsets.insert(slot + Int64(index * 8))
                            saveSlots.insert(slot + Int64(index * 8))
                        }
                    }
                }
            } else if instruction.controlFlow == .call {
                prologue = false
            }
            // Every rule below needs an operand that is sp or x29 or starts
            // with `[sp`; most instructions name neither register.
            guard namesFrameRegister(instruction.text) else { continue }
            let parts = instruction.text.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count == 2 else { continue }
            let mnemonic = parts[0].lowercased()
            let operandText = parts[1].split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)[0]
            let ops = operandText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            // Whether it writes x29: Capstone says; without detail, any
            // instruction but a store that names x29 first may.
            let writesFP = instruction.detail.map { $0.writtenRegisterKeys.contains("x29") }
                ?? (!mnemonic.hasPrefix("st") && (ops.first == "x29" || ops.first == "w29" || ops.dropFirst().first == "x29"))
            let writesSP = instruction.detail.map { $0.writtenRegisterKeys.contains("sp") }
                ?? (!["cmp", "cmn", "tst"].contains(mnemonic) && ops.first == "sp")
            // sp writeback: `[sp, #-0x20]!` and `[sp], #0x20`.
            if let bracket = ops.firstIndex(where: { $0.hasPrefix("[sp") }) {
                let preIndexed = ops[bracket].hasSuffix("]!") == false && ops.count > bracket + 1 && operandText.contains("!")
                let postIndexed = ops[bracket] == "[sp]" && ops.count > bracket + 1
                if preIndexed || postIndexed {
                    let delta = immediate(Substring(ops[bracket + 1]))
                    sp = delta.flatMap { delta in sp.map { $0 + delta } }
                }
                if writesFP { fp = nil }
                continue
            }
            guard ops.count >= 2 else { continue }
            let (dest, source) = (ops[0], ops[1])
            // `#0x1, lsl #12`: a frame of 4 KiB or more is allocated with a
            // shifted immediate, which read as its unshifted value put every
            // later sp-relative local 4,095 bytes off.
            var delta = ops.count >= 3 ? immediate(Substring(ops[2])) : nil
            if ops.count == 4, let unshifted = delta {
                let modifier = ops[3].split(separator: " ")
                if modifier.count == 2, modifier[0] == "lsl", let amount = immediate(modifier[1]), (0...12).contains(amount) {
                    delta = unshifted << amount
                } else {
                    delta = nil
                }
            } else if ops.count > 4 {
                delta = nil
            }
            // A register or unparsed delta is unknown, never zero: `add x0,
            // sp, x1` claimed a local at sp itself.
            switch (mnemonic, dest, source) {
            case ("sub", "sp", "sp"): sp = delta.flatMap { delta in sp.map { $0 - delta } }
            case ("add", "sp", "sp"): sp = delta.flatMap { delta in sp.map { $0 + delta } }
            case ("mov", "sp", "x29"): sp = fp
            case ("sub", "sp", "x29"): sp = delta.flatMap { delta in fp.map { $0 - delta } }
            case ("add", "x29", "sp"): fp = delta.flatMap { delta in sp.map { $0 + delta } }
            case ("mov", "x29", "sp"): fp = sp
            case ("mov", _, "sp") where dest != "sp": if let sp { offsets.insert(sp) }
            case ("add", _, "sp") where dest != "sp": if let sp, let delta { offsets.insert(sp + delta) }
            case ("add", _, "x29") where dest != "sp" && dest != "x29":
                if let fp, let delta { offsets.insert(fp + delta) }
            case ("sub", _, "x29") where dest != "sp" && dest != "x29":
                if let fp, let delta { offsets.insert(fp - delta) }
            default:
                if writesSP { sp = nil }
                if writesFP { fp = nil }
            }
        }
        return FrameLayout(addressTakenOffsets: offsets.sorted(), saveSlots: saveSlots)
    }

    /// Whether `text` contains `sp` or `x29` anywhere: the cheap filter in
    /// front of `frameLayout`'s operand parse.
    private static func namesFrameRegister(_ text: String) -> Bool {
        var previous: UInt8 = 0
        var beforePrevious: UInt8 = 0
        for byte in text.utf8 {
            if previous == UInt8(ascii: "s"), byte == UInt8(ascii: "p") { return true }
            if beforePrevious == UInt8(ascii: "x"), previous == UInt8(ascii: "2"), byte == UInt8(ascii: "9") { return true }
            beforePrevious = previous
            previous = byte
        }
        return false
    }

    /// Whether x21 after the call is that call's own error token.
    static func leavesCallError(_ call: CallFacts) -> Bool {
        call.throwsByName && !call.provablyDoesNotThrow && call.throwsUntypedError
    }

    /// Whether x21 before a throwing call can be the nil it is armed with:
    /// a zero, an earlier call's error register (nil wherever execution
    /// goes on to another call), or nothing known. A callee that returns
    /// normally leaves x21 as it found it, so over any other value the
    /// register afterwards is not the call's error alone.
    static func mayBeArmed(_ value: AbstractValue?) -> Bool {
        switch value {
        case nil, .unknown?, .immediate(0)?, .callError?, .callThrew?, .callLeftError?, .armedErrorRegister?: true
        // Where two paths meet: the catch's re-armed zero and the error
        // register of the call that returned.
        case .select(_, let whenTrue, let whenFalse)?: mayBeArmed(whenTrue) && mayBeArmed(whenFalse)
        default: false
        }
    }

    /// Whether a value is proven to be what the error register holds: the
    /// zero it is armed with, or what a call left in it.
    static func isErrorRegisterValue(_ value: AbstractValue?) -> Bool {
        switch value {
        case .immediate(0)?, .callError?, .callThrew?, .callLeftError?, .armedErrorRegister?: true
        default: false
        }
    }

    /// Whether a value is the error register with no call's own error or
    /// typed flag in it: zero, or non-zero where some earlier call threw.
    /// A call entered with it leaves the same kind of value. A named
    /// error or a typed flag stays that call's, for the catch that reads it.
    static func isUnnamedErrorRegisterValue(_ value: AbstractValue?) -> Bool {
        switch value {
        case .immediate(0)?, .callLeftError?, .armedErrorRegister?: true
        default: false
        }
    }

    /// Whether a call leaves no result in x0 or v0 because of where its
    /// callee puts it. A callee whose body writes through its incoming x8
    /// returns its whole result there (a tuple that mixes direct and
    /// indirect elements is never one register anyway). A closure or a
    /// local function needs its body's word that it does not: its printed
    /// type is its source type, and one passed to a generic function is
    /// emitted at that function's abstraction. Any other callee whose
    /// declared result is one register keeps it: its declared type is its
    /// convention, and x8 is also a scratch register its body may read.
    static func leavesNoRegisterResult(
        callee: String, convention: CalleeResultConvention?, declaresOneRegister: Bool = false
    ) -> Bool {
        let local = DisassembledFunction.isLocalFunctionName(callee)
        switch convention {
        case .indirect?: return local || !declaresOneRegister
        case .direct?: return false
        case nil: return local
        }
    }

    /// Whether a result bank names one register: x0 or v0, or one field in
    /// either.
    static func declaresOneRegister(_ bank: CallResultBank?) -> Bool {
        switch bank {
        case .integer?, .floating?, .scalarFloating?, .integerField?, .floatingField?: true
        case .notOneRegister?, .unknown?, nil: false
        }
    }

    /// The callee-saved registers a function keeps its error register in
    /// across a join (`mov x19, x21` … `mov x21, x19`), x21 among them.
    private static let errorRegisterHomes: [Location] = (19...28).map { .x($0) }

    /// Where every incoming path holds an error register value in the same
    /// register and the paths disagree on which, the register still holds
    /// one: the plain intersection dropped it.
    private static func keepErrorRegister(from states: [State], into accumulator: inout State) {
        guard states.count > 1 else { return }
        for key in errorRegisterHomes where accumulator[key] == nil {
            if states.allSatisfy({ isErrorRegisterValue($0[key]) }) { accumulator[key] = .armedErrorRegister }
        }
    }

    /// Whether a value is, or is built from, the error token of the call
    /// at `site`.
    static func mentionsCallError(_ value: AbstractValue, of site: UInt64) -> Bool {
        switch value {
        case .callError(let own): own == site
        case .loadedFrom(let base, _): mentionsCallError(base, of: site)
        case .unary(_, let operand): mentionsCallError(operand, of: site)
        case .binary(_, let lhs, let rhs): mentionsCallError(lhs, of: site) || mentionsCallError(rhs, of: site)
        case .select(let condition, let whenTrue, let whenFalse):
            mentionsCallError(condition, of: site) || mentionsCallError(whenTrue, of: site)
                || mentionsCallError(whenFalse, of: site)
        case .aggregate(let parts): parts.contains { mentionsCallError($0, of: site) }
        default: false
        }
    }

    /// A call run again (a loop) leaves a new error under the same token:
    /// whatever still holds its earlier one becomes unknown, so a token
    /// names one execution's error.
    static func forgetCallError(of site: UInt64, in registers: inout State) {
        let stale = registers.filter { mentionsCallError($0.value, of: site) }.keys.map { $0 }
        for key in stale { registers[key] = .unknown }
    }

    /// Whether a call cannot return a Swift error in x21: an independently
    /// identified ABI contract, or a demangled Swift signature without
    /// `throws`. A symbol's spelling alone does not identify its ABI:
    /// an unnamed callee (`sub_`, an indirect `blr`), a metadata-derived label
    /// with no signature (`Module.Type.method`), and an accessor, whose
    /// demangling never shows `throws` (`T.p.getter : Swift.Int` is printed
    /// the same for `get throws(E)`). Compiler-emitted value-witness helpers
    /// (`outlined copy of`, `outlined destroy of`, …) and metadata accessors
    /// cannot throw.
    private static let nonThrowingHelperPrefixes = [
        "outlined ", "merged outlined ", "type metadata accessor for ",
        "lazy protocol witness table accessor for ",
    ]

    static func provablyDoesNotThrow(_ insn: Instruction) -> Bool {
        if insn.facts.bodyPreservesSwiftError { return true }
        guard let callee = DisassembledFunction.calleeName(of: insn),
              !DisassembledFunction.isARCReferenceHelper(callee) || insn.facts.arcIdentityContract
        else { return false }
        return hasNonThrowingLanguageContract(callee)
            || ((insn.facts.nonThrowingABIContract || insn.facts.arcIdentityContract)
                && hasKnownNonThrowingABIName(callee))
    }

    /// A name can select a known contract; call sites still have to prove
    /// its provider. In particular, a dotless name need not be a C entry.
    static func provablyDoesNotThrow(_ callee: String) -> Bool {
        hasNonThrowingLanguageContract(callee) || hasKnownNonThrowingABIName(callee)
    }

    static func hasNonThrowingLanguageContract(_ callee: String) -> Bool {
        guard !callee.isEmpty, !callee.hasPrefix("sub_") else { return false }
        if nonThrowingHelperPrefixes.contains(where: callee.hasPrefix) { return true }
        if DisassembledFunction.isStorageEntityName(callee) { return false }
        guard let signature = DisassembledFunction.splitSignature(callee) else { return false }
        return !signature.isThrowing
    }

    static func isObjCMessageEntry(_ callee: String) -> Bool {
        ["objc_msgSend", "objc_msgSendSuper", "objc_msgSendSuper2",
         "objc_msgSend_stret", "objc_msgSendSuper_stret", "objc_msgSendSuper2_stret",
         "objc_msgSend_fpret", "objc_msgSend_fp2ret"].contains(callee)
    }

    static func hasKnownNonThrowingABIName(_ callee: String) -> Bool {
        guard !callee.isEmpty, !callee.hasPrefix("sub_") else { return false }
        return DisassembledFunction.isARCReferenceHelper(callee) || isObjCMessageEntry(callee)
            || SDKCPrototypes.entry(callee) != nil || SwiftRuntimeSignatures.table[callee] != nil
            || SwiftIntrinsicSignatures.table[callee] != nil
    }

    /// The abstract value in the register an indirect `blr`/`br`/pointer-auth
    /// variant branches through. Direct branches have an immediate operand and
    /// therefore return nil here.
    private static func indirectTarget(of insn: Instruction, in registers: State) -> AbstractValue? {
        guard let register = insn.detail?.operands.first?.operand.register,
              register.kind != .zero
        else { return nil }
        return registers[Location(register)] ?? .unknown
    }

    /// Replay just the requested terminal blocks before the render snapshot
    /// introduces selects and loop names. Consumers must qualify the edge.
    private func snapshotAsyncBranches(
        _ blocks: [BasicBlock], blockByStart: [UInt64: BasicBlock], inState: [UInt64: State],
        entry: MethodEntryConvention?, facts: FunctionFacts
    ) -> [UInt64: AsyncBranchWitness] {
        guard !asyncWitnessBranches.isEmpty else { return [:] }
        // An undecoded instruction can clear escape markers along with exact
        // facts. Its modeled successors cannot witness absence of capture.
        var incomplete = Set(blocks.lazy.filter { block in
            block.instructions.contains { $0.detail == nil }
        }.map(\.startAddress))
        var pending = Array(incomplete)
        while let address = pending.popLast(), let block = blockByStart[address] {
            for successor in block.successors where blockByStart[successor] != nil {
                if incomplete.insert(successor).inserted { pending.append(successor) }
            }
        }
        return Probe.muted {
            TracerWriteLog.$current.withValue(nil) {
                var witnesses: [UInt64: AsyncBranchWitness] = [:]
                for block in blocks {
                    guard let branch = block.instructions.last, branch.controlFlow == .branch,
                          asyncWitnessBranches.contains(branch.address), !incomplete.contains(block.startAddress),
                          var registers = inState[block.startAddress]
                    else { continue }
                    for instruction in block.instructions.dropLast() {
                        transfer(instruction, into: &registers, record: nil, recordAccess: nil,
                                 initializerEntry: entry?.isObjectiveCInitializer == true, facts: facts)
                    }
                    witnesses[branch.address] = Self.asyncBranchWitness(in: registers)
                }
                return witnesses
            }
        }
    }

    private static func asyncBranchWitness(in registers: State) -> AsyncBranchWitness {
        let context: AsyncBranchWitness.ContextRegister = switch registers[.x(22)] {
        case .asyncContext?: .ownerBase
        case .asyncCalleeContext?: .childBase
        default: .unproven
        }
        let continuation: UInt64? = if case .address(let address)? = registers[.x(0)] { address } else { nil }
        var capture: AsyncBranchWitness.LocalCapture = []
        if hasAsyncOwnerReach(in: registers) { capture.insert(.owner) }
        if registers[calleeContextEscapeKey] != nil { capture.insert(.child) }
        return AsyncBranchWitness(x22: context, continuationAddress: continuation,
                                  ownerSlots: asyncOwnerSlots(in: registers), localCapture: capture)
    }

    /// Call sites only — the common case.
    public func callSites(in function: DisassembledFunction) -> [UInt64: CallSite] {
        analyze(function).callSites
    }

    /// Run the transfer function over a short, straight-line instruction
    /// sequence from an empty state and return the resulting registers. Used to
    /// decode stub bodies, which are branch-free by construction.
    public func finalState(of instructions: [Instruction]) -> [String: AbstractValue] {
        var registers: State = [:]
        for insn in instructions {
            transfer(
                insn, into: &registers, record: nil, recordAccess: nil,
                initializerEntry: false
            )
        }
        return Dictionary(uniqueKeysWithValues: registers.map { ($0.key.description, $0.value) })
    }


    /// One instruction's effect on the register state. At a call, snapshot the
    /// argument registers (via `record`) then apply AAPCS64 clobbering.
    private func transfer(
        _ insn: Instruction,
        into registers: inout State,
        record: ((UInt64, CallSite) -> Void)?,
        recordAccess: ((UInt64, SelfFieldAccess) -> Void)?,
        recordArrayElement: ((UInt64, Int, AbstractValue) -> Void)? = nil,
        recordSlotStore: ((Int, AbstractValue) -> Void)? = nil,
        recordUnboundedMemoryWrite: (() -> Void)? = nil,
        recordFieldAlias: ((Int, Int) -> Void)? = nil,
        recordFrameRead: ((UInt64, Int64) -> Void)? = nil,
        recordFrameLoad: ((FrameLoad) -> Void)? = nil,
        initializerEntry: Bool = false,
        facts: FunctionFacts = FunctionFacts()
    ) {
        if insn.controlFlow == .call {
            let call = facts.call(insn)
            var site = Self.snapshot(registers, saveSlots: facts.frame.saveSlots)
            for argument in site.arguments {
                guard case .frame(let offset) = argument,
                      offset <= -32,
                      case .frame(let stackPointer)? = registers[.sp], offset >= stackPointer
                else { continue }
                let header = StackBlockHeader(
                    isa: Self.stackValue(at: offset, bytes: 8, in: registers),
                    flagsWord: Self.stackValue(at: offset + 8, bytes: 8, in: registers),
                    flags: Self.stackValue(at: offset + 8, bytes: 4, in: registers),
                    reserved: Self.stackValue(at: offset + 12, bytes: 4, in: registers),
                    invoke: Self.stackValue(at: offset + 16, bytes: 8, in: registers),
                    descriptor: Self.stackValue(at: offset + 24, bytes: 8, in: registers))
                if header.isa != .unknown && header.invoke != .unknown && header.descriptor != .unknown {
                    site.stackBlockHeaders[offset] = header
                }
            }
            if let source = call.retainedRegister { site.retainedValue = registers[.x(source)] ?? .unknown }
            if let offset = Self.objcSuperHeaderOffset(
                bound: call.namedABIContract, callee: call.callee,
                address: registers[.x(0)] ?? .unknown) {
                let receiver = Self.stackValue(at: offset, bytes: 8, in: registers)
                let searchClass = Self.stackValue(at: offset + 8, bytes: 8, in: registers)
                site.objcSuperReceiverClass = Self.objcSuperHeaderClass(
                    receiver: receiver, searchClass: searchClass,
                    resolve: { provenObjCSuperReceiverClass?($0) })
                site.provesObjCSuperSend = receiver == .selfPointer
                    && provesObjCSuperSearchClass?(searchClass) == true
            }
            if initializerEntry, call.namedABIContract,
               call.callee == "objc_msgSendSuper2",
               case .loaded(let slot)? = registers[.x(1)],
               case .frame(let offset)? = registers[.x(0)], offset <= Int64.max - 8,
               Self.stackValue(at: offset, bytes: 8, in: registers) == .selfPointer,
               provesObjCSuperInitializer?(slot, Self.stackValue(at: offset + 8, bytes: 8, in: registers)) == true {
                site.isObjCSuperInitCandidate = true
                site.savesOriginalObjCSelf = (19...29).contains {
                    registers[.x($0)].map(Self.referencesOriginalObjCSelf) == true
                }
                site.adoptsObjCSuperResult = objcSuperResultAdoptions.contains(insn.address)
            }
            if let record {
                if !site.isEmpty { record(insn.address, site) }
            }
            let incomingX0 = registers[.x(0)] ?? .unknown
            let beforeCall = registers
            let bodyEffect = insn.branchTarget.flatMap { calleeMemoryEffects[$0] }
            if insn.facts.bodyProjectsBoxedExistential,
               let origin = Self.projectionResultOrigin(container: incomingX0, before: beforeCall) {
                registers.keepProjectedOrigin(origin, at: insn.address)
            }
            // A fully decoded literal-store body cannot save an input pointer
            // into memory. Its explicit writes are invalidated separately.
            let keepsProjectedInputs = Self.hasLiteralProjectionFootprint(bodyEffect)
            let borrowsContextInputs = Self.hasNoncapturingLiteralBody(bodyEffect)
            // Register transport can retain an alias for a later call without
            // adding writes to this complete body's current memory footprint.
            let boundsContextWrites: Bool = if case .literalStores(_, _, .some)? = bodyEffect { true } else { false }
            if let effect = bodyEffect,
               let plan = completeCallPlan(effect, at: insn.address, call: call, before: beforeCall) {
                applyCompleteCall(plan, at: insn.address, before: beforeCall, into: &registers,
                    recordUnboundedMemoryWrite: recordUnboundedMemoryWrite)
                return
            }
            if let effect = bodyEffect {
                invalidateFailedCallWrites(effect, before: beforeCall, into: &registers,
                    recordUnboundedMemoryWrite: recordUnboundedMemoryWrite)
            }
            // `memcpy`/`memset` and the outlined value-witness copies are modelled
            // as the stores they perform (see `applyMemoryHelper`): their source
            // must be read before the invalidation below forgets it, and their
            // destination is written exactly, so the generic invalidation does
            // not apply to them. An in-image function named `memset` is an
            // ordinary call: a `memset(&a, 0, 8)` whose body writes nothing
            // rendered the `a` loaded after it as 0.
            let memory = bodyEffect?.framePlan { register in
                if case .frame(let offset)? = beforeCall[Location(register)] { return offset }
                return nil
            }
            // `___chkstk_darwin` probes the pages of a dynamic allocation of
            // x9 bytes. Its body (libsystem_pthread) saves and restores x10
            // and x11 and writes only x9 and the flags, so the size in x8
            // and every other register live across it: `mov x9, x8; blr
            // x16; mov x9, sp; sub x8, x9, x8` allocates x8 bytes. As an
            // ordinary call it forgot x8, and the allocation's address
            // became an unknown offset of the frame, escaping all of it.
            let probeSlot: Bool = if insn.branchTarget == nil,
                case .loaded(let slot)? = Self.indirectTarget(of: insn, in: registers) {
                stackProbeSlots.contains(slot)
            } else { false }
            if probeSlot || (call.knownArityApplies && call.callee == "__chkstk_darwin") {
                let probed = registers[.x(9)]
                for location in [Location.x(9), .x(16), .x(17), .x(30)] { registers[location] = .unknown }
                // Its one store saves x10 and x11 in the 16 bytes below sp.
                if case .frame(let top)? = registers[.sp] {
                    Self.forgetFrame(in: &registers, effect: FrameMemoryEffect(
                        [.finite(lower: top &- 16, upper: top)], arithmetic: .wrapping))
                } else {
                    Self.forgetCalleeStack(in: &registers)
                }
                registers[Self.flagsKey] = nil
                registers[Self.flagsWidthKey] = nil
                // This probe's size replaces the last one's, even when it is
                // unknown: an allocation by the earlier size is not what this
                // probe covered.
                if let probed, probed != .unknown, !Self.containsFrame(probed) {
                    registers[.probedSize] = probed
                } else {
                    registers[.probedSize] = nil
                }
                return
            }
            // Any other call can change what a load of the probed size reads.
            registers[.probedSize] = nil
            // The next callee can reuse the stack below the call-time sp.
            // Escape reach starts at addresses passed to it, so it does not
            // cover a previous callee's red-zone stores below that boundary.
            // A complete frame plan already bounds every write in the body.
            if memory == nil { Self.forgetCalleeStack(in: &registers) }
            // Losing proof that x29 is preserved does not prove that the old
            // frame address disappeared. The callee can reload that address
            // from memory, keep it, or write through it at a negative offset.
            // Retain whole-frame MAY reach before this call's invalidation;
            // merely forgetting the exact register would hide both this
            // callee's writes and a later callee's use of the possible FP.
            if let target = insn.branchTarget, calleeClobbers[target]?.contains("x29") == true,
               let fp = registers[.x(29)], Self.containsFrame(fp) {
                registers[Self.frameEscapeAllKey] = .immediate(1)
            }
            let handledAsMemoryHelper = memory == nil && call.knownArityApplies && call.namedABIContract
                && applyMemoryHelper(callee: call.callee, site: site, into: &registers)
            // `initializeWithCopy(dest, src, T)` through T's own value
            // witness table, with this function's result pointer as dest.
            let initializesResultByCopy = memory == nil
                && Self.copyWitnessInitializesResult(
                    target: Self.indirectTarget(of: insn, in: beforeCall), site: site, in: beforeCall)
            let borrowsSuperHeader = call.namedABIContract && call.callee == "objc_msgSendSuper2"
            // `objc_storeStrong(id *location, id value)` (objc4 NSObject.mm)
            // retains `value`, stores it at `*location` and releases the
            // word it replaced. It keeps no copy of `location`.
            let strongSlot = memory == nil ? Self.strongStoreSlot(call, in: beforeCall) : nil
            // A local whose address the call receives may be written by it: an
            // NSError out-parameter (`str xzr, [sp]; mov x3, sp; bl …error:`),
            // an `inout` struct, an x8 result buffer, a `mutating` self in x20.
            // Keeping the pre-call value rendered the error a failed call
            // reported as the `nil` stored before it
            // (`_convertNSErrorToError(0)`, SwiftData). The callee may also
            // keep the address, so it stays escaped for every later call
            // (`forgetEscapedFrame`), and so does one that escaped earlier: a
            // frame address stored to a global before a call that writes
            // through the global rendered the pre-call value (`cacheEscape`).
            // A helper that only reads through its pointer leaves the local
            // intact: projecting an existential container yields a pointer to
            // its payload and must not erase the container's type and witness
            // words, or the witness-table call through them goes unresolved
            // (guarded by `resolvesConcreteWitnessTableDispatchIfPresent`).
            // Neither it nor an exactly modelled memory helper keeps a pointer.
            if memory != nil || !(call.readsOnly || handledAsMemoryHelper) {
                // Escaped frame reach persists across calls. Its unknown
                // object extent can include the opaque caller-owned result.
                if registers.reach.logicalCount != 0, Self.hasResultContents(registers) { Self.poisonResult(&registers) }
                // A runtime entry point with a fixed C arity receives only its
                // parameters; anything else may also be an input.
                let readMask = insn.branchTarget.flatMap { calleeReadRegisters[$0] }
                let passed = readMask.map { mask in
                    call.passedRegisters.filter { location in
                        if case .x(let number) = location { return number > 28 || mask & (1 << number) != 0 }
                        return true
                    }
                } ?? call.passedRegisters
                for (location, value) in registers.registerFacts.selected(passed) {
                    if let value {
                        // The dedicated x8 convention handler below models a
                        // result buffer forwarded to its producer. Other
                        // argument/context aliases can escape independently.
                        if location == .x(8), Self.isResultPointer(value) { continue }
                        // The copy witness initializes its destination and
                        // keeps no copy of the address: the buffer is filled
                        // below (`applyCallToResultBuffers`), not poisoned.
                        if location == .x(0), initializesResultByCopy { continue }
                        // The bound Super2 entry loads the receiver and the
                        // class from the `objc_super` header and replaces
                        // x0 with that receiver before it reaches any IMP
                        // (the host arm64e `_objc_msgSendSuper2` starts with
                        // `ldp x0, x17, [x0]`). It keeps no copy of the
                        // header's address and writes nothing through it,
                        // so the address is borrowed for the call. Escaped,
                        // it reached every local above the header, and the
                        // next call or store through a result forgot them:
                        // -O0's `self` local after `self = [super init]`.
                        if location == .x(0), borrowsSuperHeader, case .frame = value { continue }
                        if location == .x(0), strongSlot != nil { continue }
                        Self.markEscape(value, into: &registers, keepingProjected: keepsProjectedInputs,
                                        keepingContextBorrowed: borrowsContextInputs)
                    }
                }
                // A complete body can read nonstandard entry registers (or
                // its entry sp). A failed transfer must not hide those inputs
                // merely because they are outside the default ABI argument set.
                if let effect = insn.branchTarget.flatMap({ calleeMemoryEffects[$0] }),
                   case .literalStores(_, let inputs, _) = effect {
                    for input in inputs where !(input.kind == .gpr && input.number == 30) {
                        let location = Location(input)
                        if !call.passedRegisters.contains(location), let value = beforeCall[location] {
                            Self.markEscape(value, into: &registers, keepingProjected: keepsProjectedInputs,
                                            keepingContextBorrowed: borrowsContextInputs)
                        }
                    }
                }
                // x29 is not an argument, but a callee that uses it reaches
                // the frame through it, below the frame record as well as
                // above it (`[x29, #-8]`), so the whole frame escapes.
                if let target = insn.branchTarget, framePointerUsers.contains(target),
                   case .frame? = registers[.x(29)] {
                    registers[Self.frameEscapeAllKey] = .immediate(1)
                }
                if let target = insn.branchTarget, let reach = callerFrameReach[target] {
                    if reach.bytes != CallerFrameReach.unbounded, case .frame(let top)? = registers[.sp],
                       case let (upper, overflow) = top.addingReportingOverflow(reach.bytes), !overflow,
                       !reach.points.contains(where: { top.addingReportingOverflow($0).overflow }) {
                        if reach.bytes > 0 {
                            Self.forgetFrame(in: &registers, effect: FrameMemoryEffect(
                                [.finite(lower: top, upper: upper)], arithmetic: .wrapping))
                        }
                        for point in reach.points { registers[.frameEscaped(top + point)] = .immediate(1) }
                    } else {
                        registers[Self.frameEscapeAllKey] = .immediate(1)
                    }
                }
                // The same for x22: preserving the register does not preserve
                // the context it points at.
                if let target = insn.branchTarget, contextRegisterUsers.contains(target),
                   let context = registers[.x(22)] {
                    Self.markEscape(context, into: &registers, keepingProjected: keepsProjectedInputs,
                                    keepingContextBorrowed: borrowsContextInputs)
                }
                // Stack arguments are bytes from sp upward at the call, and
                // no extent is proved here: only a callee that can take any
                // reads them. A word nothing stored (the padding in front of
                // a 16-byte-aligned argument, a store that is not modelled)
                // does not end them, and neither does a count of words.
                // A witness takes its three operands in registers.
                if !call.passesNoStackArguments, !initializesResultByCopy, case .frame(let base)? = registers[.sp] {
                    for value in Self.possibleStackArguments(from: base, in: registers, saveSlots: facts.frame.saveSlots) {
                        Self.markEscape(value, into: &registers, keepingProjected: keepsProjectedInputs,
                                        keepingContextBorrowed: borrowsContextInputs)
                    }
                }
                if let memory {
                    for input in memory.inputs {
                        if let value = beforeCall[Location(input)] {
                            Self.markEscape(value, into: &registers, keepingProjected: keepsProjectedInputs,
                                            keepingContextBorrowed: borrowsContextInputs)
                        }
                    }
                    // These stores have no memory inputs; apply their proved
                    // literals in body order using the ordinary frame owner.
                    for store in memory.stores {
                        Self.storeStack(.immediate(store.value), at: store.start, bytes: Int(store.bytes),
                            outgoing: false, from: store.source,
                            writeEffect: FrameMemoryEffect(.finite(lower: store.start, upper: store.start + store.bytes),
                                arithmetic: .wrapping), into: &registers)
                    }
                } else {
                    Self.forgetEscapedFrame(in: &registers, evidence: facts.frame.escapeEvidence)
                }
                // An escaped pointer into an allocation can be displaced
                // backward as well as forward. Any marker therefore reaches
                // the whole own context. A complete body has only
                // the explicit footprints invalidated above; retain the marker
                // for a later unproved call without applying it to this one.
                if Self.hasAsyncOwnerReach(in: registers), !boundsContextWrites {
                    // An interior pointer can also reach the parent header
                    // through a negative displacement. A previously loaded
                    // register snapshot remains a separate value.
                    for key in registers.keys where Self.isContextSlot(key) { registers[key] = nil }
                    recordUnboundedMemoryWrite?()
                }
                if registers[Self.calleeContextEscapeKey] != nil, !boundsContextWrites {
                    registers[Self.calleeParentKey] = nil
                }
            }
            if let strongSlot {
                // The release of the old word runs after the store, and a
                // `dealloc` it starts can write through any address that
                // escaped earlier. A slot such an address reaches holds
                // nothing provable afterwards.
                let reachable = Self.escapedReach(registers, evidence: facts.frame.escapeEvidence)?
                    .mayInvalidate(FrameMemoryExtent(start: strongSlot, bytes: 8)) ?? false
                Self.clearStack(from: strongSlot, to: strongSlot + 8, in: &registers)
                Self.storeStack(reachable ? .unknown : beforeCall[.x(1)] ?? .unknown, at: strongSlot, bytes: 8,
                                outgoing: false, into: &registers)
            }
            // A register that held a field of self held its value before the
            // call, and the call may write the field: `let old = a; bumpA();
            // b = old` rendered `bumpA(); self.b = self.a`, the new a, and
            // `a = x; bumpA(); b = x` the same. A store to a field already
            // forgets these; so does any call but a retain or an access
            // marker, a memory helper included, since its destination may be
            // a field.
            if !call.writesNoFields, !(insn.branchTarget.map(fieldPreservingCallees.contains) ?? false) {
                if valueSelfSnapshotOffsets.isEmpty {
                    Self.invalidateSelfFieldAliases(in: &registers)
                } else {
                    Self.freezeValueSelfFieldAliases(in: &registers, offsets: valueSelfSnapshotOffsets)
                }
                if !argumentObjectFields.isEmpty { invalidateArgumentFieldAliases(in: &registers) }
            }
            if !handledAsMemoryHelper {
                applyCallToResultBuffers(insn, site: site, initializesResultByCopy: initializesResultByCopy,
                                         into: &registers)
            }
            // Snapshot after memory/field invalidation: an unchanged register
            // does not make a symbolic field alias current after a store.
            var unwrittenResults = insn.branchTarget.flatMap { calleeUnwrittenResults[$0] } ?? []
            if !unwrittenResults.isEmpty {
                // A real typed identity function still produces its declared
                // logical result. Body transport fills only banks without
                // that contract; it never widens a typed FP result's bits.
                if call.returnsString || call.hasTupleResult { unwrittenResults = [] }
                switch call.cResult {
                case "i"?: unwrittenResults.remove(.x0)
                case "f"?, "d"?: unwrittenResults.remove(.v0)
                default: break
                }
                switch callResultBank?(call.callee) {
                case .integer?: unwrittenResults.remove(.x0)
                case .floating?, .scalarFloating?: unwrittenResults.remove(.v0)
                case .notOneRegister?: unwrittenResults = []
                default: break
                }
            }
            let keptGPResult = unwrittenResults.contains(.x0) ? registers.registerFacts.snapshotForCopy(.x(0)) : nil
            let keptFPResult = unwrittenResults.contains(.v0) ? registers.registerFacts.snapshotForCopy(.v(0)) : nil
            // AAPCS64: x0–x17 are caller-saved, so a call clobbers them.
            // x19–x28 are callee-saved — and preserving those is what carries
            // `self` and locals across a call. x18 is the platform register:
            // Apple reserves it, and nothing promises it survives a call, so
            // it is clobbered too. Kept, `mov x18, #7; bl ext; mov x0, x18`
            // rendered `return 7`.
            for index in 1...18 { registers[.x(index)] = .unknown }
            registers[.x(30)] = .unknown
            // A callee handed the context in an argument register may write
            // it. x22 itself is callee-saved state at a `bl`, and an input
            // only where `passedRegisters` carries it. A runtime entry point
            // with a fixed C arity takes only its parameters: x20 holding
            // the context at `swift_task_dealloc` is not handed to it. A
            // callee whose body reads only some registers takes only those.
            let readMask = insn.branchTarget.flatMap { calleeReadRegisters[$0] }
            if call.passedRegisters.contains(where: { location in
                if let readMask, case .x(let number) = location, number <= 28, readMask & (1 << number) == 0 { return false }
                return beforeCall[location] == .asyncContext
            }) {
                for key in registers.keys where Self.isContextSlot(key) { registers[key] = nil }
            }
            if let target = insn.branchTarget, let clobbered = calleeClobbers[target] {
                for key in clobbered { if let location = Location(key: key) { registers[location] = .unknown } }
            }
            // The vector/floating-point bank: v0–v7 and v16–v31 are caller-saved
            // (only the low 64 bits of v8–v15 survive a call). Clobbering them is
            // what stops a stale `d0` from before the call being read as the
            // call's floating-point result after it.
            for index in 0...7 { registers[.v(index)] = nil }
            for index in 8...15 {
                if let value = registers[.v(index)] {
                    registers[.v(index)] = Self.callPreservedVectorValue(value)
                }
            }
            for index in 16...31 { registers[.v(index)] = nil }
            registers.frame.removeComponents(.outgoing)
            // Swift error convention: a throwing callee returns its error in x21
            // (swifterror), so the call *redefines* x21 even though AAPCS64 marks
            // it callee-saved. Without invalidating it, a pre-call `mov x21, #0`
            // is read as a live value in the post-call error check and fabricates
            // an always-false `(0 != 0)` — a wrong render, the top severity. Gated
            // to a throwing callee (the demangled name carries ` throws`), so a C
            // or Objective-C call, where x21 is an ordinary callee-saved register
            // carrying a live value across the call, is untouched.
            // A declared throws signature does not defeat an exact proof
            // that this particular body hands the error register back.
            // Where the callee's own signature is untyped `throws`, x21
            // after the call is that call's error and no other: a token
            // of this site, so the catch's operand is nameable.
            if call.throwsByName && !call.provablyDoesNotThrow {
                if Self.leavesCallError(call), Self.mayBeArmed(registers[.x(21)]) {
                    Self.forgetCallError(of: insn.address, in: &registers)
                    registers[.x(21)] = .callError(insn.address)
                } else if call.throwsTypedError, Self.mayBeArmed(registers[.x(21)]) {
                    // A typed error leaves x21 a flag of this call alone.
                    registers[.x(21)] = .callThrew(insn.address)
                } else {
                    registers[.x(21)] = .unknown
                }
            }
            // The same convention when the name cannot say. Zeroing x21 right
            // before a call is how a caller arms swifterror, so unless the
            // callee provably does not throw, the post-call x21 is its error,
            // not that 0. Measured in SwiftData: an `@objc` thunk calling a
            // stripped throwing method rendered its error check `if (0 != 0)`
            // and its result `return 1`.
            if Self.isUnnamedErrorRegisterValue(registers[.x(21)]), !call.provablyDoesNotThrow {
                registers[.x(21)] = .callLeftError(insn.address)
            }
            if call.returnsArgument, incomingX0 != .unknown {
                // An unknown object handed through stays the call's result:
                // something is there, which an argument list keeps as `?`.
                // Taken as unknown, `objc_enumerationMutation` of an
                // autoreleased object read `objc_enumerationMutation()`.
                registers[.x(0)] = incomingX0
            } else if let source = call.retainedRegister {
                // `objc_retain_xN` retains the object in xN and returns it
                // in x0 (libobjc's first instruction is `ands x0, xN, xN`).
                // Matched as a prefix of `objc_retain`, it returned the stale
                // x0: an `@objc` thunk passed the wrong receiver and `self`.
                let copied = beforeCall.registerFacts.snapshotForCopy(.x(source))
                registers.registerFacts.installCopy(copied, at: .x(0), fallback: .unknown)
            } else if call.returnsReceiver, classDeinitCallSites?.contains(insn.address) ?? true,
                      beforeCall[.x(20)] ?? .unknown != .unknown {
                // A destroying destructor hands back the object it was
                // given. Taken as an opaque result, a subclass's release of
                // its own field after `super`'s destructor read
                // `[r + 32]`, and its own `return self` was lost.
                let copied = beforeCall.registerFacts.snapshotForCopy(.x(20))
                registers.registerFacts.installCopy(copied, at: .x(0), fallback: .unknown)
            } else if call.allocatesArray {
                // Returns the array in x0 (and its element buffer in x1); the
                // caller fills it next, so tag it with this site and its count —
                // the first argument — so those element stores can be gathered.
                let count: Int = { if case .immediate(let n) = incomingX0 { return Int(n) } else { return -1 } }()
                registers[.x(0)] = .arrayLiteral(site: insn.address, count: count)
            } else if call.returnsNeverByName {
                // A callee whose result is `Never` hands back no value. One
                // that throws still comes back, on its error path alone, and
                // x0 there is what it left or a typed error's payload
                // (lib/IRGen/GenCall.cpp, the combined result and error
                // schema), never a result: `bl stop; ret` in a `throws ->
                // Int` function read `return try stop(arg0)`, and a catch's
                // `error.code &+ 1` read `return (halt(arg0) + 1)`.
                registers[.x(0)] = .unknown
            } else if Self.leavesNoRegisterResult(
                callee: call.callee, convention: calleeConventions[insn.address],
                declaresOneRegister: Self.declaresOneRegister(callResultBank?(call.callee))
            ) {
                // The callee's body writes its result through x8, so x0 and
                // v0 hold whatever it left. A closure's printed type is not
                // its convention: one passed to a generic function is emitted
                // at that function's abstraction (`str x8, [x9]; ret` for an
                // Int), and its forwarder rendered `return closure #1 (arg0,
                // arg1, context[0x10])`.
                registers[.x(0)] = .unknown
                registers[.v(0)] = nil
            } else if call.returnsVoidByName
                        || voidCallSites.contains(insn.address)
                        || callReturnsVoid?(call.callee, site) == true {
                // A Swift callee returning Void leaves x0 holding whatever it
                // last computed. As a result, it rendered a value flowing on:
                // `OUTLINED_FUNCTION_35(Swift.Hasher._combine(0))` for a fragment
                // that takes nothing after `_combine(Swift.UInt) -> ()`.
                registers[.x(0)] = .unknown
                registers[.v(0)] = nil
            } else if callReturnsTwoDoubles?(call.callee, site) == true {
                // `[self pointFrom:x].y` is `bl; fmov d0, d1`: d0 alone is
                // one member, and x0 is no part of the result.
                registers[.x(0)] = .unknown
                for (index, name) in Self.resultWordNames.enumerated() {
                    registers[.v(index)] = .unary(.floatResult(bits: 64, upperZero: true),
                                                  .unary(.resultField(name), .callResult(insn.address)))
                }
            } else if callReturnsTwoIntegerWords?(call.callee, site) == true {
                // Neither register is the struct: `[o pairFrom:x].b - 5` is
                // `bl; sub x0, x1, #5`, and x0 read as the whole result
                // made a sum of both words `([o pairFrom:x] + ?)`.
                registers[.x(0)] = .unary(.resultField(Self.resultWordNames[0]), .callResult(insn.address))
                registers[.x(1)] = .unary(.resultField(Self.resultWordNames[1]), .callResult(insn.address))
            } else if call.hasTupleResult {
                // A register can be a tuple component, not the complete call
                // expression. Project it only when its ABI layout is proven.
                registers[.x(0)] = .unknown
                registers[.v(0)] = nil
            } else if let result = call.cResult {
                // A C function's declaration says where its result is: x0 for
                // an integer or pointer, v0 for a float or double, and
                // neither for void or a struct. Taken as x0, a run of
                // void `glVertex3f` calls nested, each the previous one's
                // argument; `NSInsetRect` returns an NSRect in d0-d3, and its
                // d0 passed on read as the whole rect. The register the
                // result is not in holds whatever the callee left there.
                registers[.x(0)] = result == "i" ? .callResult(insn.address) : .unknown
                registers[.v(0)] = (result == "f" ? CallResultBank.scalarFloating(bits: 32)
                    : result == "d" ? .scalarFloating(bits: 64) : .unknown).floatingValue(at: insn.address)
            } else if !call.returnsString, let bank = callResultBank?(call.callee), bank != .unknown {
                // A Swift signature says which register is the whole result.
                // Any other register holds one part of it or whatever the
                // callee left: `mkPair(x).a + 2` (a two-word struct in x0 and
                // x1) read `(mkPair(x) + 2)`, and a `{Int, Double}` result's d0
                // read as the whole call.
                // A result that is not one register keeps x0 and x1 as this
                // call's words, as a String's are: passed on together they
                // are the value; x0 alone is one part, which renders `?`.
                registers[.x(0)] = bank.integerValue(at: insn.address)
                registers[.v(0)] = bank.floatingValue(at: insn.address)
                if bank == .notOneRegister { registers[.x(1)] = .callResultHigh(insn.address) }
            } else {
                // The result register — x0 for integer/pointer/reference returns,
                // v0 for a floating-point one. The callee delivers into one; only
                // the register the caller actually reads next carries it forward,
                // so modelling the result in both is faithful.
                registers[.x(0)] = .callResult(insn.address)
                registers[.v(0)] = .callResult(insn.address)
                if call.returnsString { registers[.x(1)] = .callResultHigh(insn.address) }
            }
            if let keptGPResult {
                registers.registerFacts.installCopy(keptGPResult, at: .x(0), fallback: .unknown)
            }
            // The copy witness returns its destination, here the caller's
            // result buffer. Kept as an opaque call result, the pointer
            // escaped unseen: `sinkPtr(initializeWithCopy(&result, arg0))`
            // still ended `return result` (sprint #134).
            if initializesResultByCopy { registers[.x(0)] = .indirectResultPointer }
            if let keptFPResult {
                registers.registerFacts.installCopy(keptFPResult, at: .v(0), fallback: .unknown)
            }
            // A literal body may physically preserve a pointer even where a
            // logical result convention erases its register value. Retain MAY
            // reach when that transport fell out of what this trace follows.
            if keepsProjectedInputs, case .literalStores(_, _, let outputs?) = bodyEffect {
                for (key, value) in beforeCall.registerFacts.exactValues
                where Self.projectedOrigin(of: value, in: beforeCall) != nil {
                    let overwritten = outputs.contains { Location($0.destination) == key }
                    if !overwritten, Self.projectedOrigin(of: registers[key] ?? .unknown, in: registers) == nil,
                       !Self.containsFrame(registers[key] ?? .unknown) {
                        if key == .x(0), registers[key] == .callResult(insn.address),
                           let origin = Self.projectedOrigin(of: value, in: beforeCall) {
                            // A new logical producer can carry the same physical
                            // bits. Keep MAY reach without substituting its value.
                            registers.keepProjectedOrigin(origin, at: insn.address)
                        } else {
                            registers[Self.frameEscapeAllKey] = .immediate(1)
                        }
                    }
                }
            }
            // A complete noncapturing body can borrow a context pointer, but
            // the ordinary logical-result model may hide still-live physical
            // bits in a caller-saved register. If that provenance disappeared
            // without a proved literal overwrite, retain whole-context MAY
            // reach for every later unproved call.
            if borrowsContextInputs, case .literalStores(_, _, let outputs?) = bodyEffect {
                for (key, value) in beforeCall.registerFacts.exactValues where Self.containsContext(value) {
                    // A complete output list names every physical write.
                    // BL itself replaces x30; all other untouched registers
                    // may still contain their entry bits after logical ABI
                    // clobbering has hidden their provenance.
                    if key == .x(30) { continue }
                    let overwritten = outputs.contains { Location($0.destination) == key }
                    if !overwritten, !Self.containsContext(registers[key] ?? .unknown) {
                        Self.markEscape(value, into: &registers)
                    }
                }
            }
            registers[Self.selfFreshKey] = nil
            // AAPCS64 does not preserve NZCV across a call.
            registers[Self.flagsKey] = nil
            registers[Self.flagsWidthKey] = nil
            return
        }
        let hadSelf = registers[Self.selfFreshKey]
        let spBefore = registers[.sp]
        // A plain store to an exact slot of this frame that no escaped frame
        // address can reach: it cannot change memory read through any other
        // pointer, such as a probed allocation's size. An escaped local
        // reaches only its own object (a GoodLinks function passes a stale
        // local's address in x8 to a call before spilling each allocation's sp
        // far below it), and a dynamic allocation's marker escapes no frame
        // region.
        let storesOnlyToOwnFrame: Bool = {
            guard let detail = insn.detail,
                  insn.text.hasPrefix("st"), !detail.writeback, !detail.postIndex,
                  case .stackSlot(let key)? = memoryTarget(detail, in: registers),
                  let start = Self.stackOffset(from: key), let bytes = Self.accessBytes(detail)
            else { return false }
            return !(Self.escapedReach(registers, evidence: facts.frame.escapeEvidence)?.mayInvalidate(
                FrameMemoryExtent(start: start, bytes: Int64(bytes))) ?? false)
        }()
        let inputs = noteFrameMemoryWrite(insn, into: &registers, frame: facts.frame)
        if !argumentObjectFields.isEmpty, let detail = insn.detail { noteArgumentObjectWrite(detail, into: &registers) }
        if let detail = insn.detail { noteSelfFieldMayWrite(detail, into: &registers, facts: facts) }
        apply(insn, into: &registers, recordAccess: recordAccess,
              recordArrayElement: recordArrayElement, recordSlotStore: recordSlotStore,
              recordUnboundedMemoryWrite: recordUnboundedMemoryWrite, recordFieldAlias: recordFieldAlias,
              recordFrameRead: recordFrameRead,
              recordFrameLoad: recordFrameLoad,
              writesFreshAllocation: storesIntoTaskAllocation(insn, registers: registers, facts: facts))
        // A frame address or context pointer transformed beyond the tracer's
        // arithmetic still points where it did, at an offset nothing tracks.
        if inputs.frame || inputs.context, let detail = insn.detail {
            let written = detail.writtenRegisterKeys.map { Location(key: $0).flatMap { registers[$0] } }
            if inputs.frame, written.contains(where: {
                $0.map { !Self.containsFrame($0) && Self.projectedOrigin(of: $0, in: registers) == nil } ?? true
            }) {
                registers[Self.frameEscapeAllKey] = .immediate(1)
            }
            if inputs.context, written.contains(where: { $0.map { !Self.containsContext($0) } ?? true }) {
                registers[.contextEscaped(0)] = .immediate(1)
                registers[Self.calleeContextEscapeKey] = .immediate(1)
            }
        }
        // sp moved below k by a non-constant amount allocates below k.
        if let sp = registers[.sp], let base = Self.allocationBase(sp) {
            registers[.frameDynamic(base)] = .immediate(1)
        }
        Self.noteProbedAllocation(insn, spBefore: spBefore, storesOnlyToOwnFrame: storesOnlyToOwnFrame,
                                  summaryProven: summaryProvenAllocations.contains(insn.address),
                                  into: &registers)
        if Self.writesSwiftSelf(insn) {
            registers[Self.selfFreshKey] = .immediate(1)
        } else {
            registers[Self.selfFreshKey] = hadSelf
        }
    }

    /// Runtime entry points that write no field of any object.
    private static let fieldPreservingRuntimeCalls: Set<String> = [
        "swift_retain", "swift_retain_n", "swift_nonatomic_retain", "swift_nonatomic_retain_n",
        "swift_bridgeObjectRetain", "swift_bridgeObjectRetain_n", "swift_nonatomic_bridgeObjectRetain",
        "swift_unknownObjectRetain", "swift_unknownObjectRetain_n", "swift_nonatomic_unknownObjectRetain",
        "objc_retain", "objc_retainAutorelease", "objc_retainAutoreleasedReturnValue",
        "objc_claimAutoreleasedReturnValue", "objc_unsafeClaimAutoreleasedReturnValue",
        "objc_retainAutoreleaseReturnValue", "objc_autorelease", "objc_autoreleaseReturnValue",
        "objc_retainBlock", "swift_beginAccess", "swift_endAccess",
    ]

    /// N for `objc_retain_xN`, the register-specific retain stub.
    static func retainedRegister(_ name: String) -> Int? {
        let prefix = "objc_retain_x"
        guard name.hasPrefix(prefix), let n = Int(name.dropFirst(prefix.count)), (0...28).contains(n) else { return nil }
        return n
    }

    /// AAPCS64 register snapshot shared by normal calls and possible tail-call
    /// branches. Keeping the construction identical prevents the two output
    /// paths from disagreeing about the same register state.
    /// `saveSlots` ends the stack arguments: the words stored upward from sp
    /// stop at the prologue's register save area, as the escape at a call
    /// does, and the frame record is no argument.
    private static func snapshot(_ registers: State, saveSlots: Set<Int64>) -> CallSite {
        let args = (0...7).map { registers[.x($0)] ?? .unknown }
        var stackArguments: [AbstractValue] = []
        var stackArgumentWidths: [Int] = []
        var packedStackArguments: [Int: PackedStackArgument] = [:]
        if case .frame(let stackBase)? = registers[.sp] {
            for slot in 0..<16 {
                let offset = stackBase + Int64(slot * 8)
                guard !saveSlots.contains(offset), let value = registers.frame[offset, .outgoing] else { break }
                stackArguments.append(value)
                if case .immediate(let bytes)? = registers.frame[offset, .width], bytes <= 8 {
                    stackArgumentWidths.append(Int(bytes))
                } else {
                    stackArgumentWidths.append(0)
                }
            }
            // Apple arm64 packs stack arguments to their own alignment, so
            // a narrow one can begin inside a slot.
            for byte in 0 ..< stackArguments.count * 8 where byte % 8 != 0 {
                let offset = stackBase + Int64(byte)
                guard let value = registers.frame[offset, .outgoing],
                      case .immediate(let bytes)? = registers.frame[offset, .width], bytes > 0, bytes < 8
                else { continue }
                packedStackArguments[byte] = PackedStackArgument(value: value, bytes: Int(bytes))
            }
        }
        return CallSite(
            arguments: trimTrailingUnknown(args) ?? [],
            // Consumers supply the ABI width. Keep scalar-result precision here;
            // projecting to D now would lose narrow results before those reads.
            floatArguments: (0...7).map { scalarView(registers[.v($0)] ?? .unknown, bits: 64, interpretResult: false) },
            stackArguments: stackArguments,
            stackArgumentWidths: stackArgumentWidths,
            packedStackArguments: packedStackArguments,
            // Only when freshly set for *this* Swift call — see selfFreshKey.
            // The result pointer parked in callee-saved x20 (`mov x20, x8`) is
            // never a receiver, however fresh the write.
            selfValue: registers[selfFreshKey] != nil && !isResultPointer(registers[.x(20)])
                ? (registers[.x(20)] ?? .unknown) : .unknown,
            // An error register that names no error renders as none, and
            // alone it is no state for the site: recorded, it changed how
            // the arguments of a callee of unproven arity were laid out.
            errorValue: isUnnamedErrorRegisterValue(registers[.x(21)]) ? .unknown : registers[.x(21)] ?? .unknown,
            indirectResult: registers[.x(8)] ?? .unknown,
            x20Value: isResultPointer(registers[.x(20)]) ? .unknown : (registers[.x(20)] ?? .unknown)
        )
    }

    /// Marks that x20 was written since the last call, i.e. that the caller set
    /// it up *for the upcoming call*.
    ///
    /// x20 is callee-saved, so a value placed there for one call survives into
    /// later ones. Without this, a Swift callee whose `self` isn't in x20 at all
    /// — `Double.write(to:)`, whose self is a Double in d0 — would inherit the
    /// previous call's x20 and report it as its own `self`. Requiring a fresh
    /// write trades a missed `self` (when the compiler doesn't re-materialise an
    /// unchanged x20) for never inventing one.
    private static let selfFreshKey = Location.selfFresh

    private static func writesSwiftSelf(_ insn: Instruction) -> Bool {
        guard let detail = insn.detail else { return false }
        func isX20(_ register: PhysReg) -> Bool { register.kind == .gpr && register.number == 20 }
        // Branches write no general register.
        if let flow = insn.controlFlow, flow != .sequential { return false }
        switch detail.id {
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STNP,
             AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
            // These name a register first but read it.
            return false
        case AARCH64_INS_LDP, AARCH64_INS_LDNP:
            return detail.operands.prefix(2).contains { $0.operand.register.map(isX20) ?? false }
        default:
            return detail.operands.first?.operand.register.map(isX20) ?? false
        }
    }

    /// Meet (∧) of predecessor states: a register keeps its value only when all
    /// predecessors agree; otherwise it becomes unknown (absent).
    ///
    /// The one exception is the result-buffer poison marker, which is a union:
    /// a result pointer that escaped on ANY incoming path leaves the buffer
    /// unprovable at the join, even where the other paths agree on its contents.
    /// Whether two block states prove the same facts. A plain register that
    /// is `.unknown` and one that is absent claim the same nothing, but the
    /// meet drops a key where a write stores `.unknown`, so comparing the
    /// dictionaries literally saw a loop's x9 flip between the two forever:
    /// WeatherRadio's grid sampler (20 blocks) never converged and replayed an
    /// unconverged state. Marker keys (`result.whole`, `result.poison`, the
    /// fresh-self flag) mean something by presence and compare literally,
    /// as do incoming slots (offset 0 and up), which read the caller's bytes
    /// while absent. A word of the function's own frame reads as unknown
    /// either way: one GoodLinks function's slot at -256 flipped between the
    /// two around a ten-block loop and hit the bound once the probe proof
    /// kept its frame across the loop's calls.
    static func sameFacts(_ a: State?, _ b: State) -> Bool {
        guard let a else { return false }
        if a == b { return true }
        for key in Set(a.keys).union(b.keys) where a[key] != b[key] {
            let ownFrameWord: Bool = if case .stack(let offset) = key { offset < 0 } else { false }
            guard key.isNumberedRegister || ownFrameWord,
                  (a[key] ?? .unknown) == .unknown, (b[key] ?? .unknown) == .unknown
            else { return false }
        }
        return true
    }

    /// Self's isa where the paths disagree only on how they hold it: one
    /// read it from field 0 (`.selfFieldValue(0)`), another kept it across
    /// a call (`.selfIsaSnapshot`). Both are the word at self + 0, a class's
    /// metadata, which no call changes, so the join keeps the snapshot.
    /// Only while self itself is the same on every path: some register or
    /// frame slot holds `.selfPointer` in each state. A loop that loads the
    /// isa before it and calls in its body (CompilerPluginMessageListener.main:
    /// `ldr x22, [x20]; loop: bl …; tbnz …`) joined the two and lost it.
    private static func keepSelfIsa(from states: [State], into accumulator: inout State) {
        func isIsa(_ value: AbstractValue?) -> Bool {
            value == .selfFieldValue(offset: 0) || value == .selfIsaSnapshot
        }
        guard states.count > 1, let first = states.first,
              accumulator.contains(where: { key, value in
                  value == .selfPointer && { if case .x = key { true } else if case .stack = key { true } else { false } }()
              })
        else { return }
        for (key, value) in first where accumulator[key] == nil && holdsValue(key) && isIsa(value) {
            if states.allSatisfy({ isIsa($0[key]) }) { accumulator[key] = .selfIsaSnapshot }
        }
    }

    static func meet(_ states: [State]) -> State {
        guard var accumulator = states.first else { return [:] }
        for state in states.dropFirst() {
            accumulator = accumulator.intersecting(with: state)
        }
        // One path may have crossed a call and frozen an incoming value-self
        // field while another has not. Both still carry the same entry word;
        // the joined name must be the snapshot, never the current field.
        if states.count > 1, let first = states.first {
            for key in first.keys where accumulator[key] == nil && holdsValue(key) {
                let values = states.compactMap { $0[key] }
                guard values.count == states.count else { continue }
                let offsets = values.reduce(into: Set<Int>()) { $0.formUnion(entrySnapshotOffsets(in: $1)) }
                guard !offsets.isEmpty else { continue }
                let normalized = values.compactMap { entrySnapshot($0, offsets: offsets) }
                if normalized.count == values.count, let value = normalized.first,
                   normalized.allSatisfy({ $0 == value }) {
                    accumulator[key] = value
                }
            }
        }
        keepSelfIsa(from: states, into: &accumulator)
        keepErrorRegister(from: states, into: &accumulator)
        if states.contains(where: { $0[resultPoisonKey] != nil }) {
            accumulator[resultPoisonKey] = .immediate(1)
        }
        // An address that escaped on any incoming path is reachable here, and
        // one the join drops from a register or slot is no longer followed:
        // it escapes. Copies (`.outgoing`), widths and the awaited callee's
        // parent header are not places this function keeps its pointers.
        for state in states {
            for (key, payload) in state.nonRegisterEntries {
                if case .projectedFrameOrigin(let site) = key, let origin = ProjectedFrameOrigin(payload) {
                    accumulator.keepProjectedOrigin(origin, at: site)
                }
            }
        }
        var dropped: [AbstractValue] = []
        var unsizedSlots: [Int64] = []
        var unsizedFlags = false
        for state in states {
            // Frame identities keep the old ordered MAY payload union here,
            // not in the earlier raw must intersection/self-isa phase.
            accumulator.reach.formUnion(state.reach)
            state.registerFacts.forEachLostExact(comparedWith: accumulator.registerFacts) { key, value in
                if holdsValue(key), containsFrame(value) || projectedOrigin(of: value, in: state) != nil || containsContext(value) || isResultPointer(value) { dropped.append(value) }
            }
            for (key, value) in state.nonRegisterEntries {
                if isEscapeMarker(key) {
                    accumulator[key] = value
                } else if accumulator[key] != value {
                    if key == .flagsWidth {
                        unsizedFlags = true
                    } else if holdsValue(key), containsFrame(value) || projectedOrigin(of: value, in: state) != nil || containsContext(value) || isResultPointer(value) {
                        dropped.append(value)
                    }
                }
            }
            // Compare against the self-isa-repaired, pre-veto accumulator,
            // exactly as the old component dictionary did.
            state.frame.forEachMismatch(comparedWith: accumulator.frame, fields: [.width, .bank]) {
                offset, _, _ in unsizedSlots.append(offset)
            }
            state.frame.forEachLostValue(comparedWith: accumulator.frame) { value in
                if containsFrame(value) || projectedOrigin(of: value, in: state) != nil || containsContext(value) || isResultPointer(value) { dropped.append(value) }
            }
        }
        // A slot is known only at the width stored to it. Where the paths
        // stored different widths, the bytes beyond the narrower store are
        // whatever was there before: a value the paths agree on, read at the
        // wider width, claimed bytes one path never wrote. (A value equal at
        // two widths is unchanged by narrowing, which no address is, so no
        // pointer is lost here.) Flags are known only at the width of their
        // compare: the same constants overflow at 32 bits and not at 64.
        for offset in unsizedSlots { accumulator[.stack(offset)] = nil }
        if unsizedFlags { accumulator[.flags] = nil }
        for value in dropped { markEscape(value, into: &accumulator) }
        return accumulator
    }

    // MARK: - Indirect result buffers

    /// The buffer-contents keys: `.result(offset:bytes:)` for a store through the
    /// incoming x8, plus the whole-buffer and poison markers. They live in the
    /// register map so the block meet treats them like any other slot.
    private static let resultWholeKey = Location.resultWhole
    private static let resultPoisonKey = Location.resultPoison
    private static func resultKey(_ offset: Int, bytes: Int) -> Location { .result(offset: offset, bytes: Int32(clamping: bytes)) }
    private static func resultOffset(from key: Location) -> (offset: Int, bytes: Int)? {
        if case .result(let offset, let bytes) = key { return (offset, Int(bytes)) }
        return nil
    }

    /// Whether a value is (an alias of) the incoming result pointer.
    private static func isResultPointer(_ value: AbstractValue?) -> Bool {
        switch value {
        case .indirectResultPointer?, .indirectResultField?: return true
        default: return false
        }
    }

    private static func poisonResult(_ registers: inout State) {
        registers[resultPoisonKey] = .immediate(1)
    }

    private static func hasResultContents(_ registers: State) -> Bool {
        registers[resultWholeKey] != nil || registers[resultPoisonKey] != nil || registers[.resultTracked] != nil
    }

    /// Record a store of `bytes` bytes at `offset` of the result buffer. A store
    /// wider than a word (a `q` register) is split into words; one whose value is
    /// not word-decomposable fills its words with `.unknown`, which still counts
    /// as covering the field (its VALUE is unknown, the write is not). A store
    /// over a whole-buffer call fill is a partial overwrite: the buffer is then
    /// neither the call's result nor a complete set of stores, so it poisons.
    private static func storeResult(_ value: AbstractValue, at offset: Int, bytes: Int, into registers: inout State) {
        registers[.resultTracked] = .immediate(1)
        // The opaque entry buffer can occupy caller-owned stack memory.
        // Forget its possible aliases, retaining any pointer reach we lose.
        forgetCallerOwnedFrame(into: &registers)
        if registers[resultWholeKey] != nil {
            registers[resultWholeKey] = nil
            poisonResult(&registers)
        }
        // An overlapping earlier store is superseded (a word store over a byte
        // store, or the reverse).
        let range = offset ..< (offset + bytes)
        for key in registers.keys {
            guard let existing = resultOffset(from: key),
                  (existing.offset ..< (existing.offset + existing.bytes)).overlaps(range)
            else { continue }
            registers[key] = nil
        }
        if bytes > 8 {
            let words: [AbstractValue]
            if case .aggregate(let packed) = value { words = packed } else { words = [] }
            for index in 0 ..< (bytes / 8) {
                registers[resultKey(offset + index * 8, bytes: 8)] = index < words.count ? words[index] : .unknown
            }
        } else {
            registers[resultKey(offset, bytes: bytes)] = value
        }
    }

    private static func forgetCallerOwnedFrame(into registers: inout State) {
        forgetFrame(in: &registers, effect: FrameMemoryEffect(.atOrAbove(0), arithmetic: .checked))
    }

    /// The buffer state at a `ret`.
    private static func indirectResultExit(_ registers: State) -> IndirectResultExit {
        var exit = IndirectResultExit()
        exit.poisoned = registers[resultPoisonKey] != nil
        if case .callResult(let site)? = registers[resultWholeKey] { exit.whole = site }
        if case .loadedFrom(.callResult(let site), offset: 0)? = registers[resultWholeKey] { exit.copyInitialized = site }
        for (key, value) in registers {
            guard let location = resultOffset(from: key) else { continue }
            exit.stores[location.offset] = IndirectResultExit.Store(bytes: location.bytes, value: value)
        }
        return exit
    }

    /// Whether this instruction uses a result-pointer register in a role the
    /// tracker does not model: anything other than a copy (`mov`), a constant
    /// offset (`add`/`sub` immediate), a memory base with a constant
    /// displacement, or a spill of the pointer itself to the stack. Any other
    /// use (`csel`, a register-indexed address, arithmetic with a register, a
    /// shifted operand, …) derives an alias the tracker then cannot see stores
    /// through, so the buffer must be treated as unprovable from here on.
    private func derivesUntrackedResultAlias(_ detail: StructuredInsn, in registers: State) -> Bool {
        let holdsPointer: (StructuredOperandInfo) -> Bool = { operand in
            guard let register = operand.operand.register else { return false }
            return Self.isResultPointer(registers[Location(register)])
        }
        let operands = detail.operands
        // Memory operands: a result-pointer base is modelled only with no index
        // register; a result pointer as the INDEX is never modelled.
        for operand in operands {
            if case .memory(let base, let index, _) = operand.operand {
                if let index, Self.isResultPointer(registers[Location(index)]) { return true }
                if let base, Self.isResultPointer(registers[Location(base)]) {
                    if index != nil { return true }
                    if detail.writeback { return true } // pre/post-index rewrites the pointer
                }
            }
        }
        let registerSources = operands.enumerated().filter { $0.element.operand.register != nil }
        guard registerSources.contains(where: { holdsPointer($0.element) }) else { return false }
        switch detail.id {
        case AARCH64_INS_MOV:
            return false
        case AARCH64_INS_ADD, AARCH64_INS_SUB:
            // `add xd, xptr, #imm` is a field address (modelled); the destination
            // merely having held the pointer is an overwrite. A register addend
            // or a pointer on the right-hand side derives an untracked alias.
            guard operands.count >= 3 else { return true }
            if operands[2].shiftedImmediate != nil { return false }
            return holdsPointer(operands[1]) || holdsPointer(operands[2])
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP, AARCH64_INS_STNP,
             AARCH64_INS_STRB, AARCH64_INS_STURB, AARCH64_INS_STRH, AARCH64_INS_STURH:
            // Storing the pointer itself is fine only into a stack slot (a spill
            // the tracker reloads by key); into any other memory it escapes.
            // A pointer used only as the base is the modelled case.
            let storesPointerValue = operands.prefix(detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP ? 2 : 1)
                .contains(where: holdsPointer)
            guard storesPointerValue else { return false }
            if case .stackSlot? = memoryTarget(detail, in: registers) { return false }
            return true
        case AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP, AARCH64_INS_LDNP,
             AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_LDRH, AARCH64_INS_LDURH,
             AARCH64_INS_LDRSB, AARCH64_INS_LDURSB, AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
             AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
            // A load through the pointer is modelled; the destination register
            // merely having held the pointer is an overwrite.
            return false
        case AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
            // Comparing the pointer derives nothing stored through.
            return false
        default:
            // Any other instruction reading the pointer (a `csel`, `orr`, `lsl`,
            // `madd`, …) derives an alias; one that only WRITES a register that
            // held it is an overwrite and harmless.
            let reads = registerSources.dropFirst()
            if detail.id == AARCH64_INS_LDP || detail.id == AARCH64_INS_LDNP { return false }
            return reads.contains(where: { holdsPointer($0.element) })
        }
    }

    /// Whether a call is `initializeWithCopy(dest, src, T)` loaded from the
    /// value witness table of a generic parameter's metadata (`ldur x8, [T,
    /// #-8]; ldr x8, [x8, #0x10]; blr x8`, ValueWitness.def), passed that
    /// same metadata as T, with the function's whole incoming result pointer
    /// as dest. The witness leaves dest initialized and src valid. Declined
    /// when the buffer already has contents (a store, a fill, a poison: a
    /// copy witness needs an uninitialized destination), when a field of the
    /// result is the destination, and when any other argument register
    /// holds a result pointer (an overlapping source, or a stale alias).
    private static func copyWitnessInitializesResult(
        target: AbstractValue?, site: CallSite, in registers: State
    ) -> Bool {
        guard case .loadedFrom(.loadedFrom(let metadata, offset: -8), offset: 0x10)? = target,
              case .genericMetadata = metadata,
              site.arguments.count >= 3, site.arguments[0] == .indirectResultPointer,
              site.arguments[2] == metadata,
              !site.arguments.dropFirst().contains(where: { isResultPointer($0) }),
              !hasResultContents(registers)
        else { return false }
        return true
    }

    /// What a call does to the result buffers in play:
    ///
    /// - The caller's OWN result pointer in an argument register escapes (the
    ///   callee may write anything through it), except for the fixed-ABI memory
    ///   helpers, which are modelled as the copies they are.
    /// - The caller's own result pointer forwarded in x8 means the callee writes
    ///   the caller's result: the whole buffer becomes that call's result, but
    ///   only for a callee proven to write through x8. A callee proven direct
    ///   ignores x8; an unknown callee poisons, since x8 may be a scratch value
    ///   or a real forward and the two cannot be told apart.
    /// - x8 pointing into the caller's frame means a proven indirect callee
    ///   writes its result there: those slots become words of the call's result
    ///   when the size is known. (The escaped-local invalidation in `transfer`
    ///   has already forgotten the slots any callee could have written.)
    private func applyCallToResultBuffers(
        _ insn: Instruction, site: CallSite, initializesResultByCopy: Bool = false, into registers: inout State
    ) {
        // A proved copy witness wrote one whole value of its type at the
        // result pointer and returned that pointer. The buffer is what the
        // returned pointer addresses, which is no callee's x8 result
        // (`.callResult` under this key). x8 is no input of a witness, so a
        // result pointer left there is not forwarded. The buffer can lie in
        // the caller's frame, as for any store through the pointer.
        if initializesResultByCopy {
            Self.forgetCallerOwnedFrame(into: &registers)
            registers[Self.resultWholeKey] = .loadedFrom(.callResult(insn.address), offset: 0)
            return
        }
        // Only the argument registers can hand the pointer to a callee: Swift
        // never passes an indirect-result address on the stack, so a spill of
        // it at `[sp]` (which the snapshot speculatively lists as a possible
        // stack argument) is a frame slot, not an escape.
        if site.arguments.contains(where: { Self.isResultPointer($0) }) { Self.poisonResult(&registers) }

        let convention = calleeConventions[insn.address]
        switch registers[.x(8)] {
        case .indirectResultPointer?:
            if convention != .direct { Self.forgetCallerOwnedFrame(into: &registers) }
            switch convention {
            case .indirect?:
                for key in registers.keys where Self.resultOffset(from: key) != nil { registers[key] = nil }
                registers[Self.resultWholeKey] = .callResult(insn.address)
            case .direct?:
                break
            case nil:
                Self.poisonResult(&registers)
            }
        case .indirectResultField?:
            if convention != .direct { Self.forgetCallerOwnedFrame(into: &registers) }
            // A callee filling only part of the buffer is not reconstructed.
            if convention != .direct { Self.poisonResult(&registers) }
        case .frame(let base)?:
            switch convention {
            case .direct?:
                break
            case .indirect(let size?)?:
                Self.clearStack(from: base, to: base + Int64(size), in: &registers)
                for offset in stride(from: 0, to: size, by: 8) {
                    registers.frame.patch(at: base + Int64(offset),
                        value: .assign(.indirectCallResultWord(site: insn.address, offset: offset)),
                        width: .assign(.immediate(UInt64(min(8, size - offset)))), bank: .erase)
                }
            case .indirect(nil)?, nil:
                break // already forgotten by the escaped-local invalidation above
            }
        default:
            break
        }
    }

    /// Drop the stack slots in `[from, to)` (`to == nil`: every slot at or above
    /// `from`), the region a callee may have written through x8.
    private static func clearStack(from: Int64, to: Int64?, in registers: inout State) {
        registers.frame.clearValueStarts(from: from, to: to, removing: [.value, .width])
    }

    /// Model `memcpy`/`memmove`/`memset` (and the compiler's outlined
    /// `__swift_memcpyN_M` value-witness copies) as the stores they perform, so a
    /// result assembled in a local and then copied into the x8 buffer, or a
    /// buffer zeroed with `memset`, is tracked rather than lost. Only a constant
    /// length is modelled; anything else falls through to the generic call
    private struct CompleteCallPlan {
        struct Store {
            let address: AbstractValue
            let bytes: Int
            let value: UInt64
            let source: PhysReg
        }
        let stores: [Store]
        let outputs: [(PhysReg, AbstractValue)]
        let frameInputs: [AbstractValue]
    }

    /// Instantiate the entire entry-rooted body before committing any effect.
    /// Unsupported spaces or arithmetic retain the ordinary conservative call.
    private func completeCallPlan(_ effect: CalleeMemoryEffect, at site: UInt64, call: CallFacts, before: State) -> CompleteCallPlan? {
        guard case .literalStores(let stores, let inputs, let outputs?) = effect,
              !stores.isEmpty || outputs.contains(where: { if case .input = $0.value { true } else { false } })
        else { return nil }
        // This adapter imports memory effects and entry-rooted register
        // transport. A constant-only or RET-only leaf keeps the ordinary
        // logical call result. Typed direct results also need that contract:
        // replacing a String's two result words by unrelated literals loses
        // their grouping; replacing a scalar's producer loses its evaluation.
        if call.returnsString || call.hasTupleResult { return nil }
        if let result = call.cResult, result != "v" { return nil }
        if let bank = callResultBank?(call.callee), bank != .unknown {
            // Reading x8 alone does not settle a conflicting direct-return
            // contract. Only a known-size wide indirect layout is projected.
            guard bank == .notOneRegister,
                  case .indirect(let size?)? = calleeConventions[site], size > 0 else { return nil }
        }
        func offset(_ value: AbstractValue, by delta: Int64) -> AbstractValue? {
            if delta == 0 { return value == .unknown ? nil : value }
            switch value {
            case .frame(let base):
                let (sum, overflow) = base.addingReportingOverflow(delta)
                return overflow ? nil : .frame(sum)
            case .indirectResultPointer:
                guard let value = Int(exactly: delta), value >= 0 else { return nil }
                return .indirectResultField(offset: value)
            case .indirectResultField(let base):
                guard let amount = Int(exactly: delta) else { return nil }
                let (sum, overflow) = base.addingReportingOverflow(amount)
                return overflow || sum < 0 ? nil : .indirectResultField(offset: sum)
            case .immediate(let bits):
                let result = delta > 0 ? bits.addingReportingOverflow(UInt64(delta))
                    : bits.subtractingReportingOverflow(delta.magnitude)
                return result.overflow ? nil : .immediate(result.partialValue)
            default: return nil
            }
        }
        func root(_ register: PhysReg) -> AbstractValue? {
            guard !(register.kind == .gpr && register.number == 30),
                  let value = before[Location(register)], value != .unknown else { return nil }
            return value
        }
        // Even a nonstandard input is part of this proof transaction.
        var frameInputs: [AbstractValue] = []
        for input in inputs {
            guard let value = root(input) else { return nil }
            if Self.containsFrame(value) { frameInputs.append(value) }
        }
        var resolved: [CompleteCallPlan.Store] = []
        for store in stores {
            guard let base = root(store.base), let address = offset(base, by: store.offset),
                  let bytes = Int(exactly: store.bytes), [1, 2, 4, 8].contains(bytes) else { return nil }
            switch address {
            case .frame(let start):
                guard !start.addingReportingOverflow(store.bytes).overflow else { return nil }
            case .indirectResultPointer: break
            case .indirectResultField(let start):
                guard start >= 0, !start.addingReportingOverflow(bytes).overflow else { return nil }
            default: return nil
            }
            resolved.append(.init(address: address, bytes: bytes, value: store.value, source: store.source))
        }
        var writes: [(PhysReg, AbstractValue)] = []
        for output in outputs {
            let value: AbstractValue
            switch output.value {
            case .literal(let bits): value = .immediate(bits)
            case .vector128(let low, let high): value = .aggregate([.immediate(low), .immediate(high)])
            case .input(let input, let delta):
                guard let base = root(input), let result = offset(base, by: delta) else { return nil }
                value = result
            case .unknown: return nil
            }
            writes.append((output.destination, value))
        }
        return CompleteCallPlan(stores: resolved, outputs: writes, frameInputs: frameInputs)
    }

    /// A known context-relative footprint can forget its affected bytes
    /// without inventing an allocation identity for an unknown pointer.
    private static func failedCallContextTarget(
        _ input: AbstractValue?, offset: Int64, bytes: Int64
    ) -> MemoryTarget? {
        let context: AbstractValue
        let baseOffset: Int64
        switch input {
        case .asyncContext?: context = .asyncContext; baseOffset = 0
        case .asyncCalleeContext?: context = .asyncCalleeContext; baseOffset = 0
        case .binary(.add, let root, .immediate(let bits))?:
            guard root == .asyncContext || root == .asyncCalleeContext,
                  let delta = Int64(exactly: bits) else { return nil }
            context = root
            baseOffset = delta
        default: return nil
        }
        let (start, overflow) = baseOffset.addingReportingOverflow(offset)
        let (_, endOverflow) = start.addingReportingOverflow(bytes)
        guard !overflow, !endOverflow, bytes > 0, let relative = Int(exactly: start)
        else { return nil }
        return context == .asyncContext ? .asyncSlot(relative) : .asyncCalleeSlot(relative)
    }

    /// A failed MUST transaction still has its body's MAY writes. Known frame
    /// footprints forget cached words; other destinations can alias an async
    /// context or the caller's result buffer.
    /// Only the full extent of a proved private-frame write is disjoint; no
    /// literal or register output from the failed transaction is installed.
    private func invalidateFailedCallWrites(
        _ effect: CalleeMemoryEffect, before: State, into registers: inout State,
        recordUnboundedMemoryWrite: (() -> Void)? = nil
    ) {
        guard case .literalStores(let stores, _, _) = effect else { return }
        for store in stores {
            let target: MemoryTarget?
            // BL replaces LR. Its callee-entry value is not a frame alias
            // the caller happened to have in x30 before the call.
            let input: AbstractValue? = store.base.kind == .gpr && store.base.number == 30
                ? nil : before[Location(store.base)]
            if case .frame(let base)? = input {
                let (start, overflow) = base.addingReportingOverflow(store.offset)
                target = overflow ? nil : .stackSlot(Self.stackKey(start))
                // Fallback escape reach starts at the input base, so it
                // cannot cover a negative store displacement below that
                // base. Forget this MAY footprint through the frame owner.
                let (end, endOverflow) = start.addingReportingOverflow(store.bytes)
                let write: FrameMemoryEffect = !overflow && !endOverflow && store.bytes > 0
                    ? FrameMemoryEffect(.finite(lower: start, upper: end), arithmetic: .checked)
                    : FrameMemoryEffect(arithmetic: .checked, everything: true)
                Self.forgetFrame(in: &registers, effect: write)
            } else {
                if let input, let origin = Self.projectedOrigin(of: input, in: before) {
                    let writes = store.offset == 0 && store.bytes > 0
                        ? origin.writeEffect : ProjectedFrameOrigin.whole.writeEffect
                    Self.forgetFrame(in: &registers, effect: writes)
                }
                target = Self.failedCallContextTarget(input, offset: store.offset, bytes: store.bytes)
            }
            let bytes = Int(exactly: store.bytes)
            if invalidateAsyncMemoryForWrite(target, bytes: bytes, into: &registers) {
                recordUnboundedMemoryWrite?()
            }
            invalidateResultMemoryForWrite(target, bytes: bytes, into: &registers)
        }
    }

    private func applyCompleteCall(_ plan: CompleteCallPlan, at site: UInt64, before: State, into registers: inout State,
        recordUnboundedMemoryWrite: (() -> Void)? = nil
    ) {
        // Retain the existing durable MAY reach for later unproved calls,
        // including outlined inputs outside the ordinary argument registers.
        // This complete call itself performs only the writes below.
        for input in plan.frameInputs { Self.markFrameEscape(input, into: &registers) }
        // Address spaces are dispatched through the same owners as local
        // stores. Only literals enter memory; exact address outputs stay in
        // registers and retain their provenance for subsequent writes/escapes.
        var invalidatesFields = false
        for store in plan.stores {
            let target: MemoryTarget
            switch store.address {
            case .frame(let start): target = .stackSlot(Self.stackKey(start))
            case .indirectResultPointer: target = .resultSlot(0)
            case .indirectResultField(let start): target = .resultSlot(start)
            default: continue // rejected while preparing the transaction
            }
            if invalidateAsyncMemoryForWrite(target, bytes: store.bytes, into: &registers) {
                recordUnboundedMemoryWrite?()
            }
            invalidateResultMemoryForWrite(target, bytes: store.bytes, into: &registers)
            if !Self.isPrivateFrameWrite(target, bytes: store.bytes) {
                invalidatesFields = true
                Self.invalidateSelfFieldAliases(in: &registers)
                if !argumentObjectFields.isEmpty { invalidateArgumentFieldAliases(in: &registers) }
            }
            switch store.address {
            case .frame(let start):
                Self.storeStack(.immediate(store.value), at: start, bytes: store.bytes,
                    outgoing: false, from: store.source,
                    writeEffect: FrameMemoryEffect(.finite(lower: start, upper: start + Int64(store.bytes)), arithmetic: .wrapping),
                    into: &registers)
            case .indirectResultPointer:
                Self.storeResult(.immediate(store.value), at: 0, bytes: store.bytes, into: &registers)
            case .indirectResultField(let start):
                Self.storeResult(.immediate(store.value), at: start, bytes: store.bytes, into: &registers)
            default: break // the complete plan admits only these spaces
            }
        }
        // All expressions were resolved from beforeCall: swaps and outputs
        // derived from a subsequently overwritten base apply in parallel.
        for (destination, priorValue) in plan.outputs {
            // A pre-call field name denotes the old loaded bits. Do not
            // reinstall that name after this same transaction invalidated it.
            let value: AbstractValue
            if invalidatesFields, priorValue == .selfFieldValue(offset: 0) {
                value = .selfIsaSnapshot
            } else if invalidatesFields,
                      Self.containsSelfFieldValue(priorValue)
                        || !argumentObjectFields.isEmpty && containsMutableArgumentField(priorValue) {
                value = .unknown
            } else { value = priorValue }
            write(destination, value, into: &registers)
        }
        registers[.x(30)] = .unknown
        registers.frame.removeComponents(.outgoing)
        registers[Self.selfFreshKey] = nil

        // Retain the logical producer of a complete known-size indirect
        // result, without replacing any exact physical register outputs.
        guard case .indirect(let size?)? = calleeConventions[site], size > 0, size <= 4096,
              let buffer = before[.x(8)] else { return }
        var ranges: [Range<Int>] = []
        for store in plan.stores {
            let start: Int?
            switch (buffer, store.address) {
            case (.frame(let base), .frame(let address)):
                let (delta, overflow) = address.subtractingReportingOverflow(base)
                start = overflow ? nil : Int(exactly: delta)
            case (.indirectResultPointer, .indirectResultPointer): start = 0
            case (.indirectResultPointer, .indirectResultField(let offset)): start = offset
            default: start = nil
            }
            if let start, start >= 0, start <= size, store.bytes <= size - start {
                ranges.append(start ..< start + store.bytes)
            }
        }
        var covered = 0
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard range.lowerBound <= covered else { return }
            covered = max(covered, range.upperBound)
        }
        guard covered == size else { return }
        switch buffer {
        case .frame(let base):
            guard !base.addingReportingOverflow(Int64(size)).overflow else { return }
            for offset in stride(from: 0, to: size, by: 8) {
                registers.frame.patch(at: base + Int64(offset),
                    value: .assign(.indirectCallResultWord(site: site, offset: offset)),
                    width: .assign(.immediate(UInt64(min(8, size - offset)))), bank: .erase)
            }
        case .indirectResultPointer where registers[Self.resultPoisonKey] == nil:
            for key in registers.keys where Self.resultOffset(from: key) != nil { registers[key] = nil }
            registers[Self.resultWholeKey] = .callResult(site)
        default: break
        }
    }

    /// handling, where a result pointer in an argument poisons the buffer.
    private func applyMemoryHelper(callee: String, site: CallSite, into registers: inout State) -> Bool {
        let name = callee.hasPrefix("_") ? String(callee.drop(while: { $0 == "_" })) : callee
        guard site.arguments.count >= 2 else { return false }
        let destination = site.arguments[0]
        let length: Int?
        let isCopy: Bool
        if name == "memcpy" || name == "memmove" {
            guard site.arguments.count >= 3, case .immediate(let n) = site.arguments[2] else { return false }
            length = Int(exactly: n); isCopy = true
        } else if name == "memset" {
            guard site.arguments.count >= 3, case .immediate(let n) = site.arguments[2] else { return false }
            length = Int(exactly: n); isCopy = false
        } else if name.hasPrefix("swift_memcpy"),
                  let n = Int(name.dropFirst("swift_memcpy".count).split(separator: "_").first ?? "") {
            length = n; isCopy = true
        } else {
            return false
        }
        guard let length, length >= 0, length <= 4096 else { return false }

        // The bytes being written, as (offsetInRegion, bytes, value).
        var chunks: [(offset: Int, bytes: Int, value: AbstractValue)] = []
        var offset = 0
        while offset < length {
            let bytes = min(8, length - offset)
            let value: AbstractValue
            if isCopy {
                switch site.arguments[1] {
                case .frame(let source):
                    value = Self.stackBits(at: source + Int64(offset), bytes: bytes, in: registers)
                case .indirectResultPointer:
                    value = registers[Self.resultKey(offset, bytes: bytes)] ?? .unknown
                case .indirectResultField(let base):
                    value = registers[Self.resultKey(base + offset, bytes: bytes)] ?? .unknown
                default:
                    value = .unknown
                }
            } else if case .immediate(let byte) = site.arguments[1] {
                let pattern = (byte & 0xFF) &* 0x0101_0101_0101_0101
                value = .immediate(bytes == 8 ? pattern : pattern & ((1 << (UInt64(bytes) * 8)) - 1))
            } else {
                value = .unknown
            }
            chunks.append((offset, bytes, value))
            offset += bytes
        }

        switch destination {
        case .indirectResultPointer:
            for chunk in chunks { Self.storeResult(chunk.value, at: chunk.offset, bytes: chunk.bytes, into: &registers) }
        case .indirectResultField(let base):
            for chunk in chunks { Self.storeResult(chunk.value, at: base + chunk.offset, bytes: chunk.bytes, into: &registers) }
        case .frame(let base):
            Self.clearStack(from: base, to: base + Int64(length), in: &registers)
            for chunk in chunks {
                Self.storeStack(chunk.value, at: base + Int64(chunk.offset), bytes: chunk.bytes,
                                outgoing: false, into: &registers)
            }
        default:
            // An untracked destination: if the SOURCE is the result buffer the
            // contents merely leak out (harmless to provability); a result
            // pointer anywhere else in the arguments already escaped.
            if Self.isResultPointer(destination) { Self.poisonResult(&registers) }
            return false
        }
        return true
    }

    /// Forward select facts through acyclic dependencies in graph order. A
    /// diamond's new entry state must reach its outgoing branch before another
    /// diamond can use it. Cycles retain the original converged analysis;
    /// this pass never assumes a loop has reached a new fixpoint.
    private func resolveAcyclicSelects(
        blocks: [BasicBlock], entryAddress: UInt64, predecessors: [UInt64: [UInt64]],
        blockByStart: [UInt64: BasicBlock], inState: inout [UInt64: State],
        outState: [UInt64: State], entry: MethodEntryConvention?, facts: FunctionFacts,
        zeroEdges: [UInt64: ZeroEdge] = [:], errorEdges: [UInt64: ErrorEdge] = [:]
    ) {
        let rawInState = inState
        resolveDiamondSelects(blocks: blocks, entryAddress: entryAddress, predecessors: predecessors,
                             blockByStart: blockByStart, inState: &inState, outState: outState)
        resolveSwitchSelects(blocks: blocks, entryAddress: entryAddress, predecessors: predecessors,
                            blockByStart: blockByStart, inState: &inState, outState: outState)
        guard blocks.contains(where: { (predecessors[$0.startAddress]?.count ?? 0) >= 2 }) else { return }
        var remaining = Dictionary(uniqueKeysWithValues: blocks.map { block in
            (block.startAddress, (predecessors[block.startAddress] ?? []).filter { blockByStart[$0] != nil }.count)
        })
        var queue = remaining.keys.filter { remaining[$0] == 0 }.sorted(), cursor = 0
        var forwarded = outState
        Probe.muted {
            while cursor < queue.count {
                let address = queue[cursor]; cursor += 1
                guard let block = blockByStart[address] else { continue }
                // The same edge-refined inputs as the fixpoint's meet.
                var inputs = (predecessors[address] ?? []).compactMap { pred in
                    forwarded[pred].map { Self.refined($0, along: zeroEdges[pred], error: errorEdges[pred], to: address) }
                }
                if address == blocks.first?.startAddress { inputs.append(seedingTypedErrorBuffer(Self.initialState(entry: entry, asyncContextSlots: asyncContextSlots, floatWidths: entryFloatWidths))) }
                let prior = rawInState[address]
                inState[address] = Self.meet(inputs)
                resolveDiamondSelects(blocks: [block], entryAddress: entryAddress, predecessors: predecessors,
                                     blockByStart: blockByStart, inState: &inState, outState: forwarded)
                resolveSwitchSelects(blocks: [block], entryAddress: entryAddress, predecessors: predecessors,
                                    blockByStart: blockByStart, inState: &inState, outState: forwarded)
                let incoming = inState[address] ?? [:]
                if !Self.sameFacts(prior, incoming) {
                    var registers = incoming
                    for insn in block.instructions {
                        transfer(insn, into: &registers, record: nil, recordAccess: nil,
                                 initializerEntry: entry?.isObjectiveCInitializer == true, facts: facts)
                    }
                    forwarded[address] = registers
                }
                for successor in block.successors.sorted() where remaining[successor] != nil {
                    remaining[successor, default: 0] -= 1
                    if remaining[successor] == 0 { queue.append(successor) }
                }
            }
        }
    }

    /// Reconstruct the select at each control-flow diamond: a join with two
    /// predecessors that are the two arms of one conditional branch. A register
    /// or stack slot that differs across the arms is `cond ? taken : fall` — the
    /// shape of a ternary or nil-coalescing. Enriches the join's entry state so
    /// the snapshot pass carries the select to its use (usually a return).
    ///
    /// Deliberately conservative: only a clean 2-arm diamond whose deciding
    /// condition is itself recoverable produces a select; a loop back-edge, a
    /// three-way join, or an unrecoverable condition leaves the value dropping to
    /// `.unknown` as before, rather than inventing a merge.
    private func resolveDiamondSelects(
        blocks: [BasicBlock], entryAddress: UInt64,
        predecessors: [UInt64: [UInt64]],
        blockByStart: [UInt64: BasicBlock],
        inState: inout [UInt64: State],
        outState: [UInt64: State]
    ) {
        // The chain of blocks above `start` reachable by single-predecessor
        // hops — the straight-line run of one diamond arm up to the split.
        func ancestorChain(from start: UInt64) -> [UInt64] {
            var chain = [start], current = start
            while let preds = predecessors[current], preds.count == 1,
                  blockByStart[preds[0]] != nil, chain.count < 32 {
                current = preds[0]
                chain.append(current)
            }
            return chain
        }

        for block in blocks {
            guard let preds = predecessors[block.startAddress], preds.count == 2 else { continue }
            let (p1, p2) = (preds[0], preds[1])
            let chain1 = ancestorChain(from: p1), chain2 = ancestorChain(from: p2)
            let chain2Set = Set(chain2)
            // The decider is the first block common to both arms' chains.
            guard let decider = chain1.first(where: chain2Set.contains),
                  let deciderBlock = blockByStart[decider],
                  let terminator = deciderBlock.instructions.last,
                  let deciderOut = outState[decider],
                  let out1 = outState[p1], let out2 = outState[p2],
                  let taken = terminator.branchTarget
            else { continue }
            // A clean diamond: the two arms are disjoint before the decider.
            let arm1 = chain1.prefix(while: { $0 != decider })
            let arm2 = chain2.prefix(while: { $0 != decider })
            guard Set(arm1).isDisjoint(with: Set(arm2)) else { continue }
            // Which arm the branch-taken edge reaches.
            let takenInArm1 = chain1.contains(taken), takenInArm2 = chain2.contains(taken)
            guard takenInArm1 != takenInArm2 else { continue }
            let takenOut = takenInArm1 ? out1 : out2
            let fallOut = takenInArm1 ? out2 : out1
            guard let condition = branchTakenCondition(terminator, in: deciderOut) else { continue }

            var enriched = inState[block.startAddress] ?? [:]
            // The function entry has an implicit caller edge in addition to
            // these backedges. Only its converged meet can prove its flags.
            let rebuildFlags = block.startAddress != entryAddress
            for key in Set(out1.keys).union(out2.keys)
            where out1[key] != out2[key]
                && (rebuildFlags || (key != Self.flagsKey && key != Self.flagsWidthKey)) {
                guard let whenTrue = takenOut[key], whenTrue != .unknown,
                      let whenFalse = fallOut[key], whenFalse != .unknown,
                      Self.expressionDepth(whenTrue) < 6, Self.expressionDepth(whenFalse) < 6
                else { continue }
                enriched[key] = .select(condition: condition, whenTrue: whenTrue, whenFalse: whenFalse)
            }
            // meet drops flags whose setter widths differ, even when their
            // operand payloads agree. Restore that common payload only beside
            // the width choice reconstructed from these same two arms.
            if rebuildFlags, let common = takenOut[Self.flagsKey], common != .unknown,
               common == fallOut[Self.flagsKey],
               let takenWidth = takenOut[Self.flagsWidthKey],
               let fallWidth = fallOut[Self.flagsWidthKey], takenWidth != fallWidth,
               enriched[Self.flagsWidthKey] == .select(condition: condition, whenTrue: takenWidth, whenFalse: fallWidth) {
                enriched[Self.flagsKey] = common
            }
            inState[block.startAddress] = enriched
        }
    }

    /// Value merging for a **switch over a tag** — the N-way generalization of a
    /// diamond. A `switch e { case .a: v0; case .b: v1; … }` lowers to a cascade
    /// of `tag == k` tests, each branching to a block that stores its case value
    /// and jumps to a common merge; the merge's value is the nested select
    /// `tag == k0 ? v0 : (tag == k1 ? v1 : … : default)`.
    ///
    /// Gated to the provably-correct shape: every case arm is reached by the
    /// TAKEN edge of a distinct decider whose condition is `X == const` for one
    /// common `X` and pairwise-distinct constants, plus exactly one fall-through
    /// (default) arm. Distinct-constant equality guarantees the cases are
    /// mutually exclusive, so the nested select is order-independent and faithful
    /// regardless of block layout. Anything else — a mixed-operator cascade
    /// (`x < 0` then `x == 0`), a shared decider, no clean default — declines,
    /// leaving the value unmerged rather than guessing an ordering.
    private func resolveSwitchSelects(
        blocks: [BasicBlock], entryAddress: UInt64,
        predecessors: [UInt64: [UInt64]],
        blockByStart: [UInt64: BasicBlock],
        inState: inout [UInt64: State],
        outState: [UInt64: State]
    ) {
        /// The nearest ancestor of `arm` whose terminator is a conditional branch,
        /// reached by single-predecessor hops, plus whether `arm`'s chain leaves
        /// that decider on its taken (branch-target) or fall-through edge.
        func immediateDecider(of arm: UInt64) -> (decider: UInt64, viaTaken: Bool)? {
            var current = arm, hops = 0
            while let preds = predecessors[current], preds.count == 1, hops < 32 {
                let pred = preds[0]
                guard let predBlock = blockByStart[pred],
                      let terminator = predBlock.instructions.last else { return nil }
                if terminator.controlFlow == .conditionalBranch {
                    return (pred, terminator.branchTarget == current)
                }
                current = pred
                hops += 1
            }
            return nil
        }

        /// The `(comparedValue, constant)` of an `X == const` condition, immediate
        /// on either side; nil for any other shape.
        func equalityTest(_ condition: AbstractValue) -> (value: AbstractValue, constant: UInt64)? {
            guard case .binary(.equal, let lhs, let rhs) = condition else { return nil }
            if case .immediate(let k) = rhs { return (lhs, k) }
            if case .immediate(let k) = lhs { return (rhs, k) }
            return nil
        }

        /// The condition under which an arm is actually reached: the decider's
        /// taken condition directly for a taken arm, negated for a fall-through
        /// arm. This unifies the two switch lowerings — `case k` reached by
        /// `tag == k` taken (enums) or by `tag != k` fall-through (integers) —
        /// into one `tag == k` reaching condition.
        func reachingCondition(_ taken: AbstractValue, viaTaken: Bool) -> AbstractValue {
            if viaTaken { return taken }
            guard case .binary(let op, let lhs, let rhs) = taken else { return taken }
            let inverse: AbstractBinaryOperator?
            switch op {
            case .equal: inverse = .notEqual
            case .notEqual: inverse = .equal
            case .less: inverse = .greaterEqual
            case .lessEqual: inverse = .greater
            case .greater: inverse = .lessEqual
            case .greaterEqual: inverse = .less
            default: inverse = nil
            }
            return inverse.map { .binary($0, lhs, rhs) } ?? taken
        }

        for block in blocks {
            guard let preds = predecessors[block.startAddress], preds.count >= 3,
                  preds.count <= 16
            else { continue }

            // Classify each predecessor arm as a taken case (with its `X == k`
            // condition and value source) or the single fall-through default.
            struct CaseArm { let condition: AbstractValue; let comparedValue: AbstractValue; let constant: UInt64; let out: State }
            var caseArms: [CaseArm] = []
            var defaultArm: State?
            var deciders = Set<UInt64>()
            var comparedValue: AbstractValue?
            var constants = Set<UInt64>()
            var wellFormed = true

            for pred in preds {
                guard let decided = immediateDecider(of: pred),
                      let deciderBlock = blockByStart[decided.decider],
                      let terminator = deciderBlock.instructions.last,
                      let deciderOut = outState[decided.decider],
                      let out = outState[pred]
                else { wellFormed = false; break }

                // An arm is a `case k` when its reaching condition is `X == k`;
                // the one arm that isn't is the `default`. This subsumes both the
                // taken-edge (`tag == k`) and fall-through (`tag != k`) lowerings.
                let reach = (branchTakenCondition(terminator, in: deciderOut))
                    .map { reachingCondition($0, viaTaken: decided.viaTaken) }
                if let reach, let test = equalityTest(reach) {
                    // Distinct decider per case, one shared `X`, a fresh constant.
                    guard deciders.insert(decided.decider).inserted,
                          constants.insert(test.constant).inserted
                    else { wellFormed = false; break }
                    if let existing = comparedValue, existing != test.value { wellFormed = false; break }
                    comparedValue = test.value
                    caseArms.append(CaseArm(condition: reach, comparedValue: test.value,
                                            constant: test.constant, out: out))
                } else {
                    guard defaultArm == nil else { wellFormed = false; break } // one default only
                    defaultArm = out
                }
            }

            guard wellFormed, let defaultOut = defaultArm, caseArms.count >= 2,
                  caseArms.count == preds.count - 1
            else { continue }

            // Smallest constant outermost, matching source case order.
            let ordered = caseArms.sorted { $0.constant < $1.constant }
            var enriched = inState[block.startAddress] ?? [:]
            let allKeys = ordered.reduce(into: Set(defaultOut.keys)) { $0.formUnion($1.out.keys) }
            var rebuiltWidth = false
            let rebuildFlags = block.startAddress != entryAddress
            for key in allKeys
            where rebuildFlags || (key != Self.flagsKey && key != Self.flagsWidthKey) {
                let values = ordered.map { $0.out[key] ?? .unknown } + [defaultOut[key] ?? .unknown]
                // Only a key that actually diverges across the arms is a merge.
                guard values.contains(where: { $0 != values[0] }) else { continue }
                guard let defaultValue = defaultOut[key], defaultValue != .unknown,
                      Self.expressionDepth(defaultValue) < 6
                else { continue }
                var merged = defaultValue
                var ok = true
                for arm in ordered.reversed() {
                    guard let value = arm.out[key], value != .unknown,
                          Self.expressionDepth(value) < 6
                    else { ok = false; break }
                    merged = .select(condition: arm.condition, whenTrue: value, whenFalse: merged)
                }
                if ok {
                    enriched[key] = merged
                    if key == Self.flagsWidthKey { rebuiltWidth = true }
                }
            }
            if rebuildFlags, rebuiltWidth, let common = defaultOut[Self.flagsKey], common != .unknown,
               ordered.allSatisfy({ $0.out[Self.flagsKey] == common }) {
                enriched[Self.flagsKey] = common
            }
            inState[block.startAddress] = enriched
        }
    }

    // MARK: - Loop induction variables

    /// Name loop-carried induction variables so a loop's exit comparison
    /// reconstructs (`i < n`) instead of raw registers. For each back-edge
    /// `u → h`, a stack slot with a proven constant value on loop entry that the
    /// header's `meet` dropped (i.e. loop-carried) and that has a proven
    /// `slot = i ± c` recurrence across the back-edge is seeded `.local(id)` at
    /// the header. Hard-gated: single-back-edge reducible loops, a linear
    /// `± constant` step only; anything unproven is left `.unknown` (declined).
    private func resolveLoopInductions(
        blocks: [BasicBlock],
        predecessors: [UInt64: [UInt64]],
        blockByStart: [UInt64: BasicBlock],
        inState: inout [UInt64: State],
        outState: [UInt64: State],
        facts: FunctionFacts
    ) -> (updates: [UInt64: [String]], initializations: [UInt64: [LoopInitialization]],
          entries: [UInt64: [LoopInitialization]], counterRegisters: [UInt64: Int]) {
        var counterRegisters: [UInt64: Int] = [:]
        var updates: [UInt64: [String]] = [:]
        var initializations: [UInt64: [LoopInitialization]] = [:]
        var entries: [UInt64: [LoopInitialization]] = [:]
        var sourcesByHeader: [UInt64: [UInt64]] = [:]
        for (from, header) in Self.backEdges(blocks: blocks, blockByStart: blockByStart) {
            sourcesByHeader[header, default: []].append(from)
        }
        var displayId = 0
        var accumulatorId = 0
        // The converged states, before any loop's names are written back:
        // the facts that hold on every lap, back-edge arrivals included.
        let converged = inState
        for header in sourcesByHeader.keys.sorted() {
            guard let sources = sourcesByHeader[header], sources.count == 1,
                  let backFrom = sources.first else { continue }  // simple reducible loop only
            let preds = predecessors[header] ?? []
            let preLoopPreds = preds.filter { $0 != backFrom }
            guard !preLoopPreds.isEmpty else { continue }
            let preLoopEntry = Self.meet(preLoopPreds.compactMap { outState[$0] })
            guard let body = Self.naturalLoopBody(
                header: header, backFrom: backFrom,
                predecessors: predecessors, blockByStart: blockByStart
            ) else { continue }
            // A loop that is also entered past its header has no single
            // starting value: `for i in stride(from: n - 1, through: 0,
            // by: -1)` at -O jumps into the middle with the counter at
            // n - 1 and enters at the top with 0, and read `var i = 0`.
            guard Self.isEnteredOnlyAtHeader(
                body: body, header: header, entry: blocks.first?.startAddress, predecessors: predecessors
            ) else { continue }
            let headerIn = inState[header] ?? [:]
            // Candidate slots (deterministic by key): a constant value on loop
            // entry that `meet` dropped at the header (loop-carried / divergent).
            // Ordered by the slots' former string keys (`stack@-16` before
            // `stack@-8`): the order numbers the placeholders, and so the names.
            let candidateKeys = preLoopEntry.keys.filter { key in
                switch key { case .stack, .x: break; default: return false }
                switch preLoopEntry[key] {
                case .immediate?, .argument?: break
                default: return false
                }
                return (headerIn[key] ?? .unknown) == .unknown
            }.sorted { $0.description < $1.description }
            guard !candidateKeys.isEmpty else { continue }
            // Seed each candidate with a fresh placeholder and re-transfer the loop
            // body so the back-edge value is expressed in terms of the placeholder.
            // Every other fact is the converged header's, which holds on every
            // lap: seeded from the loop's entry alone, the lap missed what only
            // the back edge brings (an address escaped at the end of the body,
            // a pointer slot that changes after the first lap), so `i += 1`
            // and `j += 100` were claimed where a later lap writes `i` too.
            var seed = converged[header] ?? [:]
            var placeholderId: [Int: Location] = [:]
            for (offset, key) in candidateKeys.enumerated() {
                seed[key] = .local(offset)
                placeholderId[offset] = key
            }
            // A capped body pass holds unconverged states: claim nothing.
            guard let bodyOut = retransferBody(
                body: body, header: header, headerSeed: seed,
                blockByStart: blockByStart, predecessors: predecessors,
                facts: facts
            ), let backOut = bodyOut[backFrom] else { continue }
            // The compared slot is the one the header's loop test references — the
            // `.local` placeholder in the re-transferred compare flags. It is the
            // primary induction variable `i`; naming from it (not the `-Onone`
            // redundant copies) keeps phantom variables out and matches the body
            // updates to the condition. A genuine loop variable is a SELF-recurrence
            // (its back-edge value references its own placeholder); the copies
            // reference other placeholders and are ignored.
            guard let comparedPid = Self.comparedInductionId(in: bodyOut[header]?[Self.flagsKey]),
                  let comparedKey = placeholderId[comparedPid],
                  let comparedRec = backOut[comparedKey],
                  Self.isInductionRecurrence(comparedRec, id: comparedPid)
            else { continue }
            // A register counter is read by name only where the body is
            // renamed, and the test that closes the lap is what declares it.
            // Named where that test does not render (a call result, a Bool
            // idiom, a `cbz`), swift-syntax read `while (true) { … if (x22
            // != x24) { i += 1; continue } }`, and a body could read an `i`
            // that is never declared.
            // Swift's checked step at -O ends the header in its overflow
            // guard (`subs x19, x19, #2; b.vs trap`) and tests in the block
            // that closes the lap (`cmp x19, #0; b.gt header`): that test,
            // on the same counter, serves when the header's cannot.
            if case .x = comparedKey {
                func testRenders(_ block: UInt64) -> Bool {
                    guard let branch = blockByStart[block]?.instructions.last,
                          branch.controlFlow == .conditionalBranch, let detail = branch.detail,
                          ![AARCH64_INS_CBZ, AARCH64_INS_CBNZ, AARCH64_INS_TBZ, AARCH64_INS_TBNZ].contains(detail.id),
                          let flags = bodyOut[block]?[Self.flagsKey],
                          Self.comparedInductionId(in: flags) == comparedPid,
                          let condition = flagCondition(flags, code: detail.conditionCode,
                                                        width: bodyOut[block]?[Self.flagsWidthKey])
                    else { return false }
                    return Self.rendersFromCounterAlone(condition) && !Disassembler.isTruthinessTest(condition)
                }
                let closesLap = blockByStart[backFrom]?.instructions.last?.branchTarget == header
                guard testRenders(header) || (backFrom != header && closesLap && testRenders(backFrom))
                else { continue }
            }
            // Only the primary induction variable is named in `inState` (the loop
            // condition reads it); accumulators/secondaries are unread at the
            // header and only contribute a baked body-update statement.
            var names: [Int: String] = [comparedPid: Disassembler.inductionVariableName(displayId)]
            inState[header, default: [:]][comparedKey] = .local(displayId)
            // Body snapshots must use the same proven counter identity as the
            // header. Other temporary placeholders must never become names.
            for address in body.sorted() where address != header {
                let preds = predecessors[address] ?? []
                guard !preds.isEmpty, preds.allSatisfy({ body.contains($0) && bodyOut[$0] != nil }) else { continue }
                let entry = Self.meet(preds.compactMap { bodyOut[$0] })
                for (key, value) in entry {
                    if let named = Self.renameInductionFact(value, from: comparedPid, to: displayId) {
                        inState[address, default: [:]][key] = named
                    }
                }
            }
            displayId += 1
            // Loop-carried accumulators / secondary counters: other self-recurrence
            // slots whose per-iteration addend renders in terms of already-named
            // variables (`total += i`, `seen += 1`). Rendered BEFORE the primary
            // increment (accumulate, then advance).
            var bodyUpdates: [String] = []
            // A register secondary is never renamed in the body, so its name
            // would appear only in its own update: slots alone.
            for pid in placeholderId.keys.sorted() where pid != comparedPid {
                guard let key = placeholderId[pid], case .stack = key, let rec = backOut[key],
                      let (symbol, addend, isAccumulator) = Self.selfRecurrenceUpdate(rec, ownId: pid, names: names)
                else { continue }
                let varName: String
                if isAccumulator { varName = Self.accumulatorName(accumulatorId); accumulatorId += 1 }
                else { varName = Disassembler.inductionVariableName(displayId); displayId += 1 }
                names[pid] = varName
                bodyUpdates.append("\(varName) \(symbol) \(addend)")
            }
            if let primary = Self.inductionUpdate(comparedRec, id: comparedPid, name: names[comparedPid]!) {
                bodyUpdates.append(primary)
            }
            if let branchAddr = blockByStart[header]?.instructions.last?.address, !bodyUpdates.isEmpty {
                // The register whose update the loop's text shows, for the
                // note on the ones it does not (`loopCarriedUnshown`). The
                // primary's update always renders: `isInductionRecurrence`
                // above accepts exactly what `inductionUpdate` prints.
                if case .x(let number) = comparedKey { counterRegisters[branchAddr] = number }
                updates[branchAddr] = bodyUpdates
                initializations[branchAddr] = names.keys.sorted().compactMap { pid in
                    guard let key = placeholderId[pid], let name = names[pid] else { return nil }
                    switch preLoopEntry[key] {
                    case .immediate(let value)?:
                        return LoopInitialization(name: name, value: value, stackOffset: Self.stackOffset(from: key))
                    case .argument(let index)?:
                        return LoopInitialization(name: name, value: 0, stackOffset: Self.stackOffset(from: key),
                                                  argument: index)
                    default: return nil
                    }
                }
                // A flat view has no loop to declare them at: each block that
                // enters from outside declares them, when it comes before
                // every block of the loop in address order. Otherwise the
                // flat view would read `i` before declaring it.
                if let bindings = initializations[branchAddr], !bindings.isEmpty,
                   let firstBlock = body.min() {
                    for pred in preLoopPreds.sorted() {
                        guard let last = blockByStart[pred]?.instructions.last?.address,
                              last < firstBlock else { continue }
                        entries[last, default: []] += bindings
                    }
                }
            }
        }
        return (updates, initializations, entries, counterRegisters)
    }

    /// The first placeholder id the register pass uses, above any the
    /// induction pass gives out.
    private static let registerPlaceholderBase = 1 << 20

    /// What each register a loop carries becomes on every lap, for a loop
    /// whose body is one straight line of blocks: from its header, each
    /// block leads to the next, and any other way out of it is a trap,
    /// until the block whose conditional branch goes back to the header.
    /// Such a lap runs every instruction of the body, once, before the test
    /// that repeats it. A loop whose counter the induction pass named
    /// (`named`, by the header's branch) is left to it.
    ///
    /// Every general register the body writes is seeded with a placeholder
    /// for its value at the top of the lap and the body is traced once. A
    /// register whose value at the back edge is built from its own
    /// placeholder is carried: `adds x0, x0, x10` with x10 loaded through
    /// x8 is `x0 = (x0 + mem64[x8])`. Nothing is claimed when the body
    /// stores to memory or makes a call (a statement printed in the body
    /// would read a register at a point inside the lap, and these name it
    /// at the top), when an update reads a register the body writes and does
    /// not carry, when an update does not render, or when no order of the
    /// updates reads every register before assigning it. A straight lap
    /// with a way out other than a trap is cut at each
    /// (`segmentedLapUpdates`).
    private func loopRegisterUpdates(
        blocks: [BasicBlock], predecessors: [UInt64: [UInt64]], blockByStart: [UInt64: BasicBlock],
        converged: [UInt64: State], outState: [UInt64: State], facts: FunctionFacts, named: Set<UInt64>,
        exits: inout [UInt64: [Int]]
    ) -> [UInt64: [String]] {
        var result: [UInt64: [String]] = [:]
        var sourcesByHeader: [UInt64: [UInt64]] = [:]
        for (from, header) in Self.backEdges(blocks: blocks, blockByStart: blockByStart) {
            sourcesByHeader[header, default: []].append(from)
        }
        for header in sourcesByHeader.keys.sorted() {
            guard let sources = sourcesByHeader[header], sources.count == 1, let backFrom = sources.first,
                  let headerBranch = blockByStart[header]?.instructions.last?.address, !named.contains(headerBranch),
                  let closing = blockByStart[backFrom]?.instructions.last,
                  closing.controlFlow == .conditionalBranch, closing.branchTarget == header,
                  !(predecessors[header] ?? []).filter({ $0 != backFrom }).isEmpty,
                  let body = Self.naturalLoopBody(header: header, backFrom: backFrom,
                                                  predecessors: predecessors, blockByStart: blockByStart),
                  Self.isEnteredOnlyAtHeader(body: body, header: header, entry: blocks.first?.startAddress,
                                             predecessors: predecessors),
                  let lap = Self.straightLap(body: body, header: header, backFrom: backFrom, blockByStart: blockByStart)
            else { continue }
            if !lap.leaving.isEmpty {
                if let pieces = segmentedLapUpdates(
                    lap: lap.blocks, cuts: Set(lap.leaving), header: header, closing: closing,
                    blockByStart: blockByStart, converged: converged, facts: facts) {
                    result.merge(pieces) { $1 }
                }
                continue
            }
            let instructions = body.sorted().flatMap { blockByStart[$0]?.instructions ?? [] }
            // A store or a call: a statement in the body would name a
            // register at its own point in the lap.
            guard !instructions.contains(where: { insn in
                insn.controlFlow == .call
                    || (insn.detail?.operands.contains { $0.operand.isMemory && $0.isWritten } ?? true)
            }) else { continue }
            var written: [Int] = []
            for insn in instructions {
                for key in insn.detail?.writtenRegisterKeys ?? [] {
                    guard key.hasPrefix("x"), let number = Int(key.dropFirst()), number <= 28,
                          !written.contains(number) else { continue }
                    written.append(number)
                }
            }
            written.sort()
            guard !written.isEmpty else { continue }
            var seed = converged[header] ?? [:]
            var registerOf: [Int: Int] = [:]
            for (index, number) in written.enumerated() {
                seed[.x(number)] = .local(Self.registerPlaceholderBase + index)
                registerOf[Self.registerPlaceholderBase + index] = number
            }
            guard let bodyOut = retransferBody(
                body: body, header: header, headerSeed: seed,
                blockByStart: blockByStart, predecessors: predecessors, facts: facts
            ), let backOut = bodyOut[backFrom] else { continue }
            // A register the lap reads before it writes it carries a value
            // from one lap to the next. One it writes first is scratch.
            let carriedRegisters = Self.upwardExposedRegisters(instructions).intersection(written)
            var carried: [(register: Int, value: AbstractValue, reads: Set<Int>)] = []
            for (index, number) in written.enumerated() where carriedRegisters.contains(number) {
                let own = Self.registerPlaceholderBase + index
                let value = backOut[.x(number)] ?? .unknown
                guard value != .local(own) else { continue }
                carried.append((number, value, Self.placeholders(in: value)))
            }
            guard !carried.isEmpty, let ordered = Self.orderedLapUpdates(carried, registerOf: registerOf)
            else { continue }
            let order = ordered.map(\.register)
            // A floating or vector register the lap carries is not traced
            // here: a vectorised sum keeps its total in q registers, and
            // with only the pointer and counter printed the loop read as if
            // it summed nothing.
            let vectors = Self.carriedVectorRegisters(instructions).sorted { $0.key < $1.key }.map { "\($0.value) = ?" }
            result[closing.address] = vectors + ordered.map(\.text)
            // The way out at the closing branch, when nothing else enters it,
            // holds each carried register as the last lap left it.
            if let exit = Set(blockByStart[backFrom]?.successors ?? []).subtracting(body).first,
               blockByStart[backFrom]?.successors.filter({ !body.contains($0) }).count == 1,
               predecessors[exit] == [backFrom] {
                exits[exit] = order.sorted()
            }
        }
        return result
    }

    /// Each update as text (`x0 = (x0 + mem64[x8])`), in an order that
    /// prints every update before any update to a register it reads, so
    /// that every read sees the value the placeholders stand for. Nil when
    /// no such order exists (a swap).
    static func orderedLapUpdates(
        _ updates: [(register: Int, value: AbstractValue, reads: Set<Int>)], registerOf: [Int: Int]
    ) -> [(register: Int, text: String)]? {
        var carried = updates
        var rendered: [Int: String] = [:]
        for (position, update) in carried.enumerated() {
            // Each register an update reads means its value at the top of
            // the lap: one written before it is read is no placeholder by
            // then. An update that does not render still changes on every
            // lap, and says so: left out, the loop read as if only the
            // others changed.
            if expressionDepth(update.value) < 6,
               let text = renderLapValue(update.value, registerOf: registerOf) {
                rendered[update.register] = "x\(update.register) = \(text)"
            } else {
                rendered[update.register] = "x\(update.register) = ?"
                carried[position].reads = []
            }
        }
        // Each update is printed before any update to a register it
        // reads, so that every read sees the value at the top of the lap.
        var order: [(register: Int, text: String)] = []
        var remaining = carried
        while !remaining.isEmpty {
            guard let next = remaining.firstIndex(where: { candidate in
                !remaining.contains { other in
                    other.register != candidate.register
                        && other.reads.contains { registerOf[$0] == candidate.register }
                }
            }) else { return nil }
            let register = remaining[next].register
            order.append((register, rendered[register] ?? "x\(register) = ?"))
            remaining.remove(at: next)
        }
        return order
    }

    /// The first placeholder id for a general register's value where a
    /// loop with register updates leaves: this base plus the register's
    /// number. It renders as the register's name (`x0`), the name the
    /// loop's updates assign.
    static let loopExitRegisterBase = 1 << 21

    /// The register a loop-exit placeholder names, or nil for any other id.
    static func loopExitRegister(_ id: Int) -> Int? {
        let number = id - loopExitRegisterBase
        return (0...28).contains(number) ? number : nil
    }

    /// Seeds each loop's way out with the registers it carries, where the
    /// fixpoint knows nothing of them, and carries them on through blocks
    /// that only that path enters. The fixpoint's meet at the header
    /// loses a register the lap changes; at the exit it holds the value
    /// the last lap's update gave it, which is what the update's own name
    /// means after the loop. A block another edge enters keeps what it had.
    private func seedLoopExitRegisters(
        _ exits: [UInt64: [Int]], predecessors: [UInt64: [UInt64]], blockByStart: [UInt64: BasicBlock],
        inState: inout [UInt64: State], facts: FunctionFacts
    ) {
        for exit in exits.keys.sorted() {
            guard let registers = exits[exit], var entry = inState[exit] else { continue }
            for number in registers where (entry[.x(number)] ?? .unknown) == .unknown {
                entry[.x(number)] = .local(Self.loopExitRegisterBase + number)
            }
            var pending: [(UInt64, State)] = [(exit, entry)]
            var visited: Set<UInt64> = []
            while let (address, seeded) = pending.popLast() {
                guard visited.insert(address).inserted, let block = blockByStart[address],
                      var known = inState[address] else { continue }
                // Only what the fixpoint lost is filled in.
                for (key, value) in seeded where (known[key] ?? .unknown) == .unknown
                    && Self.mentionsLoopExitRegister(value) {
                    known[key] = value
                }
                inState[address] = known
                var state = known
                for insn in block.instructions {
                    transfer(insn, into: &state, record: nil, recordAccess: nil, facts: facts)
                    Self.dropStaleLoopExitRegisters(&state)
                }
                for successor in block.successors.sorted() where predecessors[successor] == [address] {
                    pending.append((successor, state))
                }
            }
        }
    }

    /// Forgets every value that names a register at a loop's exit once
    /// that register no longer holds it: `x0` then means both the
    /// register here and the loop's last value of it, never one alone.
    static func dropStaleLoopExitRegisters(_ state: inout State) {
        var stale: Set<Int> = []
        for value in state.values { collectLoopExitRegisters(value, into: &stale) }
        guard !stale.isEmpty else { return }
        stale = stale.filter { state[.x($0)] != .local(loopExitRegisterBase + $0) }
        guard !stale.isEmpty else { return }
        let staleKeys = state.compactMap { entry -> Location? in
            var named: Set<Int> = []
            collectLoopExitRegisters(entry.value, into: &named)
            return named.isDisjoint(with: stale) ? nil : entry.key
        }
        for key in staleKeys { state[key] = .unknown }
    }

    static func mentionsLoopExitRegister(_ value: AbstractValue) -> Bool {
        var named: Set<Int> = []
        collectLoopExitRegisters(value, into: &named)
        return !named.isEmpty
    }

    /// The registers whose loop-exit placeholders a value reads, through
    /// every case that holds another value.
    static func collectLoopExitRegisters(_ value: AbstractValue, into named: inout Set<Int>) {
        switch value {
        case .local(let id): if let number = loopExitRegister(id) { named.insert(number) }
        case .binary(_, let lhs, let rhs):
            collectLoopExitRegisters(lhs, into: &named); collectLoopExitRegisters(rhs, into: &named)
        case .unary(_, let operand), .loadedFrom(let operand, _): collectLoopExitRegisters(operand, into: &named)
        case .select(let condition, let yes, let no):
            collectLoopExitRegisters(condition, into: &named)
            collectLoopExitRegisters(yes, into: &named); collectLoopExitRegisters(no, into: &named)
        case .aggregate(let values): for v in values { collectLoopExitRegisters(v, into: &named) }
        default: break
        }
    }

    /// The floating and vector registers a straight run of instructions
    /// reads before it writes them, and writes.
    /// Each is named for the widest access to it in the run (`d0` for a
    /// Double sum, `q0` for a vector one).
    static func carriedVectorRegisters(_ instructions: [Instruction]) -> [Int: String] {
        var exposed = Set<Int>(), defined = Set<Int>(), written = Set<Int>(), widest: [Int: Int] = [:]
        for insn in instructions {
            guard let detail = insn.detail else { continue }
            for info in detail.operands {
                guard case .register(let register) = info.operand, register.kind == .vector else { continue }
                widest[register.number] = max(widest[register.number] ?? 0, register.widthBits)
                if info.isRead, !defined.contains(register.number) { exposed.insert(register.number) }
            }
            for info in detail.operands {
                guard case .register(let register) = info.operand, register.kind == .vector, info.isWritten else { continue }
                defined.insert(register.number)
                written.insert(register.number)
            }
        }
        let prefix = [8: "b", 16: "h", 32: "s", 64: "d", 128: "q"]
        return Dictionary(uniqueKeysWithValues: exposed.intersection(written).map { number in
            (number, "\(prefix[widest[number] ?? 128] ?? "v")\(number)")
        })
    }

    /// The general registers a straight run of instructions reads before it
    /// writes them.
    static func upwardExposedRegisters(_ instructions: [Instruction]) -> Set<Int> {
        var exposed = Set<Int>(), defined = Set<Int>()
        func number(_ key: String) -> Int? {
            guard key.hasPrefix("x"), let n = Int(key.dropFirst()), n <= 28 else { return nil }
            return n
        }
        for insn in instructions {
            guard let detail = insn.detail else { continue }
            for key in detail.readRegisterKeys { if let n = number(key), !defined.contains(n) { exposed.insert(n) } }
            for key in detail.writtenRegisterKeys { if let n = number(key) { defined.insert(n) } }
        }
        return exposed
    }

    /// A loop's body as one straight line of blocks from `header` to
    /// `backFrom`, each but the last with one successor in the body, and
    /// the blocks whose one other successor leaves the loop other than to
    /// a trap. Nil when the body is not such a line, or a block has two
    /// ways out.
    static func straightLap(
        body: Set<UInt64>, header: UInt64, backFrom: UInt64, blockByStart: [UInt64: BasicBlock]
    ) -> (blocks: [UInt64], leaving: [UInt64])? {
        var current = header
        var seen: Set<UInt64> = []
        var blocks: [UInt64] = []
        var leaving: [UInt64] = []
        while current != backFrom {
            guard seen.insert(current).inserted, let block = blockByStart[current] else { return nil }
            blocks.append(current)
            let inside = Set(block.successors).filter(body.contains)
            guard inside.count == 1, let next = inside.first, next != header else { return nil }
            let outside = Set(block.successors).subtracting(body)
            for exit in outside {
                guard blockByStart[exit]?.instructions.contains(where: \.isTrap) == true,
                      blockByStart[exit]?.successors.isEmpty == true else {
                    guard outside.count == 1, block.instructions.last?.controlFlow == .conditionalBranch
                    else { return nil }
                    leaving.append(current)
                    continue
                }
            }
            current = next
        }
        seen.insert(backFrom)
        blocks.append(backFrom)
        return seen == body ? (blocks, leaving) : nil
    }

    /// The updates of a straight lap that leaves early, one statement at
    /// each way out. The lap is cut after each block that leaves, and ends
    /// at the closing branch. Each piece's statement, printed before the
    /// test that ends the piece, says what the registers the piece writes
    /// become, in terms of the registers at the piece's start: for each
    /// register read later in the lap before it is written again, read by
    /// that test, or carried to the next lap and not written again before
    /// it. So a way out sees every update before it and none after:
    /// `x9 = mem64[x0]; x0 = (x0 + 8)`, then `if (x9 == 0) break`, then
    /// `x1 = (x1 - 1); x5 = (x5 + x9)` before the closing test.
    ///
    /// Nothing is claimed for a lap that stores or calls, or that carries
    /// a floating or vector register (its change would have no piece to
    /// be printed in), or when any piece's updates do not order.
    private func segmentedLapUpdates(
        lap: [UInt64], cuts: Set<UInt64>, header: UInt64, closing: Instruction,
        blockByStart: [UInt64: BasicBlock], converged: [UInt64: State], facts: FunctionFacts
    ) -> [UInt64: [String]]? {
        var pieces: [[Instruction]] = [[]]
        for start in lap {
            guard let block = blockByStart[start] else { return nil }
            pieces[pieces.count - 1] += block.instructions
            if cuts.contains(start) { pieces.append([]) }
        }
        guard pieces.count >= 2, pieces.allSatisfy({ !$0.isEmpty }),
              pieces.last?.last?.address == closing.address else { return nil }
        let all = pieces.flatMap { $0 }
        guard !all.contains(where: { insn in
            insn.controlFlow == .call
                || (insn.detail?.operands.contains { $0.operand.isMemory && $0.isWritten } ?? true)
        }), Self.carriedVectorRegisters(all).isEmpty else { return nil }
        func writes(_ instructions: some Sequence<Instruction>) -> Set<Int> {
            var numbers = Set<Int>()
            for insn in instructions {
                for key in insn.detail?.writtenRegisterKeys ?? [] {
                    if key.hasPrefix("x"), let number = Int(key.dropFirst()), number <= 28 { numbers.insert(number) }
                }
            }
            return numbers
        }
        let written = writes(all).sorted()
        guard !written.isEmpty else { return nil }
        let carriedRegisters = Self.upwardExposedRegisters(all).intersection(written)
        var state = converged[header] ?? [:]
        var result: [UInt64: [String]] = [:]
        for (k, piece) in pieces.enumerated() {
            // Each piece names the registers at its own start.
            var registerOf: [Int: Int] = [:]
            var own: [Int: Int] = [:]
            for (index, number) in written.enumerated() {
                let id = Self.registerPlaceholderBase + k * written.count + index
                state[.x(number)] = .local(id)
                registerOf[id] = number
                own[number] = id
            }
            for insn in piece {
                transfer(insn, into: &state, record: nil, recordAccess: nil, facts: facts)
            }
            let later = Array(pieces[(k + 1)...].joined())
            var live = Self.upwardExposedRegisters(later)
            live.formUnion(Self.testedRegisters(piece))
            live.formUnion(carriedRegisters.subtracting(writes(later)))
            var updates: [(register: Int, value: AbstractValue, reads: Set<Int>)] = []
            for number in writes(piece).intersection(live).sorted() {
                let value = state[.x(number)] ?? .unknown
                guard let id = own[number], value != .local(id) else { continue }
                updates.append((number, value, Self.placeholders(in: value)))
            }
            guard let end = piece.last else { return nil }
            if updates.isEmpty { continue }
            guard let ordered = Self.orderedLapUpdates(updates, registerOf: registerOf) else { return nil }
            result[end.address] = ordered.map(\.text)
        }
        return result.isEmpty ? nil : result
    }

    /// The general registers the test that ends a straight run reads: the
    /// branch's own, and for a flags branch those of the instruction that
    /// last set the flags.
    static func testedRegisters(_ instructions: [Instruction]) -> Set<Int> {
        guard let branch = instructions.last, let detail = branch.detail else { return [] }
        var keys = detail.readRegisterKeys
        if branch.text.hasPrefix("b."),
           let setter = instructions.dropLast().last(where: { $0.detail?.updatesFlags == true }) {
            keys.formUnion(setter.detail?.readRegisterKeys ?? [])
        }
        return Set(keys.compactMap { key in
            guard key.hasPrefix("x"), let number = Int(key.dropFirst()), number <= 28 else { return nil }
            return number
        })
    }

    /// The placeholder ids a value reads.
    static func placeholders(in value: AbstractValue) -> Set<Int> {
        switch value {
        case .local(let id): return [id]
        case .binary(_, let lhs, let rhs): return placeholders(in: lhs).union(placeholders(in: rhs))
        case .unary(_, let operand), .loadedFrom(let operand, _): return placeholders(in: operand)
        case .select(let condition, let yes, let no):
            return placeholders(in: condition).union(placeholders(in: yes)).union(placeholders(in: no))
        default: return []
        }
    }

    /// A lap's value as text, each register placeholder by its register's
    /// name, or nil where a part has no text of its own here.
    static func renderLapValue(_ value: AbstractValue, registerOf: [Int: Int]) -> String? {
        switch value {
        case .local(let id): return registerOf[id].map { "x\($0)" }
        case .immediate(let bits): return Disassembler.renderImmediate(bits)
        case .argument(let index): return "arg\(index)"
        case .binary(let op, let lhs, let rhs):
            // `symbol` spells an unsigned compare like a signed one and both
            // divisions alike: an unsigned test says so, and a division or
            // remainder, whose signedness the spelling loses, is not shown.
            let spelled: String
            switch op {
            case .unsignedLess: spelled = "<\u{1D41}"
            case .unsignedLessEqual: spelled = "<=\u{1D41}"
            case .unsignedGreater: spelled = ">\u{1D41}"
            case .unsignedGreaterEqual: spelled = ">=\u{1D41}"
            case .divide, .unsignedDivide, .remainder, .unsignedRemainder: return nil
            default: spelled = op.symbol
            }
            guard let l = renderLapValue(lhs, registerOf: registerOf), let r = renderLapValue(rhs, registerOf: registerOf)
            else { return nil }
            return "(\(l) \(spelled) \(r))"
        case .loadedFrom(let base, let offset):
            guard let address = renderLapValue(base, registerOf: registerOf) else { return nil }
            return offset == 0 ? "mem64[\(address)]"
                : offset > 0 ? "mem64[\(address) + 0x\(String(offset, radix: 16))]"
                : "mem64[\(address) - 0x\(String(-offset, radix: 16))]"
        case .select(let condition, let yes, let no):
            guard let c = renderLapValue(condition, registerOf: registerOf),
                  let y = renderLapValue(yes, registerOf: registerOf), let n = renderLapValue(no, registerOf: registerOf)
            else { return nil }
            return "(\(c) ? \(y) : \(n))"
        default: return nil
        }
    }

    private static func renameInductionFact(_ value: AbstractValue, from: Int, to: Int) -> AbstractValue? {
        var found = false
        func rename(_ value: AbstractValue) -> AbstractValue {
            switch value {
            case .local(let id):
                guard id == from else { return .unknown }
                found = true
                return .local(to)
            case .binary(let op, let lhs, let rhs):
                let l = rename(lhs), r = rename(rhs)
                return l == .unknown || r == .unknown ? .unknown : .binary(op, l, r)
            case .unary(let op, let operand):
                let inner = rename(operand)
                return inner == .unknown ? .unknown : .unary(op, inner)
            case .select(let condition, let yes, let no):
                let c = rename(condition), y = rename(yes), n = rename(no)
                return c == .unknown || y == .unknown || n == .unknown ? .unknown
                    : .select(condition: c, whenTrue: y, whenFalse: n)
            default: return value
            }
        }
        let named = rename(value)
        return found && named != .unknown ? named : nil
    }

    /// The placeholder id of the induction operand in a header's compare flags
    /// (`i - n`), or nil when neither side is a seeded induction placeholder.
    /// A side may also be the placeholder stepped by a constant (`i + 3`):
    /// at -O the counter is a register the body advances before its test.
    private static func comparedInductionId(in flags: AbstractValue?) -> Int? {
        guard case .binary(.subtract, let a, let b)? = flags else { return nil }
        func placeholder(_ side: AbstractValue) -> Int? {
            switch side {
            case .local(let id): return id
            case .binary(.add, .local(let id), .immediate), .binary(.add, .immediate, .local(let id)),
                 .binary(.subtract, .local(let id), .immediate):
                return id
            default: return nil
            }
        }
        return placeholder(a) ?? placeholder(b)
    }

    /// Whether a loop test's operand renders from placeholders, constants
    /// and arguments alone, with no call result or unknown in it.
    private static func rendersFromCounterAlone(_ value: AbstractValue) -> Bool {
        switch value {
        case .local, .immediate, .argument: return true
        case .binary(_, let lhs, let rhs): return rendersFromCounterAlone(lhs) && rendersFromCounterAlone(rhs)
        case .unary(_, let operand): return rendersFromCounterAlone(operand)
        default: return false
        }
    }

    /// Render a proven linear recurrence as the body update `name += c` / `-= c`.
    private static func inductionUpdate(_ recurrence: AbstractValue, id: Int, name: String) -> String? {
        guard case .binary(let op, let a, let b) = recurrence else { return nil }
        func isLocal(_ v: AbstractValue) -> Bool { if case .local(let x) = v { return x == id }; return false }
        func constOf(_ v: AbstractValue) -> UInt64? { if case .immediate(let c) = v { return c }; return nil }
        let step: UInt64?
        let add: Bool
        switch op {
        case .add: add = true; step = isLocal(a) ? constOf(b) : (isLocal(b) ? constOf(a) : nil)
        case .subtract: add = false; step = isLocal(a) ? constOf(b) : nil
        default: return nil
        }
        guard let c = step, c != 0 else { return nil }
        return "\(name) \(add ? "+=" : "-=") \(c)"
    }

    /// A loop-carried accumulator / secondary counter as `(op, addend, isAccumulator)`
    /// for a slot whose back-edge value is a SELF-recurrence `own ± addend`, where
    /// the addend is either a constant (a secondary counter, `seen += 1`) or a
    /// single already-named loop variable (an accumulator, `total += i`). Anything
    /// else — a non-self recurrence (a copy), a complex addend (`i * 2`), or an
    /// addend referencing an unnamed placeholder — returns nil (declined).
    private static func selfRecurrenceUpdate(
        _ recurrence: AbstractValue, ownId: Int, names: [Int: String]
    ) -> (symbol: String, addend: String, isAccumulator: Bool)? {
        guard case .binary(let op, let a, let b) = recurrence else { return nil }
        func isOwn(_ v: AbstractValue) -> Bool { if case .local(let x) = v { return x == ownId }; return false }
        let symbol: String
        let addend: AbstractValue
        switch op {
        case .add:
            symbol = "+="
            if isOwn(a) { addend = b } else if isOwn(b) { addend = a } else { return nil }
        case .subtract:
            symbol = "-="
            if isOwn(a) { addend = b } else { return nil }  // `own - x` only
        default:
            return nil
        }
        switch addend {
        case .immediate(let c) where c != 0:
            return (symbol, Disassembler.renderImmediate(c), false)
        case .local(let pid):
            guard let name = names[pid] else { return nil }  // decline an unnamed placeholder
            return (symbol, name, true)
        default:
            return nil   // decline a complex addend (`i * 2`, a call result, …)
        }
    }

    /// Name a loop-carried accumulator — `sum`, `acc`, then `sum2`, …
    private static func accumulatorName(_ id: Int) -> String {
        ["sum", "acc"].indices.contains(id) ? ["sum", "acc"][id] : "sum\(id)"
    }

    /// Back-edges `(from, header)`: DFS edges to a node still on the recursion
    /// stack (gray). Iterative, so a deep CFG can't overflow the stack.
    private static func backEdges(
        blocks: [BasicBlock], blockByStart: [UInt64: BasicBlock]
    ) -> [(UInt64, UInt64)] {
        guard let entry = blocks.first?.startAddress else { return [] }
        var color: [UInt64: Int] = [:]  // 0/absent white, 1 gray, 2 black
        var result: [(UInt64, UInt64)] = []
        var stack: [(node: UInt64, next: Int)] = [(entry, 0)]
        color[entry] = 1
        while let top = stack.last {
            let u = top.node
            let succs = blockByStart[u]?.successors.filter { blockByStart[$0] != nil } ?? []
            if top.next < succs.count {
                stack[stack.count - 1].next += 1
                let v = succs[top.next]
                if color[v] == 1 { result.append((u, v)) }
                else if (color[v] ?? 0) == 0 { color[v] = 1; stack.append((v, 0)) }
            } else {
                color[u] = 2
                stack.removeLast()
            }
        }
        return result
    }

    /// The natural loop of back-edge `backFrom → header`: `{header}` plus every
    /// node that can reach `backFrom` without passing through `header`.
    /// Whether control reaches the body's blocks only through the header:
    /// no other block of the body has a predecessor outside it, and the
    /// function does not start inside it.
    static func isEnteredOnlyAtHeader(
        body: Set<UInt64>, header: UInt64, entry: UInt64?, predecessors: [UInt64: [UInt64]]
    ) -> Bool {
        if let entry, entry != header, body.contains(entry) { return false }
        return body.allSatisfy { block in
            block == header || (predecessors[block] ?? []).allSatisfy(body.contains)
        }
    }

    private static func naturalLoopBody(
        header: UInt64, backFrom: UInt64,
        predecessors: [UInt64: [UInt64]], blockByStart: [UInt64: BasicBlock]
    ) -> Set<UInt64>? {
        var body: Set<UInt64> = [header]
        var work: [UInt64] = []
        if backFrom != header { body.insert(backFrom); work.append(backFrom) }
        while let n = work.popLast() {
            for p in predecessors[n] ?? [] where !body.contains(p) && blockByStart[p] != nil {
                body.insert(p); work.append(p)
            }
        }
        return body
    }

    /// Re-run the transfer over just the loop body, with the header's entry state
    /// FIXED to `headerSeed` (so the seeded induction placeholders are not merged
    /// away by the back-edge). Bounded mini-fixpoint; internal joins meet over
    /// body predecessors. Returns each body block's exit state, or nil when the
    /// bound is hit before the states settle.
    private func retransferBody(
        body: Set<UInt64>, header: UInt64, headerSeed: State,
        blockByStart: [UInt64: BasicBlock], predecessors: [UInt64: [UInt64]],
        facts: FunctionFacts
    ) -> [UInt64: State]? {
        var outS: [UInt64: State] = [:]
        var escapeMarkers: [UInt64: State] = [:]
        var worklist = [header]
        var queued: Set<UInt64> = [header]
        var iterations = 0
        let cap = (body.count + 1) * loopBodyIterationsPerBlock
        while let addr = worklist.first {
            worklist.removeFirst(); queued.remove(addr)
            iterations += 1
            if iterations > cap {
                Probe.record(.tracerLoopBodyCap, at: header, ["blocks": .int(body.count), "cap": .int(cap)])
                return nil
            }
            guard let block = blockByStart[addr] else { continue }
            var entry: State
            if addr == header {
                entry = headerSeed
            } else {
                let bodyPreds = (predecessors[addr] ?? []).filter { body.contains($0) }
                entry = Self.meet(bodyPreds.compactMap { outS[$0] })
            }
            // Escapes stay once they reach a block (see `analyze`).
            for (key, value) in escapeMarkers[addr] ?? [:] where entry[key] == nil { entry[key] = value }
            escapeMarkers[addr] = entry.filter { Self.isEscapeMarker($0.key) }
            var registers = entry
            for insn in block.instructions {
                transfer(insn, into: &registers, record: nil, recordAccess: nil, facts: facts)
            }
            if outS[addr] != registers {
                outS[addr] = registers
                for succ in block.successors
                where body.contains(succ) && succ != header && !queued.contains(succ) {
                    worklist.append(succ); queued.insert(succ)
                }
            }
        }
        return outS
    }

    /// Whether `value` is a linear recurrence `local(id) ± c` (c ≠ 0) — a genuine
    /// induction step. `+` is commutative; `-` only with the placeholder on the
    /// left (`i - c`).
    private static func isInductionRecurrence(_ value: AbstractValue, id: Int) -> Bool {
        guard case .binary(let op, let a, let b) = value else { return false }
        func isLocal(_ v: AbstractValue) -> Bool { if case .local(let x) = v { return x == id }; return false }
        func nonZeroConst(_ v: AbstractValue) -> Bool { if case .immediate(let c) = v { return c != 0 }; return false }
        switch op {
        case .add: return (isLocal(a) && nonZeroConst(b)) || (isLocal(b) && nonZeroConst(a))
        case .subtract: return isLocal(a) && nonZeroConst(b)
        default: return false
        }
    }

    /// Keep producer identities from the tested register or current flags when
    /// the complete comparison cannot be reconstructed. Unknown parts add no
    /// producer, and these dependencies do not publish a condition.
    private func unresolvedBranchCallResults(_ insn: Instruction, in registers: State) -> Set<UInt64> {
        guard let detail = insn.detail else { return [] }
        let input: AbstractValue?
        switch detail.id {
        case AARCH64_INS_CBZ, AARCH64_INS_CBNZ, AARCH64_INS_TBZ, AARCH64_INS_TBNZ:
            input = detail.operands.first?.operand.register.flatMap { registers[Location($0)] }
        default:
            input = registers[Self.flagsKey]
        }
        var producers: Set<UInt64> = []
        func collect(_ value: AbstractValue) {
            switch value {
            case .callResult(let site): producers.insert(site)
            case .binary(_, let lhs, let rhs): collect(lhs); collect(rhs)
            case .unary(_, let operand): collect(operand)
            case .select(let condition, let whenTrue, let whenFalse):
                collect(condition); collect(whenTrue); collect(whenFalse)
            case .aggregate(let values): values.forEach(collect)
            default: break
            }
        }
        if let input { collect(input) }
        return producers
    }

    /// The condition under which a conditional branch is TAKEN, as a comparison
    /// value — for a compare-and-branch (`cbz`/`cbnz`, `tbz`/`tbnz` on a sign
    /// bit) or a flag branch (`b.cond`). Nil when it isn't cleanly a comparison,
    /// so a diamond over it declines to become a select.
    private func branchTakenCondition(_ insn: Instruction, in registers: State) -> AbstractValue? {
        guard let detail = insn.detail else { return nil }
        func operandValue(_ index: Int) -> AbstractValue? {
            guard index < detail.operands.count,
                  let register = detail.operands[index].operand.register
            else { return nil }
            let value = registers[Location(register)] ?? .unknown
            return value == .unknown ? nil : value
        }
        switch detail.id {
        case AARCH64_INS_CBZ, AARCH64_INS_CBNZ:
            guard let operand = detail.operands.first,
                  let register = operand.operand.register,
                  register.kind == .gpr || register.kind == .zero,
                  register.widthBits == 32 || register.widthBits == 64
            else { return nil }
            // A w operand tests only the low word of the tracked x register.
            // Preserve that view in both published conditions and selects;
            // reading the register map directly invents a whole-value test.
            let value = source(operand, in: registers)
            guard value != .unknown else { return nil }
            return .binary(detail.id == AARCH64_INS_CBZ ? .equal : .notEqual, value, .immediate(0))
        case AARCH64_INS_TBZ, AARCH64_INS_TBNZ:
            guard let value = operandValue(0), detail.operands.count >= 2,
                  let bit = detail.operands[1].operand.immediateValue,
                  (0..<64).contains(bit)
            else { return nil }
            let width = detail.operands[0].operand.register.map({ $0.widthBits }) ?? 64
            if bit == width - 1 {
                // Sign bit: tbz taken = non-negative, tbnz taken = negative.
                // A w register's sign is bit 31, so the value compared is its
                // low half sign-extended: `tbnz w0, #31` read `arg0 < 0`,
                // the sign of a high half the ABI leaves undefined.
                let signed: AbstractValue = width == 32 ? Self.signExtended32(value) { .binary($0, $1, $2) } : value
                return .binary(detail.id == AARCH64_INS_TBZ ? .greaterEqual : .less,
                               signed, .immediate(0))
            }
            // Any other bit is an honest mask test — `(v & (1<<bit)) == 0` for
            // tbz (bit clear taken), `!= 0` for tbnz. This is how a `Bool` (bit 0)
            // condition arrives.
            let masked = AbstractValue.binary(.bitAnd, value, .immediate(1 << bit))
            return .binary(detail.id == AARCH64_INS_TBZ ? .equal : .notEqual, masked, .immediate(0))
        default:
            guard let flags = registers[Self.flagsKey]
            else { return nil }
            return flagCondition(flags, code: detail.conditionCode, width: registers[Self.flagsWidthKey])
        }
    }

    /// The text of any Swift small string, for two words already known to be
    /// one String (a String parameter or field): the empty string, control
    /// characters and non-ASCII text too, which `decodeSmallString` refuses
    /// because a pair of integers could look like them. The high nibble is
    /// 0xE for ASCII and 0xA for other UTF-8 (the ASCII bit, 62, clear), and
    /// the bytes must agree with it, be valid UTF-8, and leave every byte past
    /// the count zero.
    public static func decodeStringSmallString(lo: UInt64, hi: UInt64) -> String? {
        let discriminator = UInt8(truncatingIfNeeded: hi >> 56)
        let isASCII: Bool
        switch discriminator & 0xF0 {
        case 0xE0: isASCII = true
        case 0xA0: isASCII = false
        default: return nil
        }
        let count = Int(discriminator & 0x0F)
        var bytes: [UInt8] = []
        for shift in stride(from: 0, to: 64, by: 8) { bytes.append(UInt8(truncatingIfNeeded: lo >> shift)) }
        for shift in stride(from: 0, to: 56, by: 8) { bytes.append(UInt8(truncatingIfNeeded: hi >> shift)) }
        let content = Array(bytes.prefix(count))
        guard bytes.dropFirst(count).allSatisfy({ $0 == 0 }),
              content.allSatisfy({ $0 < 0x80 }) == isASCII,
              let text = String(validating: content, as: UTF8.self)
        else { return nil }
        return text
    }

    /// Decode a Swift `_SmallString` passed in two registers (x0 = low 8 bytes,
    /// x1 = high 8 bytes, with the count in the top byte's low nibble and the
    /// `0xE` small-string discriminator in its high nibble). Returns the text
    /// when it decodes to printable UTF-8, else nil.
    ///
    /// Every byte past the count is zero in a small string
    /// (`_SmallString`'s invariant, stdlib SmallString.swift): a pair with
    /// anything there is two integers. `vs_two(0x4142434445464748, 0xE1 <<
    /// 56)` read `vs_two("H")`, seven bytes of x0 dropped.
    public static func decodeSmallString(lo: UInt64, hi: UInt64) -> String? {
        let discriminator = UInt8(truncatingIfNeeded: hi >> 56)
        guard (discriminator & 0xF0) == 0xE0 else { return nil }
        let count = Int(discriminator & 0x0F)
        guard (1...15).contains(count) else { return nil }

        var bytes: [UInt8] = []
        for shift in stride(from: 0, to: 64, by: 8) { bytes.append(UInt8(truncatingIfNeeded: lo >> shift)) }
        for shift in stride(from: 0, to: 56, by: 8) { bytes.append(UInt8(truncatingIfNeeded: hi >> shift)) }
        let content = Array(bytes.prefix(count))
        guard bytes.dropFirst(count).allSatisfy({ $0 == 0 }),
              content.allSatisfy({ $0 >= 0x20 && $0 < 0x7f }) else { return nil }
        return String(decoding: content, as: UTF8.self)
    }

    // MARK: - Transfer function

    /// One instruction's effect on the register/stack state, driven by Capstone's
    /// structured operands.
    ///
    /// Dispatch is on the instruction **id**, never on the mnemonic text and
    /// never on Capstone's per-operand `access` flags. Both of those lie:
    /// `cmp x1, #1` is an alias for `subs xzr, x1, #1`, and Capstone reports its
    /// x1 operand as WRITE (in `op.access` *and* in `cs_regs_access`) even though
    /// `cmp` writes no general register. Trusting either would clobber a tracked
    /// value on every compare. Reads are likewise unreliable (`ldaddal` reports
    /// no accesses at all). So: an explicit table for what we model, and a
    /// pessimistic clobber for everything else.
    private func apply(
        _ insn: Instruction,
        into registers: inout State,
        recordAccess: ((UInt64, SelfFieldAccess) -> Void)? = nil,
        recordArrayElement: ((UInt64, Int, AbstractValue) -> Void)? = nil,
        recordSlotStore: ((Int, AbstractValue) -> Void)? = nil,
        recordUnboundedMemoryWrite: (() -> Void)? = nil,
        recordFieldAlias: ((Int, Int) -> Void)? = nil,
        recordFrameRead: ((UInt64, Int64) -> Void)? = nil,
        recordFrameLoad: ((FrameLoad) -> Void)? = nil,
        writesFreshAllocation: Bool = false
    ) {
        guard let detail = insn.detail else {
            // Capstone couldn't decode what objdump printed — data in __text, or
            // an unknown encoding. We cannot know what it writes, and keeping
            // stale values would be a lie, so drop everything nameable.
            registers.removeAll()
            recordUnboundedMemoryWrite?()
            return
        }
        if detail.operands.contains(where: { $0.operand.isMemory }),
           !Self.readOnlyMemoryIDs.contains(detail.id.rawValue), !writesFreshAllocation {
            let target = memoryTarget(detail, in: registers)
            let bytes = Self.accessBytes(detail)
            if invalidateAsyncMemoryForWrite(target, bytes: bytes, into: &registers) {
                recordUnboundedMemoryWrite?()
            }
            invalidateResultMemoryForWrite(target, bytes: bytes, into: &registers)
        }

        // Branches and returns write no general register. (Calls never reach
        // here — `transfer` intercepts them.) This must precede the default,
        // which would otherwise clobber `x0` on `cbz x0, …`.
        if let flow = insn.controlFlow, flow != .sequential { return }

        // Every instruction that writes NZCV invalidates the tracked flags
        // first; the few modelled ones (`cmp`/`cmn`/`tst`, `adds`/`subs`/`ands`)
        // set them again below. A listed set of unmodelled writers missed
        // `ngcs` and `negs`, and a path that returned early out of `adds`
        // left the previous comparison standing, so a later branch read a
        // stale comparison and rendered the wrong condition.
        let incomingFlags = registers[Self.flagsKey]
        let incomingFlagsWidth = registers[Self.flagsWidthKey]
        if detail.updatesFlags || Self.unmodeledFlagWriters.contains(detail.id.rawValue) {
            registers[Self.flagsKey] = nil
            registers[Self.flagsWidthKey] = nil
        }

        // A result pointer flowing into anything but a modelled copy, offset,
        // access, or spill derives an alias whose stores would be invisible, so
        // the buffer is unprovable from here on (see `derivesUntrackedResultAlias`).
        if derivesUntrackedResultAlias(detail, in: registers) {
            Self.poisonResult(&registers)
        }

        // A destination the tracer does not model (an SVE `z` or `p`
        // register, an SME tile) is no scalar: `lsr z9.s, z9.s, #25` shifts
        // each lane, and its 0-bit width trapped the shift model in
        // libcrypto's ChaCha20. Nothing is computed into it.
        if let dest = destinationRegister(detail), dest.kind == .other,
           !Self.storesWithoutRegisterWrite.contains(detail.id.rawValue) {
            clobber(detail, into: &registers)
            return
        }

        switch detail.id {
        case AARCH64_INS_ADRP, AARCH64_INS_ADR:
            // Capstone resolves the page/PC-relative target into the immediate.
            guard let dest = destinationRegister(detail),
                  let target = detail.operands.count >= 2 ? detail.operands[1].operand.immediateValue : nil
            else { clobber(detail, into: &registers); return }
            write(dest, .address(UInt64(bitPattern: target)), into: &registers)

        case AARCH64_INS_ADD, AARCH64_INS_ADDS, AARCH64_INS_SUB, AARCH64_INS_SUBS:
            // Packed SIMD lanes do not carry or borrow into one another.
            // Until their lane-wise operation is modelled, no scalar result
            // may be inferred from a known word held in a vector register.
            guard let dest = destinationRegister(detail),
                  dest.kind != .vector || (dest.widthBits == 64
                    && detail.operands[0].vectorArrangement == AARCH64LAYOUT_INVALID),
                  detail.operands.count >= 3 else {
                clobber(detail, into: &registers); return
            }
            let lhs = source(detail.operands[1], in: registers)
            let rhs = source(detail.operands[2], in: registers)
            // A record's relative word added back to the record's address
            // is the code it names. In any other expression the word
            // renders `?` (`aRelativeWordIsNoValueIfPresent`).
            if detail.id == AARCH64_INS_ADD, dest.kind == .gpr, dest.widthBits == 64, detail.operands.count == 3 {
                if case .unary(.relativeWord, let record) = lhs, rhs == record {
                    write(dest, .unary(.descriptorCode, record), into: &registers); return
                }
                if case .unary(.relativeWord, let record) = rhs, lhs == record {
                    write(dest, .unary(.descriptorCode, record), into: &registers); return
                }
            }
            let op: AbstractBinaryOperator = (detail.id == AARCH64_INS_ADD || detail.id == AARCH64_INS_ADDS)
                ? .add : .subtract
            // `shiftedImmediate` is the fix for `sub sp, sp, #0x2, lsl #12`:
            // reading the immediate alone yields 2 where the real value is 8192.
            if let delta = detail.operands[2].shiftedImmediate {
                let adding = op == .add
                let magnitude = UInt64(bitPattern: delta)
                switch lhs {
                case .address(let address):
                    write(dest, .address(adding ? address &+ magnitude : address &- magnitude), into: &registers)
                    return
                case .frame(let offset):
                    write(dest, .frame(FrameCoordinatePlanner.shiftedPoint(offset, by: delta, subtracting: !adding)), into: &registers)
                    return
                case .selfPointer where adding:
                    recordAccess?(insn.address, SelfFieldAccess(
                        offset: Int(delta), bytes: 0, isWrite: false, isAddressOf: true
                    ))
                    write(dest, .selfField(offset: Int(delta)), into: &registers)
                    return
                case .selfField(let base) where adding:
                    recordAccess?(insn.address, SelfFieldAccess(
                        offset: base + Int(delta), bytes: 0, isWrite: false, isAddressOf: true
                    ))
                    write(dest, .selfField(offset: base + Int(delta)), into: &registers)
                    return
                // `add x9, x8, #0x10` forms the address of result byte 0x10.
                case .indirectResultPointer where adding:
                    write(dest, .indirectResultField(offset: Int(delta)), into: &registers)
                    return
                case .indirectResultField(let base) where adding:
                    write(dest, .indirectResultField(offset: base + Int(delta)), into: &registers)
                    return
                default:
                    break
                }
            }
            let result = expression(op, lhs, rhs)
            write(dest, result, into: &registers)
            // The S-variants (`adds`/`subs`) also set NZCV — the compiler emits
            // `subs x8, x8, x0; cset …` for a comparison as readily as `cmp`.
            if detail.id == AARCH64_INS_ADDS || detail.id == AARCH64_INS_SUBS {
                // A subtraction keeps its operands for a conditional compare
                // to read; a sum folds like any other value.
                registers[Self.flagsKey] = detail.id == AARCH64_INS_SUBS ? .binary(op, lhs, rhs)
                    : .binary(op, lhs, rhs)
                registers[Self.flagsWidthKey] = .immediate(UInt64(dest.widthBits))
            }

        case let id where InstructionSemantics.covers(id):
            // Logic, shifts, multiplies and divides, `mvn`/`orn`, extends and
            // register moves: their meaning is InstructionSemantics', shared
            // with the structurer's text path.
            guard let effect = InstructionSemantics.effect(of: detail) else {
                clobber(detail, into: &registers); return
            }
            var result = evaluate(effect.value, detail, in: registers)
            if detail.id == AARCH64_INS_MOV, detail.operands.count == 2,
               effect.destination.kind == .vector, [64, 128].contains(effect.destination.widthBits),
               let input = detail.operands[1].operand.register, input.kind == .vector,
               input.widthBits == effect.destination.widthBits {
                // A whole vector copy preserves a known narrow scalar even
                // when the other bits are unknown. It does not read that
                // scalar as a wider FP value or promise any zero extension.
                result = registers.registerFacts.snapshotForCopy(Location(input)).value ?? .unknown
            }
            // `self`'s isa masked with swift_isaMask is `self`'s class
            // metadata, the base of its vtable and generic arguments, as
            // the unmasked isa of a native Swift class is.
            if detail.id == AARCH64_INS_AND, detail.operands.count == 3,
               let lhs = detail.operands[1].operand.register, let rhs = detail.operands[2].operand.register,
               detail.operands[2].shift.1 == 0 {
                let values = [registers[Location(lhs)] ?? .unknown, registers[Location(rhs)] ?? .unknown]
                func isIsa(_ value: AbstractValue) -> Bool {
                    value == .selfFieldValue(offset: 0) || value == .selfIsaSnapshot
                }
                func isMask(_ value: AbstractValue) -> Bool {
                    if case .loadedThrough(let slot, 0) = value { isaMaskSlots.contains(slot) } else { false }
                }
                if (isIsa(values[0]) && isMask(values[1])) || (isMask(values[0]) && isIsa(values[1])) {
                    result = .selfIsaSnapshot
                }
            }
            if detail.id == AARCH64_INS_ANDS {
                // NZCV reads the same pre-write operands as the result. The
                // destination can also be a shifted right-hand source.
                registers[Self.flagsKey] = testFlags(source(detail.operands[1], in: registers),
                                                     source(detail.operands[2], in: registers), value: result)
                registers[Self.flagsWidthKey] = .immediate(UInt64(effect.destination.widthBits))
            }
            if detail.id == AARCH64_INS_BICS {
                // `bics d, n, m` sets the flags `tst n, ~m` would: N and Z
                // of the result, C and V clear. It is how `-O` lowers a
                // subset test (`OptionSet.contains` is `bics xzr, need,
                // have; cset eq`), usually with xzr for a destination.
                registers[Self.flagsKey] = testFlags(result, .immediate(.max), value: result)
                registers[Self.flagsWidthKey] = .immediate(UInt64(effect.destination.widthBits))
            }
            write(effect.destination, result, into: &registers)

        case AARCH64_INS_CLZ, AARCH64_INS_CLS, AARCH64_INS_RBIT:
            // `clz` counts a register's leading zeros, `cls` the bits after
            // its sign bit that equal it, and `rbit` reverses its bits.
            guard let dest = destinationRegister(detail), [32, 64].contains(dest.widthBits), dest.kind == .gpr,
                  detail.operands.count == 2, let input = detail.operands[1].operand.register,
                  input.kind == .gpr || input.kind == .zero, input.widthBits == dest.widthBits
            else { clobber(detail, into: &registers); return }
            let op: AbstractUnaryOperator = detail.id == AARCH64_INS_CLZ ? .leadingZeros(bits: dest.widthBits)
                : detail.id == AARCH64_INS_CLS ? .leadingSignBits(bits: dest.widthBits) : .bitReverse(bits: dest.widthBits)
            let value = source(detail.operands[1], in: registers)
            let result: AbstractValue
            if case .immediate(let constant) = value, let folded = BitCounting.apply(op, constant) {
                result = .immediate(folded)
            } else if value == .unknown || Self.expressionDepth(value) >= 8 {
                result = .unknown
            } else { result = .unary(op, value) }
            write(dest, result, into: &registers)

        case AARCH64_INS_REV, AARCH64_INS_REV16, AARCH64_INS_REV32, AARCH64_INS_REV64:
            guard let dest = destinationRegister(detail), [32, 64].contains(dest.widthBits),
                  dest.kind == .gpr || dest.kind == .zero, detail.operands.count == 2,
                  let input = detail.operands[1].operand.register,
                  input.kind == .gpr || input.kind == .zero, input.widthBits == dest.widthBits,
                  (detail.id != AARCH64_INS_REV32 && detail.id != AARCH64_INS_REV64) || dest.widthBits == 64
            else { clobber(detail, into: &registers); return }
            let bits = detail.id == AARCH64_INS_REV16 ? 16 : detail.id == AARCH64_INS_REV32 ? 32 : dest.widthBits
            let value = source(detail.operands[1], in: registers)
            let reversed: AbstractValue
            if case .immediate(let value) = value, let result = ByteReversal.apply(value, bits: bits) {
                reversed = .immediate(result)
            } else if value == .unknown || Self.expressionDepth(value) >= 8 {
                reversed = .unknown
            } else { reversed = .unary(.byteSwap(bits: bits), value) }
            write(dest, reversed, into: &registers)

        case AARCH64_INS_EXTR, AARCH64_INS_ROR, AARCH64_INS_ALIAS_ROR:
            // `ror d, n, m` (RORV) rotates by m mod W: `(n >> k) | (n << ((W -
            // k) mod W))`, both halves n itself at k = 0.
            if detail.id == AARCH64_INS_ROR, detail.operands.count == 3,
               let dest = destinationRegister(detail), dest.kind == .gpr, [32, 64].contains(dest.widthBits),
               let input = detail.operands[1].operand.register, input.kind == .gpr || input.kind == .zero,
               let amount = detail.operands[2].operand.register, amount.kind == .gpr || amount.kind == .zero,
               input.widthBits == dest.widthBits, amount.widthBits == dest.widthBits {
                let width = UInt64(dest.widthBits)
                let value = source(detail.operands[1], in: registers)
                let k = expression(.bitAnd, source(detail.operands[2], in: registers), .immediate(width - 1))
                let back = expression(.bitAnd, expression(.subtract, .immediate(width), k), .immediate(width - 1))
                write(dest, expression(.bitOr, expression(.shiftRight, value, k), expression(.shiftLeft, value, back)),
                      into: &registers)
                return
            }
            // Extract a width-sized window from high:low. The immediate ROR
            // alias supplies the same register for both halves.
            let rotating = detail.id != AARCH64_INS_EXTR
            let shift: Int64? = rotating
                ? (detail.operands.count == 2 && detail.operands[1].shift.type == AARCH64_SFT_ROR
                    ? Int64(detail.operands[1].shift.amount) : nil)
                : (detail.operands.count == 4 ? detail.operands[3].operand.immediateValue : nil)
            guard let dest = destinationRegister(detail), [32, 64].contains(dest.widthBits),
                  dest.kind == .gpr || dest.kind == .zero,
                  detail.operands.count == (rotating ? 2 : 4),
                  let high = detail.operands[1].operand.register,
                  let low = detail.operands[rotating ? 1 : 2].operand.register,
                  high.widthBits == dest.widthBits, low.widthBits == dest.widthBits,
                  high.kind == .gpr || high.kind == .zero,
                  low.kind == .gpr || low.kind == .zero,
                  let shift,
                  shift >= 0, shift < dest.widthBits
            else { clobber(detail, into: &registers); return }
            // Capstone attaches the alias's rotation to its source operand.
            // Strip that metadata and implement the instruction exactly once.
            let lowValue = source(StructuredOperandInfo(operand: .register(low),
                shift: (AARCH64_SFT_INVALID, 0), extender: AARCH64_EXT_INVALID), in: registers)
            // At zero, the high register contributes no bits. Do not shift by
            // the full width, or let an unknown high half poison the low half.
            if shift == 0 { write(dest, lowValue, into: &registers); return }
            let highValue = source(StructuredOperandInfo(operand: .register(high),
                shift: (AARCH64_SFT_INVALID, 0), extender: AARCH64_EXT_INVALID), in: registers)
            let result = expression(.bitOr,
                expression(.shiftRight, lowValue, .immediate(UInt64(shift))),
                expression(.shiftLeft, highValue, .immediate(UInt64(dest.widthBits) - UInt64(shift))))
            write(dest, result, into: &registers)

        case AARCH64_INS_SMULL, AARCH64_INS_UMULL,
             AARCH64_INS_SMADDL, AARCH64_INS_UMADDL,
             AARCH64_INS_SMSUBL, AARCH64_INS_UMSUBL,
             AARCH64_INS_ALIAS_SMNEGL, AARCH64_INS_ALIAS_UMNEGL:
            let fused = detail.id == AARCH64_INS_SMADDL || detail.id == AARCH64_INS_UMADDL
                || detail.id == AARCH64_INS_SMSUBL || detail.id == AARCH64_INS_UMSUBL
            guard let dest = destinationRegister(detail), dest.widthBits == 64,
                  dest.kind == .gpr || dest.kind == .zero,
                  detail.operands.count == (fused ? 4 : 3),
                  let left = detail.operands[1].operand.register, left.widthBits == 32,
                  let right = detail.operands[2].operand.register, right.widthBits == 32,
                  (left.kind == .gpr || left.kind == .zero), (right.kind == .gpr || right.kind == .zero)
            else { clobber(detail, into: &registers); return }
            let signed = detail.id == AARCH64_INS_SMULL || detail.id == AARCH64_INS_SMADDL
                || detail.id == AARCH64_INS_SMSUBL || detail.id == AARCH64_INS_ALIAS_SMNEGL
            func widened(_ reg: PhysReg) -> AbstractValue {
                let value = source(StructuredOperandInfo(operand: .register(reg),
                    shift: (AARCH64_SFT_INVALID, 0), extender: AARCH64_EXT_INVALID), in: registers)
                return signed ? signExtended(value, bits: 32) : value
            }
            let product = expression(.multiply, widened(left), widened(right))
            let subtracting = detail.id == AARCH64_INS_SMSUBL || detail.id == AARCH64_INS_UMSUBL
                || detail.id == AARCH64_INS_ALIAS_SMNEGL || detail.id == AARCH64_INS_ALIAS_UMNEGL
            let addend: AbstractValue
            if fused {
                guard let reg = detail.operands[3].operand.register, reg.widthBits == 64,
                      reg.kind == .gpr || reg.kind == .zero
                else { clobber(detail, into: &registers); return }
                addend = source(detail.operands[3], in: registers)
            } else { addend = .immediate(0) }
            write(dest, fused || subtracting ? expression(subtracting ? .subtract : .add, addend, product)
                : product, into: &registers)

        case AARCH64_INS_MADD, AARCH64_INS_MSUB:
            // Fused multiply-add/subtract: `madd d, n, m, a` = a + n*m,
            // `msub d, n, m, a` = a - n*m — the common shape of `a + b*c` and of
            // the `sdiv`/`msub` pair the compiler emits for `a % b`.
            guard let dest = destinationRegister(detail), detail.operands.count >= 4 else {
                clobber(detail, into: &registers); return
            }
            let product = expression(
                .multiply, source(detail.operands[1], in: registers),
                source(detail.operands[2], in: registers)
            )
            let addend = source(detail.operands[3], in: registers)
            write(dest, expression(detail.id == AARCH64_INS_MADD ? .add : .subtract, addend, product),
                  into: &registers)

        case AARCH64_INS_FADD, AARCH64_INS_FSUB, AARCH64_INS_FMUL, AARCH64_INS_FDIV, AARCH64_INS_FNMUL:
            // The same opcode also has packed vector forms. Their register's
            // bits are several floats, not one scalar floating expression.
            guard let dest = destinationRegister(detail), dest.kind == .vector,
                  [16, 32, 64].contains(dest.widthBits),
                  detail.operands[0].vectorArrangement == AARCH64LAYOUT_INVALID,
                  detail.operands.count >= 3 else {
                clobber(detail, into: &registers); return
            }
            let op: AbstractBinaryOperator = switch detail.id {
            case AARCH64_INS_FADD: .add
            case AARCH64_INS_FSUB: .subtract
            case AARCH64_INS_FDIV: .divide
            default: .multiply // FMUL, FNMUL
            }
            let product = floatBinary(op, source(detail.operands[1], in: registers),
                                      source(detail.operands[2], in: registers), bits: dest.widthBits)
            // FNMUL negates the product: `-(a * b)`.
            let merge = detail.operands[1].operand.register.flatMap { registers[Location($0)] } ?? .unknown
            writeFloatResult(dest, detail.id == AARCH64_INS_FNMUL ? floatUnary(.negate, product, operandBits: nil) : product,
                             merging: merge, into: &registers)

        case AARCH64_INS_FNEG, AARCH64_INS_FSQRT, AARCH64_INS_FABS:
            guard let dest = destinationRegister(detail), dest.kind == .vector,
                  [16, 32, 64].contains(dest.widthBits),
                  detail.operands[0].vectorArrangement == AARCH64LAYOUT_INVALID,
                  detail.operands.count >= 2 else {
                clobber(detail, into: &registers); return
            }
            let op: AbstractUnaryOperator = switch detail.id {
            case AARCH64_INS_FSQRT: .squareRoot
            case AARCH64_INS_FABS: .absoluteValue
            default: .negate // FNEG
            }
            writeFloatResult(dest, floatUnary(op, source(detail.operands[1], in: registers), operandBits: dest.widthBits),
                             merging: registers[Location(dest)] ?? .unknown, into: &registers)

        case AARCH64_INS_FCVT, AARCH64_INS_SCVTF, AARCH64_INS_UCVTF,
             AARCH64_INS_FCVTZS, AARCH64_INS_FCVTZU:
            // A numeric conversion is part of the value: carried through bare,
            // `Double(n) * 1.5` rendered `(arg0 * 0x3ff8000000000000)`, an Int
            // times a 4.6e18 integer. Scalar forms only; a vector form is not
            // modelled.
            guard let dest = destinationRegister(detail),
                  detail.operands.count == 2 || detail.operands.count == 3,
                  detail.operands[1].operand.register != nil,
                  [16, 32, 64].contains(dest.widthBits),
                  detail.operands.allSatisfy({ $0.vectorArrangement == AARCH64LAYOUT_INVALID })
            else { clobber(detail, into: &registers); return }
            // Integer-to-float SIMD forms read integer bits from an FP-bank
            // register, not a floating value. Until bit reinterpretation is
            // modelled for symbolic inputs, preserve only GPR-input forms.
            if (detail.id == AARCH64_INS_SCVTF || detail.id == AARCH64_INS_UCVTF),
               detail.operands[1].operand.register?.kind == .vector {
                clobber(detail, into: &registers); return
            }
            let op: AbstractUnaryOperator = switch detail.id {
            case AARCH64_INS_FCVTZS: .toInteger(signed: true, bits: dest.widthBits)
            case AARCH64_INS_FCVTZU: .toInteger(signed: false, bits: dest.widthBits)
            case AARCH64_INS_UCVTF: .unsignedToFloat(bits: dest.widthBits)
            default: .toFloat(bits: dest.widthBits)
            }
            // `scvtf`/`ucvtf` convert an integer register, whose immediate is
            // the integer it says; `fcvt`/`fcvtz*` a float register.
            let input = detail.operands[1].operand.register
            var operand = source(detail.operands[1], in: registers)
            if input?.kind == .gpr, input?.widthBits == 32, detail.id == AARCH64_INS_SCVTF {
                // A signed word converts its sign-extended value: read as its
                // zero-extended bits, Int32 -1 converted to 4294967295.0.
                operand = Self.signExtended32(operand) { .binary($0, $1, $2) }
            }
            let converted = floatUnary(op, operand,
                                       operandBits: input?.kind == .vector ? input?.widthBits : nil)
            guard detail.operands.count == 3 else {
                writeFloatResult(dest, converted, merging: registers[Location(dest)] ?? .unknown, into: &registers)
                return
            }
            // Fixed point: `ucvtf d0, x0, #2` is `Double(x0) / 4`, the compiler's
            // folding of `* 0.25`. Only the int-to-float direction is modelled.
            switch op { case .toFloat, .unsignedToFloat: break; default: clobber(detail, into: &registers); return }
            guard dest.widthBits == 64 || dest.widthBits == 32,
                  let fractionBits = detail.operands[2].operand.immediateValue,
                  (1...64).contains(fractionBits)
            else { clobber(detail, into: &registers); return }
            let scale = Double(sign: .plus, exponent: Int(fractionBits), significand: 1)
            let scaleBits = dest.widthBits == 64 ? scale.bitPattern : UInt64(Float(scale).bitPattern)
            writeFloatResult(dest, floatBinary(.divide, converted, .immediate(scaleBits), bits: dest.widthBits),
                             merging: registers[Location(dest)] ?? .unknown, into: &registers)

        case AARCH64_INS_FMOV:
            // A register-to-register FP move carries the bits through unchanged;
            // between a float and a general register it changes what they mean.
            guard let dest = destinationRegister(detail), detail.operands.count >= 2 else {
                clobber(detail, into: &registers); return
            }
            // `fmov d0, #<imm>` — decode the encoded float and carry its bit
            // pattern (single- or double-precision per the destination width), so
            // a float context renders it as `0.5`/`2.5` rather than dropping it.
            // A vector immediate (`fmov.2d v0, #3.0`, `fmov.4s`) fills every
            // lane, and a lane move (`fmov v0.d[1], x1`) one; neither is the
            // scalar the register would read as: `fmov.2d v0, #3.0; str q0`
            // stored one Double, lane 1 reading 0, and a Float vector a
            // Double pattern.
            if dest.widthBits == 128 || detail.operands.contains(where: { $0.vectorIndex != nil }) {
                clobber(detail, into: &registers); return
            }
            if let fp = detail.operands[1].operand.floatingPointValue {
                // Each precision's own bit pattern: an `h` register holds a
                // Float16, which as a Double's pattern read `0.0` (its low 16
                // bits) for `fmov h1, #3.0`.
                let bits: UInt64 = switch dest.widthBits {
                case 16: UInt64(Float16(fp).bitPattern)
                case 32: UInt64(Float(fp).bitPattern)
                default: fp.bitPattern
                }
                write(dest, .immediate(bits), into: &registers)
                return
            }
            guard let input = detail.operands[1].operand.register else {
                clobber(detail, into: &registers); return
            }
            let value = source(detail.operands[1], in: registers)
            // Half/general moves have unequal register widths. Both W and X
            // receive only H's sixteen bits, zero-extended; the reverse move
            // discards all but the general register's low sixteen bits.
            if dest.kind == .gpr, input.kind == .vector, input.widthBits == 16,
               [32, 64].contains(dest.widthBits) {
                write(dest, narrowed(Self.bitPattern(of: value, bits: 16), bits: 16), into: &registers)
                return
            }
            if dest.kind == .vector, dest.widthBits == 16, input.kind == .gpr,
               [32, 64].contains(input.widthBits) {
                writeFloatResult(dest, Self.float(fromBits: narrowed(value, bits: 16), bits: 16),
                                 merging: .immediate(0), into: &registers)
                return
            }
            // A float register read into a general one is its bit pattern, an
            // integer: `fmov x8, d0; cmp x8, #0x65` compares `a.bitPattern`,
            // not `a`, and its constants are integers. Carried bare, the
            // Double rendered `(arg0 & 0x7fffffffffffffff) > 1.7976931348623157e+308`
            // for `Int(a)`'s finiteness guard, a float compare false on NaN
            // where the binary traps. An immediate is the same bits either
            // way; the reverse move of a bit pattern is the float again.
            if dest.kind == .gpr, input.kind == .vector, input.widthBits == dest.widthBits {
                write(dest, Self.bitPattern(of: value, bits: dest.widthBits), into: &registers)
                return
            }
            // The other way an integer's bits become a float: `fmov d0, x0;
            // fadd d0, d0, d0` adds `Double(bitPattern: i)` to itself. Carried
            // bare, it rendered `(arg0 + arg0)`, an integer add.
            if dest.kind == .vector, input.kind == .gpr, input.widthBits == dest.widthBits,
               dest.widthBits == 64 || dest.widthBits == 32 {
                writeFloatResult(dest, Self.float(fromBits: value, bits: dest.widthBits),
                                 merging: .immediate(0), into: &registers)
                return
            }
            if dest.kind == .vector, input.kind == .vector, dest.widthBits == input.widthBits,
               [16, 32, 64].contains(dest.widthBits) {
                // A physical word copy retains proven low scalar bits even
                // when reading the whole word as an FP value would decline.
                if detail.operands.count == 2,
                   detail.operands.allSatisfy({ $0.shift.type == AARCH64_SFT_INVALID
                       && $0.extender == AARCH64_EXT_INVALID && $0.vectorArrangement == AARCH64LAYOUT_INVALID }),
                   let raw = registers.registerFacts.snapshotForCopy(Location(input)).value,
                   let partial = Self.partialFloatingCopy(raw, bits: dest.widthBits) {
                    write(dest, partial, into: &registers)
                    return
                }
                // Scalar FMOV always clears its other bits, independently of NEP.
                writeFloatResult(dest, value, merging: .immediate(0), into: &registers)
                return
            }
            write(dest, value, into: &registers)

        case AARCH64_INS_DUP:
            // `dup v0.2d, x9` replicates a general register into both vector
            // lanes: the two words the compiler then stores as a pair to fill a
            // buffer with one repeated value. A narrower lane (`dup v0.4s, w0`)
            // repeats inside each word, which is then `w0 | w0 << 32`, not w0.
            guard let dest = destinationRegister(detail), detail.operands.count >= 2,
                  let lane = detail.operands[1].operand.register, lane.kind == .gpr,
                  lane.widthBits == 64, dest.widthBits == 128
            else { clobber(detail, into: &registers); return }
            // Packed lanes are raw words. A scalar FP read supplies the
            // interpretation; GPR reads and whole-vector stores keep the bits.
            let value = source(detail.operands[1], in: registers)
            write(dest, value == .unknown ? .unknown : .aggregate([value, value]), into: &registers)

        case AARCH64_INS_MOVI:
            guard let dest = destinationRegister(detail), let value = Self.moviValue(detail) else {
                clobber(detail, into: &registers); return
            }
            write(dest, value, into: &registers)

        case AARCH64_INS_MOVK:
            // MOVK's shift is NOT pre-folded, and it merges into the existing value.
            guard let dest = destinationRegister(detail), detail.operands.count >= 2,
                  let imm = detail.operands[1].operand.immediateValue
            else { clobber(detail, into: &registers); return }
            let shift = detail.operands[1].shift.type == AARCH64_SFT_LSL ? UInt64(detail.operands[1].shift.amount) : 0
            // The other 48 bits are the register's own. Reading an untracked
            // register as zero claimed a constant the machine never makes
            // (`movk x0, #1` on an argument rendered `return 1`).
            let kept = expression(.bitAnd, registers[Location(dest)] ?? .unknown, .immediate(~(UInt64(0xffff) << shift)))
            write(dest, expression(.bitOr, kept, .immediate(UInt64(bitPattern: imm) << shift)), into: &registers)

        case AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDRB, AARCH64_INS_LDURB,
             AARCH64_INS_LDRH, AARCH64_INS_LDURH, AARCH64_INS_LDRSB, AARCH64_INS_LDURSB,
             AARCH64_INS_LDRSH, AARCH64_INS_LDURSH, AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
            guard let dest = destinationRegister(detail) else { clobber(detail, into: &registers); return }
            if let word = descriptorRelativeWord(detail, dest: dest, in: registers) {
                write(dest, word, into: &registers)
                return
            }
            noteFieldAccess(insn, detail, in: registers, recordAccess)
            let target = memoryTarget(detail, in: registers)
            let objectField = argumentObjectAccess(detail, in: registers).flatMap { access in
                Self.accessBytes(detail).flatMap { argumentObjectField(access, bytes: $0) }
            }
            applyWriteback(detail, into: &registers)
            if let objectField {
                switch detail.id {
                case AARCH64_INS_LDRSB, AARCH64_INS_LDURSB, AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
                     AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
                    write(dest, signExtended(objectField, bits: (Self.accessBytes(detail) ?? 8) * 8), into: &registers)
                default:
                    write(dest, objectField, into: &registers)
                    // A load is already the field's width: nothing to mask.
                    registers[Location(dest)] = objectField
                }
                return
            }
            switch target {
            case .stackSlot(let key):
                let offset = Self.stackOffset(from: key)
                let bytes = Self.accessBytes(detail) ?? max(dest.widthBits / 8, 1)
                if let offset { recordFrameLoad?(FrameLoad(address: insn.address, slot: offset, bytes: bytes)) }
                var value = offset.map { Self.stackValue(at: $0, bytes: bytes, in: registers) } ?? .unknown
                // A word stored from one register file and reloaded into the
                // other is its bits reinterpreted, as an `fmov` would be: -Onone
                // `unsafeBitCast(a, to: Int.self)` is `str d0, [sp]; ldr x9,
                // [sp]`. Carried bare, `~bits == 7` rendered
                // `((-arg0 - 5e-324) != 3.5e-323)`.
                // A `q` load gathers words whatever stored them, so it stays out.
                if value != .unknown, let offset, dest.widthBits <= 64,
                   case .immediate(let file)? = registers.frame[offset, .bank] {
                    switch (dest.kind, file) {
                    case (.gpr, 16), (.gpr, 32), (.gpr, 64):
                        value = Self.bitPattern(of: value, bits: Int(file))
                    case (.vector, 128):
                        // A packed SIMD store establishes raw word provenance.
                        value = Self.float(fromBits: narrowed(value, bits: dest.widthBits), bits: dest.widthBits)
                    case (.vector, 0):
                        let stored = registers.frame[offset, .width]
                        value = dest.widthBits >= 16 && stored == .immediate(UInt64(bytes))
                            ? Self.float(fromBits: value, bits: dest.widthBits) : .unknown
                    case (.vector, _) where file != UInt64(dest.widthBits):
                        value = .unknown // a Double's word read as a Float, or the reverse
                    default: break
                    }
                }
                if dest.kind == .gpr {
                    // A word load can read the upper half of an eight-byte
                    // zero store. Require its stored width as well as its
                    // value. The stack state has already forgotten stores
                    // that a call or an overlapping write could clobber.
                    if value == .unknown, let offset,
                       bytes == MemoryLayout<UInt32>.size,
                       detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR,
                       case let (start, overflow) = offset.subtractingReportingOverflow(Int64(bytes)), !overflow,
                       registers.frame[start] == .immediate(0),
                       registers.frame[start, .width] == .immediate(UInt64(MemoryLayout<UInt64>.size)) {
                        value = .immediate(0)
                    }
                    value = Self.integerRegisterValue(value, bits: min(bytes * 8, 64))
                    switch detail.id {
                    case AARCH64_INS_LDRSB, AARCH64_INS_LDURSB,
                         AARCH64_INS_LDRSH, AARCH64_INS_LDURSH,
                         AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
                        value = signExtended(value, bits: bytes * 8)
                    default: value = narrowed(value, bits: min(bytes * 8, 64))
                    }
                    if bytes == 8, dest.widthBits == 64, let offset { recordFrameRead?(insn.address, offset) }
                }
                write(dest, Self.reloadedFloat(value, bits: dest.kind == .vector ? dest.widthBits : nil), into: &registers)
            case .absolute(let address):
                // Only pointer-width loads can safely denote a selref/GOT slot.
                // A 16-byte vector load from a fixed address is two such words
                // (a literal-pool constant the enrichment pass may read).
                let isPointerLoad = detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR
                if isPointerLoad, dest.kind == .vector, dest.widthBits == 128 {
                    write(dest, .aggregate([.loaded(address), .loaded(address &+ 8)]), into: &registers)
                } else if isPointerLoad, [16, 32].contains(dest.widthBits) {
                    write(dest, .loadedBits(address: address, bytes: dest.widthBits / 8), into: &registers)
                } else {
                    write(dest, isPointerLoad ? .loaded(address) : .unknown, into: &registers)
                }
            case .selfField(let offset):
                let field = AbstractValue.selfFieldValue(offset: offset)
                let value: AbstractValue
                if let bits = Self.signedLoadBits(detail) {
                    // Sign-extend from the memory width. write(W) separately
                    // clears the high word, as it does for other W producers.
                    value = signExtended(field, bits: bits)
                } else if let bits = Self.zeroExtendingSubwordLoadBits(detail) {
                    value = narrowed(field, bits: bits)
                } else {
                    value = field
                }
                write(dest, value, into: &registers)
            case .throughStaticPointer(let slot, let offset):
                let isPointerLoad = (detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR)
                    && dest.kind == .gpr && dest.widthBits == 64
                write(dest, isPointerLoad ? .loadedThrough(slot: slot, offset: offset) : .unknown, into: &registers)
            case .throughValue(let base, let offset):
                let isPointerLoad = (detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR)
                    && dest.kind == .gpr && dest.widthBits == 64
                if isPointerLoad, base == .genericMetadata(Self.selfMetadataName),
                   let parameter = selfMetadataArguments[offset] {
                    // A generic argument read out of Self's own metadata is
                    // that parameter's metadata, which never changes.
                    write(dest, .genericMetadata(parameter), into: &registers)
                } else {
                    write(dest, isPointerLoad ? .loadedFrom(base, offset: offset) : .unknown, into: &registers)
                }
            case .vtableMethod(let offset):
                // The dispatch loads the vtable slot only through a pointer-width
                // read; a narrower load isn't a method pointer. `ldr` is
                // also the mnemonic of a 32-bit and of a floating-point
                // load, so the destination says which this is: `ldr w1,
                // [x8, #0x30]` reads the InstanceSize word of class
                // metadata, and it read `swift_deallocClassInstance(self,
                // (ForeignSuper.GEnc.mine() -> A & 0xffffffff), ?)`.
                let isPointerLoad = (detail.id == AARCH64_INS_LDR || detail.id == AARCH64_INS_LDUR)
                    && dest.kind == .gpr && dest.widthBits == 64
                write(dest, isPointerLoad ? .selfVTableMethod(offset: offset) : .unknown, into: &registers)
            case .resultSlot(let offset):
                // Reading the buffer back: only an exact-width match of a tracked
                // store is known.
                let bytes = Self.accessBytes(detail) ?? max(dest.widthBits / 8, 1)
                let value = registers[Self.resultKey(offset, bytes: bytes)] ?? .unknown
                write(dest, Self.reloadedFloat(value, bits: dest.kind == .vector ? dest.widthBits : nil), into: &registers)
            case .asyncSlot(let offset):
                // Only a full-width integer load carries a pointer: `ldr w9`
                // drops its upper bits and `ldr d0` is a floating value. A value
                // this funclet itself stored there earlier comes back first.
                let isPointerLoad = dest.kind == .gpr && dest.widthBits == 64
                let stored = registers[Self.contextSlotKey(offset)] ?? .unknown
                write(dest, isPointerLoad ? stored : .unknown, into: &registers)
            case .asyncCalleeSlot(let offset):
                // The callee context's first word is the caller's own context;
                // nothing else in it is known here.
                let isPointerLoad = dest.kind == .gpr && dest.widthBits == 64
                write(dest, isPointerLoad && offset == 0 ? (registers[Self.calleeParentKey] ?? .unknown) : .unknown, into: &registers)
            case .arrayElement, .none: write(dest, .unknown, into: &registers)
            }

        // A store writes memory, not a register — but it populates a stack slot,
        // which is how a value materialised before a branch reaches a call after it.
        case AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STRB, AARCH64_INS_STURB,
             AARCH64_INS_STRH, AARCH64_INS_STURH:
            noteFieldAccess(insn, detail, in: registers, recordAccess)
            let target = memoryTarget(detail, in: registers)
            if let first = detail.operands.first {
                let value = storedSource(first, in: registers)
                if case .stackSlot(let key)? = target {
                    if let offset = Self.stackOffset(from: key) {
                        let bytes = Self.accessBytes(detail) ?? 8
                        let stored = first.operand.register?.kind == .gpr
                            ? narrowed(value, bits: min(bytes * 8, 64)) : value
                        Self.storeStack(stored, at: offset, bytes: bytes, outgoing: true,
                                        from: first.operand.register, into: &registers)
                    }
                }
                if case .arrayElement(let site, let offset)? = target {
                    // A store narrower than its general register keeps only
                    // the low bytes: `strb w8, [x0, #0x20]` of
                    // `[UInt8(truncatingIfNeeded: x), 2]` is not the `arg0 &
                    // 0xffffffff` that w8 holds, and the literal read
                    // `[(arg0 & 0xffffffff), 2]`.
                    let bytes = Self.accessBytes(detail) ?? 8
                    let narrows = Self.storeKeepsOnlyLowBytes(
                        bytes: bytes, isGeneralRegister: first.operand.register?.kind == .gpr)
                    recordArrayElement?(site, offset, narrows ? narrowed(value, bits: bytes * 8) : value)
                }
                if case .selfField = target {
                    // A register holding a prior field load is a snapshot.
                    // Keeping `.selfFieldValue` through the write would render
                    // that old register as the field's new value.
                    Self.invalidateSelfFieldAliases(in: &registers)
                }
                if case .resultSlot(let offset)? = target {
                    let bytes = Self.accessBytes(detail) ?? 8
                    // A store narrower than its general register keeps only
                    // the low bytes: `strh w0` into an Int16 field of the
                    // result is not the `arg0 & 0xffffffff` that w0 holds.
                    let general = first.operand.register?.kind == .gpr
                    let stored = general && bytes < 8 ? narrowed(value, bits: bytes * 8) : value
                    Self.storeResult(stored, at: offset, bytes: bytes, into: &registers)
                }
                if case .asyncSlot(let offset)? = target {
                    // -Onone stores x22 into its own context (`str x9, [x22,
                    // #0x10]`) and reaches ResumeParent through it at each exit;
                    // forwarding the store is what proves those exits returns.
                    if (detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR),
                       Self.isFullWidthGPR(first) {
                        recordSlotStore?(offset, value)
                        if value != .unknown { registers[Self.contextSlotKey(offset)] = value }
                    }
                }
                if case .asyncCalleeSlot(0)? = target,
                   (detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR),
                   Self.isFullWidthGPR(first) {
                    registers[Self.calleeParentKey] = value == .unknown ? nil : value
                }
                // A full-width store establishes a useful equality: its source
                // register now also holds the current ivar value. Canonicalizing
                // that one register (without rewriting unrelated pointer aliases)
                // lets paths such as
                // `if (enabled) _count += delta; return _count` meet back at the
                // return even though one path performed arithmetic.
                if (detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR),
                   value != .unknown, !Self.isArgument(value), case .selfField(let offset)? = target,
                   let sourceRegister = first.operand.register, sourceRegister.kind == .gpr {
                    // A SIMD register's precision and upper-bit proof must not
                    // be replaced by an untyped field alias after the store.
                    write(sourceRegister, .selfFieldValue(offset: offset), into: &registers)
                    recordFieldAlias?(offset, sourceRegister.widthBits / 8)
                }
            }
            applyWriteback(detail, into: &registers)

        case AARCH64_INS_STP, AARCH64_INS_STNP:
            noteFieldAccess(insn, detail, in: registers, recordAccess)
            let target = memoryTarget(detail, in: registers)
            if case .stackSlot(let key)? = target,
               let offset = Self.stackOffset(from: key),
               let bytes = detail.operands.first?.operand.register.map({ $0.widthBits / 8 }) {
                for (index, operand) in detail.operands.prefix(2).enumerated() {
                    Self.storeStack(
                        storedSource(operand, in: registers),
                        at: offset + Int64(index * bytes), bytes: bytes,
                        outgoing: true, from: operand.operand.register, into: &registers
                    )
                }
            } else if case .selfField(let offset)? = target,
                      let bytes = detail.operands.first?.operand.register.map({ $0.widthBits / 8 }) {
                Self.invalidateSelfFieldAliases(in: &registers)
                for (index, operand) in detail.operands.prefix(2).enumerated() {
                    // A constant stays a constant. Renamed to the field it was
                    // stored to, the `movi v0.2d, #0` an initializer zeroes
                    // every field with rendered each later store of it as a
                    // copy of the field before: `self.point = self.other`, a
                    // pair of Doubles from a pair of Ints.
                    if let register = operand.operand.register, !Self.isConstant(storedSource(operand, in: registers)),
                       !Self.isArgument(storedSource(operand, in: registers)) {
                        write(register, .selfFieldValue(offset: offset + index * bytes), into: &registers)
                        recordFieldAlias?(offset + index * bytes, bytes)
                    }
                }
            } else if case .arrayElement(let site, let offset)? = target,
                      let bytes = detail.operands.first?.operand.register.map({ $0.widthBits / 8 }) {
                // A wide element (e.g. a 16-byte String) stored as a register pair.
                for (index, operand) in detail.operands.prefix(2).enumerated() {
                    recordArrayElement?(site, offset + index * bytes, storedSource(operand, in: registers))
                }
            } else if case .resultSlot(let offset)? = target,
                      let bytes = detail.operands.first?.operand.register.map({ $0.widthBits / 8 }) {
                for (index, operand) in detail.operands.prefix(2).enumerated() {
                    Self.storeResult(storedSource(operand, in: registers), at: offset + index * bytes,
                                     bytes: bytes, into: &registers)
                }
            } else if case .asyncSlot(let offset)? = target,
                      detail.operands.count >= 3,
                      detail.operands.prefix(2).allSatisfy({ Self.isFullWidthGPR($0) }) {
                // `stp x22, x8, [x0]` is how the caller's context and the resume
                // pointer are written into a fresh callee context; the same shape
                // spills two locals into the function's own context.
                for (index, operand) in detail.operands.prefix(2).enumerated() {
                    let value = storedSource(operand, in: registers)
                    registers[Self.contextSlotKey(offset + index * 8)] = value == .unknown ? nil : value
                    recordSlotStore?(offset + index * 8, storedSource(operand, in: registers))
                }
            }
            if case .asyncCalleeSlot(let offset)? = target,
               detail.operands.count >= 3,
               detail.operands.prefix(2).allSatisfy({ Self.isFullWidthGPR($0) }) {
                for (index, operand) in detail.operands.prefix(2).enumerated() where offset + index * 8 == 0 {
                    let value = storedSource(operand, in: registers)
                    registers[Self.calleeParentKey] = value == .unknown ? nil : value
                }
            }
            // Stores two registers; writes none. Writeback still applies —
            // `stp x29, x30, [sp, #-0x70]!` is the standard prologue, and missing
            // it desynchronises the frame for every stack slot that follows.
            applyWriteback(detail, into: &registers)

        case AARCH64_INS_LDP, AARCH64_INS_LDNP:
            // A 16-byte Swift.String field arrives exactly here. Pair loads are
            // also how optimized Objective-C methods pull arguments 6+ back out
            // of their entry stack area.
            noteFieldAccess(insn, detail, in: registers, recordAccess)
            let target = memoryTarget(detail, in: registers)
            let registerBytes = detail.operands.first?.operand.register.map { $0.widthBits / 8 } ?? 8
            let objectAccess = argumentObjectAccess(detail, in: registers)
            if case .stackSlot(let key)? = target, let offset = Self.stackOffset(from: key) {
                recordFrameLoad?(FrameLoad(address: insn.address, slot: offset, bytes: registerBytes * 2))
            }
            for (index, operand) in detail.operands.prefix(2).enumerated() {
                guard let register = operand.operand.register else { continue }
                // Each register is its own load: a pair that covers one wide
                // field (a String) reads no field in either half.
                if let objectAccess {
                    let word = (argument: objectAccess.argument, offset: objectAccess.offset + index * registerBytes)
                    let field = argumentObjectField(word, bytes: registerBytes)
                    write(register, field ?? .unknown, into: &registers)
                    if let field { registers[Location(register)] = field }
                    continue
                }
                let value: AbstractValue = switch target {
                case .stackSlot(let key):
                    Self.stackOffset(from: key).flatMap {
                        Self.stackValue(
                            at: $0 + Int64(index * registerBytes),
                            bytes: registerBytes, in: registers
                        )
                    } ?? .unknown
                case .selfField(let offset):
                    .selfFieldValue(offset: offset + index * registerBytes)
                case .resultSlot(let offset):
                    registers[Self.resultKey(offset + index * registerBytes, bytes: registerBytes)] ?? .unknown
                case .asyncSlot(let offset) where register.kind == .gpr && registerBytes == 8:
                    registers[Self.contextSlotKey(offset + index * 8)] ?? .unknown
                case .asyncCalleeSlot(let offset) where register.kind == .gpr && registerBytes == 8
                    && offset + index * 8 == 0:
                    registers[Self.calleeParentKey] ?? .unknown
                // `ldp x19, x21, [x0, #0x18]`: an existential argument's
                // metadata and table together, each word as its own load.
                case .throughValue(.argument(let argument), 0x18) where register.kind == .gpr && registerBytes == 8:
                    .loadedFrom(.argument(argument), offset: 0x18 + index * 8)
                case .absolute, .vtableMethod, .arrayElement, .asyncSlot, .asyncCalleeSlot, .throughStaticPointer,
                     .throughValue, .none:
                    .unknown
                }
                write(register, Self.reloadedFloat(value, bits: register.kind == .vector ? register.widthBits : nil), into: &registers)
            }
            applyWriteback(detail, into: &registers)

        case AARCH64_INS_ALIAS_CMP, AARCH64_INS_ALIAS_CMN, AARCH64_INS_ALIAS_TST, AARCH64_INS_CCMP, AARCH64_INS_CCMN:
            // These write only NZCV, never a general register — critically they
            // must NOT reach the default, since Capstone renders `cmp x1, #1` with
            // x1 as its first operand (it aliases `subs xzr, x1, #1`) and a
            // destination-clobbering default would destroy x1. Record the flags
            // value so a following `cset`/`csel` can reconstruct the comparison.
            // `cmp` compares `a - b`, `cmn` compares `a + b`, `tst` is `a & b`.
            if detail.operands.count >= 2 {
                let lhs = source(detail.operands[0], in: registers)
                let rhs = source(detail.operands[1], in: registers)
                switch detail.id {
                case AARCH64_INS_ALIAS_CMP:
                    // Keep the operands: folding the difference loses overflow
                    // and register width before a conditional compare reads it.
                    registers[Self.flagsKey] = .binary(.subtract, lhs, rhs)
                    registers[Self.flagsWidthKey] = .immediate(UInt64(detail.operands[0].operand.register?.widthBits ?? 64))
                case AARCH64_INS_ALIAS_CMN:
                    registers[Self.flagsKey] = .binary(.add, lhs, rhs)
                    registers[Self.flagsWidthKey] = .immediate(UInt64(detail.operands[0].operand.register?.widthBits ?? 64))
                case AARCH64_INS_ALIAS_TST:
                    registers[Self.flagsKey] = testFlags(lhs, rhs, value: expression(.bitAnd, lhs, rhs))
                    registers[Self.flagsWidthKey] = .immediate(UInt64(detail.operands[0].operand.register?.widthBits ?? 64))
                case AARCH64_INS_CCMP:
                    guard detail.operands.count >= 3,
                          let fallback = detail.operands[2].operand.immediateValue, (0..<16).contains(fallback),
                          let incomingFlags,
                          let condition = flagCondition(incomingFlags, code: detail.conditionCode, width: incomingFlagsWidth, requireComplete: true),
                          condition != .unknown, lhs != .unknown, rhs != .unknown
                    else { return }
                    let width = detail.operands[0].operand.register?.widthBits ?? 64
                    let conditions = Self.flagCodes.map { code -> AbstractValue in
                        let compared = subtractionCondition(lhs, rhs, code: code, width: width)
                        let alternate = AbstractValue.immediate(Self.literalFlagCondition(UInt64(fallback), code: code) ? 1 : 0)
                        if case .immediate(let taken) = condition { return taken != 0 ? compared : alternate }
                        guard compared != .unknown, Self.expressionDepth(condition) < 8,
                              Self.expressionDepth(compared) < 8 else { return .unknown }
                        if compared == alternate { return alternate }
                        return .select(condition: condition, whenTrue: compared, whenFalse: alternate)
                    }
                    registers[Self.flagsKey] = .aggregate(conditions)
                default: registers[Self.flagsKey] = nil // CCMN remains declined.
                }
            } else {
                registers[Self.flagsKey] = nil
            }

        case AARCH64_INS_ALIAS_CSET, AARCH64_INS_ALIAS_CSETM:
            // `cset wd, <cc>` materialises the flags as a boolean. Reconstruct the
            // comparison from the recorded flags value and the condition code.
            guard let dest = destinationRegister(detail),
                  let flags = registers[Self.flagsKey],
                  let condition = flagCondition(flags, code: detail.conditionCode, width: registers[Self.flagsWidthKey]),
                  condition != .unknown
            else { clobber(detail, into: &registers); return }
            var result = condition
            if detail.id == AARCH64_INS_ALIAS_CSETM {
                // All ones when the condition holds: `0 - c`, masked to a
                // 32-bit destination. A constant condition folds.
                result = expression(.subtract, .immediate(0), condition)
                if dest.widthBits == 32 { result = expression(.bitAnd, result, .immediate(0xffff_ffff)) }
            }
            write(dest, result, into: &registers)

        case AARCH64_INS_ALIAS_CINC, AARCH64_INS_ALIAS_CNEG, AARCH64_INS_ALIAS_CINV:
            // `cinc d, n, cc` is `cc ? n + 1 : n`; `cneg` negates and `cinv`
            // complements under the condition (CSINC/CSNEG/CSINV with both
            // sources n and the condition inverted).
            guard let dest = destinationRegister(detail), detail.operands.count == 2,
                  let flags = registers[Self.flagsKey],
                  let condition = flagCondition(flags, code: detail.conditionCode, width: registers[Self.flagsWidthKey]),
                  condition != .unknown
            else { clobber(detail, into: &registers); return }
            let input = source(detail.operands[1], in: registers)
            guard input != .unknown else { clobber(detail, into: &registers); return }
            var changed: AbstractValue = switch detail.id {
            case AARCH64_INS_ALIAS_CINC: expression(.add, input, .immediate(1))
            case AARCH64_INS_ALIAS_CNEG:
                if case .immediate(let bits) = input { .immediate(0 &- bits) } else { .unary(.negate, input) }
            default:
                if case .immediate(let bits) = input { .immediate(~bits) } else { .unary(.bitwiseNot, input) }
            }
            var unchanged = input
            if dest.widthBits == 32 {
                if case .immediate(let bits) = changed { changed = .immediate(bits & 0xffff_ffff) }
                if case .immediate(let bits) = unchanged { unchanged = .immediate(bits & 0xffff_ffff) }
            }
            let result: AbstractValue = if case .immediate(let taken) = condition {
                taken != 0 ? changed : unchanged
            } else {
                changed == .unknown ? .unknown : .select(condition: condition, whenTrue: changed, whenFalse: unchanged)
            }
            write(dest, result, into: &registers)

        case AARCH64_INS_CSEL, AARCH64_INS_CSINC, AARCH64_INS_CSINV, AARCH64_INS_CSNEG:
            // The branchless ternary: `csel d, n, m, cc` = cc ? n : m. The
            // `inc`/`inv`/`neg` variants apply +1 / bitwise-not / negate to the
            // false operand. This is how `-O` lowers a ternary, so it produces the
            // same `.select` a `-Onone` diamond does.
            guard let dest = destinationRegister(detail), detail.operands.count >= 3,
                  let flags = registers[Self.flagsKey],
                  let condition = flagCondition(flags, code: detail.conditionCode, width: registers[Self.flagsWidthKey]),
                  condition != .unknown
            else { clobber(detail, into: &registers); return }
            let whenTrue = source(detail.operands[1], in: registers)
            let falseOperand = source(detail.operands[2], in: registers)
            var whenFalse: AbstractValue = switch detail.id {
            case AARCH64_INS_CSINC: expression(.add, falseOperand, .immediate(1))
            case AARCH64_INS_CSINV:
                if case .immediate(let bits) = falseOperand { .immediate(~bits) }
                else if falseOperand == .unknown { .unknown } else { .unary(.bitwiseNot, falseOperand) }
            case AARCH64_INS_CSNEG:
                if case .immediate(let bits) = falseOperand { .immediate(0 &- bits) }
                else if falseOperand == .unknown { .unknown } else { .unary(.negate, falseOperand) }
            default: falseOperand
            }
            // The arms are what the 32-bit destination holds: `csinc w0, …` of
            // 0xffffffff is 0, not 0x1_0000_0000.
            var whenTrueValue = whenTrue
            if dest.widthBits == 32 {
                if case .immediate(let bits) = whenTrueValue { whenTrueValue = .immediate(bits & 0xffff_ffff) }
                if case .immediate(let bits) = whenFalse { whenFalse = .immediate(bits & 0xffff_ffff) }
            }
            let result: AbstractValue
            if case .immediate(let taken) = condition {
                // A constant condition selects one arm: `(1 ? 11 : 22)` is 11.
                result = taken != 0 ? whenTrueValue : whenFalse
            } else {
                result = (condition == .unknown || whenTrueValue == .unknown || whenFalse == .unknown)
                    ? .unknown
                    : .select(condition: condition, whenTrue: whenTrueValue, whenFalse: whenFalse)
            }
            write(dest, result, into: &registers)

        default:
            clobber(detail, into: &registers)
        }
    }

    /// What an unmodelled instruction writes.
    ///
    /// The default is **operand 0**, because that is what almost every ARM64
    /// instruction writes, and the exceptions are enumerable. Clobbering every
    /// register an instruction merely *names* would be sound but destroys real
    /// information: `csel x0, x1, x19, eq` only writes x0, and killing x19 —
    /// which is callee-saved and routinely holds a receiver across a call —
    /// silently drops arguments that were previously recovered.
    ///
    /// Validation: a register the instruction writes (by Capstone's access
    /// flags) that held a proven value and that the transfer never wrote was
    /// not modelled, and its stale value can render as a confident argument.
    /// Calls are exempt (the ABI, not the instruction, says what survives).
    private static func checkWritesModelled(_ insn: Instruction, before: State, written modelled: Set<String>) {
        guard insn.controlFlow != .call, let detail = insn.detail else { return }
        var written = Set<String>()
        for info in detail.operands {
            if case .register(let register) = info.operand, info.isWritten, register.kind == .gpr {
                written.insert(register.key)
            }
        }
        for key in written.subtracting(modelled).sorted() {
            guard let location = Location(key: key), let old = before[location], old != .unknown else { continue }
            Probe.record(.tracerUnmodelledWrite, at: insn.address,
                         ["register": .label(key), "instruction": .label(insn.text), "kept": .label("\(old)")])
        }
    }

    /// Being wrong here is asymmetric, and the tables reflect that. Over-
    /// clobbering costs precision (a `?` where a value was known). Under-
    /// clobbering leaves a stale value that renders as a confident, fabricated
    /// argument — which the "never invent" rule forbids. So a family is listed
    /// only when its members provably write nothing (plain stores), and
    /// anything whose destination is not operand 0 (the atomics) clobbers wide.
    private func clobber(_ detail: StructuredInsn, into registers: inout State) {
        let id = detail.id.rawValue
        if Self.storesWithoutRegisterWrite.contains(id) {
            applyWriteback(detail, into: &registers)
            return
        }
        if Self.atomicReadModifyWrite.contains(id) || Self.pairLoads.contains(id) {
            for operand in detail.operands {
                if let reg = operand.operand.register { write(reg, .unknown, into: &registers) }
            }
            applyWriteback(detail, into: &registers)
            return
        }
        if let dest = destinationRegister(detail) { write(dest, .unknown, into: &registers) }
        applyWriteback(detail, into: &registers)
    }

    /// Whether an instruction's register writes are not all in Capstone's
    /// access marks: every register operand counts as written (`clobber`).
    static func writesEveryRegisterOperand(_ detail: StructuredInsn) -> Bool {
        atomicReadModifyWrite.contains(detail.id.rawValue) || pairLoads.contains(detail.id.rawValue)
    }

    /// Stores write memory, not registers.
    ///
    /// The exclusive stores (STXR/STLXR/STXP/STLXP) are deliberately ABSENT:
    /// they write a status register in operand 0, so the default handles them.
    /// The old text path matched `hasPrefix("st")` and clobbered nothing for
    /// them, leaving a stale value to render as a later call argument.
    private static let storesWithoutRegisterWrite: Set<UInt32> = Set([
        AARCH64_INS_ST1, AARCH64_INS_ST1B, AARCH64_INS_ST1D, AARCH64_INS_ST1H, AARCH64_INS_ST1Q,
        AARCH64_INS_ST1W, AARCH64_INS_ST2, AARCH64_INS_ST2B, AARCH64_INS_ST2D, AARCH64_INS_ST2G,
        AARCH64_INS_ST2H, AARCH64_INS_ST2W, AARCH64_INS_ST3, AARCH64_INS_ST3B, AARCH64_INS_ST3D,
        AARCH64_INS_ST3H, AARCH64_INS_ST3W, AARCH64_INS_ST4, AARCH64_INS_ST4B, AARCH64_INS_ST4D,
        AARCH64_INS_ST4H, AARCH64_INS_ST4W, AARCH64_INS_ST64B, AARCH64_INS_ST64BV, AARCH64_INS_ST64BV0,
        AARCH64_INS_ALIAS_STADD, AARCH64_INS_ALIAS_STADDB, AARCH64_INS_ALIAS_STADDH, AARCH64_INS_ALIAS_STADDL,
        AARCH64_INS_ALIAS_STADDLB, AARCH64_INS_ALIAS_STADDLH, AARCH64_INS_ALIAS_STCLR, AARCH64_INS_ALIAS_STCLRB,
        AARCH64_INS_ALIAS_STCLRH, AARCH64_INS_ALIAS_STCLRL, AARCH64_INS_ALIAS_STCLRLB, AARCH64_INS_ALIAS_STCLRLH,
        AARCH64_INS_ALIAS_STEOR, AARCH64_INS_ALIAS_STEORB, AARCH64_INS_ALIAS_STEORH, AARCH64_INS_ALIAS_STEORL,
        AARCH64_INS_ALIAS_STEORLB, AARCH64_INS_ALIAS_STEORLH, AARCH64_INS_STG, AARCH64_INS_STGM, AARCH64_INS_STGP,
        AARCH64_INS_STLLR, AARCH64_INS_STLLRB, AARCH64_INS_STLLRH, AARCH64_INS_STLR, AARCH64_INS_STLRB,
        AARCH64_INS_STLRH, AARCH64_INS_STLUR, AARCH64_INS_STLURB, AARCH64_INS_STLURH, AARCH64_INS_STNP,
        AARCH64_INS_STNT1B, AARCH64_INS_STNT1D, AARCH64_INS_STNT1H, AARCH64_INS_STNT1W, AARCH64_INS_STP,
        AARCH64_INS_STR, AARCH64_INS_STRB, AARCH64_INS_STRH, AARCH64_INS_ALIAS_STSET, AARCH64_INS_ALIAS_STSETB,
        AARCH64_INS_ALIAS_STSETH, AARCH64_INS_ALIAS_STSETL, AARCH64_INS_ALIAS_STSETLB, AARCH64_INS_ALIAS_STSETLH,
        AARCH64_INS_ALIAS_STSMAX, AARCH64_INS_ALIAS_STSMAXB, AARCH64_INS_ALIAS_STSMAXH, AARCH64_INS_ALIAS_STSMAXL,
        AARCH64_INS_ALIAS_STSMAXLB, AARCH64_INS_ALIAS_STSMAXLH, AARCH64_INS_ALIAS_STSMIN, AARCH64_INS_ALIAS_STSMINB,
        AARCH64_INS_ALIAS_STSMINH, AARCH64_INS_ALIAS_STSMINL, AARCH64_INS_ALIAS_STSMINLB, AARCH64_INS_ALIAS_STSMINLH,
        AARCH64_INS_STTR, AARCH64_INS_STTRB, AARCH64_INS_STTRH, AARCH64_INS_ALIAS_STUMAX, AARCH64_INS_ALIAS_STUMAXB,
        AARCH64_INS_ALIAS_STUMAXH, AARCH64_INS_ALIAS_STUMAXL, AARCH64_INS_ALIAS_STUMAXLB, AARCH64_INS_ALIAS_STUMAXLH,
        AARCH64_INS_ALIAS_STUMIN, AARCH64_INS_ALIAS_STUMINB, AARCH64_INS_ALIAS_STUMINH, AARCH64_INS_ALIAS_STUMINL,
        AARCH64_INS_ALIAS_STUMINLB, AARCH64_INS_ALIAS_STUMINLH, AARCH64_INS_STUR, AARCH64_INS_STURB,
        AARCH64_INS_STURH, AARCH64_INS_STZ2G, AARCH64_INS_STZG, AARCH64_INS_STZGM
    ].map(\.rawValue))

    /// Atomic read-modify-write. The destination is operand **1**, not 0, and
    /// Capstone reports no operand accesses at all for these (`op.access` is 0
    /// on every operand; `cs_regs_access` claims they write nothing). Clobber
    /// every register operand: imprecise, since operand 0 is only read, but
    /// never a lie. 583 sites in CoreLocation's __text.
    private static let atomicReadModifyWrite: Set<UInt32> = Set([
        AARCH64_INS_CAS, AARCH64_INS_CASA, AARCH64_INS_CASAB, AARCH64_INS_CASAH, AARCH64_INS_CASAL,
        AARCH64_INS_CASALB, AARCH64_INS_CASALH, AARCH64_INS_CASB, AARCH64_INS_CASH, AARCH64_INS_CASL,
        AARCH64_INS_CASLB, AARCH64_INS_CASLH, AARCH64_INS_CASP, AARCH64_INS_CASPA, AARCH64_INS_CASPAL,
        AARCH64_INS_CASPL, AARCH64_INS_LDADD, AARCH64_INS_LDADDA, AARCH64_INS_LDADDAB,
        AARCH64_INS_LDADDAH, AARCH64_INS_LDADDAL, AARCH64_INS_LDADDALB, AARCH64_INS_LDADDALH,
        AARCH64_INS_LDADDB, AARCH64_INS_LDADDH, AARCH64_INS_LDADDL, AARCH64_INS_LDADDLB,
        AARCH64_INS_LDADDLH, AARCH64_INS_LDCLR, AARCH64_INS_LDCLRA, AARCH64_INS_LDCLRAB,
        AARCH64_INS_LDCLRAH, AARCH64_INS_LDCLRAL, AARCH64_INS_LDCLRALB, AARCH64_INS_LDCLRALH,
        AARCH64_INS_LDCLRB, AARCH64_INS_LDCLRH, AARCH64_INS_LDCLRL, AARCH64_INS_LDCLRLB,
        AARCH64_INS_LDCLRLH, AARCH64_INS_LDEOR, AARCH64_INS_LDEORA, AARCH64_INS_LDEORAB,
        AARCH64_INS_LDEORAH, AARCH64_INS_LDEORAL, AARCH64_INS_LDEORALB, AARCH64_INS_LDEORALH,
        AARCH64_INS_LDEORB, AARCH64_INS_LDEORH, AARCH64_INS_LDEORL, AARCH64_INS_LDEORLB,
        AARCH64_INS_LDEORLH, AARCH64_INS_LDSET, AARCH64_INS_LDSETA, AARCH64_INS_LDSETAB,
        AARCH64_INS_LDSETAH, AARCH64_INS_LDSETAL, AARCH64_INS_LDSETALB, AARCH64_INS_LDSETALH,
        AARCH64_INS_LDSETB, AARCH64_INS_LDSETH, AARCH64_INS_LDSETL, AARCH64_INS_LDSETLB,
        AARCH64_INS_LDSETLH, AARCH64_INS_LDSMAX, AARCH64_INS_LDSMAXA, AARCH64_INS_LDSMAXAB,
        AARCH64_INS_LDSMAXAH, AARCH64_INS_LDSMAXAL, AARCH64_INS_LDSMAXALB, AARCH64_INS_LDSMAXALH,
        AARCH64_INS_LDSMAXB, AARCH64_INS_LDSMAXH, AARCH64_INS_LDSMAXL, AARCH64_INS_LDSMAXLB,
        AARCH64_INS_LDSMAXLH, AARCH64_INS_LDSMIN, AARCH64_INS_LDSMINA, AARCH64_INS_LDSMINAB,
        AARCH64_INS_LDSMINAH, AARCH64_INS_LDSMINAL, AARCH64_INS_LDSMINALB, AARCH64_INS_LDSMINALH,
        AARCH64_INS_LDSMINB, AARCH64_INS_LDSMINH, AARCH64_INS_LDSMINL, AARCH64_INS_LDSMINLB,
        AARCH64_INS_LDSMINLH, AARCH64_INS_LDUMAX, AARCH64_INS_LDUMAXA, AARCH64_INS_LDUMAXAB,
        AARCH64_INS_LDUMAXAH, AARCH64_INS_LDUMAXAL, AARCH64_INS_LDUMAXALB, AARCH64_INS_LDUMAXALH,
        AARCH64_INS_LDUMAXB, AARCH64_INS_LDUMAXH, AARCH64_INS_LDUMAXL, AARCH64_INS_LDUMAXLB,
        AARCH64_INS_LDUMAXLH, AARCH64_INS_LDUMIN, AARCH64_INS_LDUMINA, AARCH64_INS_LDUMINAB,
        AARCH64_INS_LDUMINAH, AARCH64_INS_LDUMINAL, AARCH64_INS_LDUMINALB, AARCH64_INS_LDUMINALH,
        AARCH64_INS_LDUMINB, AARCH64_INS_LDUMINH, AARCH64_INS_LDUMINL, AARCH64_INS_LDUMINLB,
        AARCH64_INS_LDUMINLH, AARCH64_INS_SWP, AARCH64_INS_SWPA, AARCH64_INS_SWPAB, AARCH64_INS_SWPAH,
        AARCH64_INS_SWPAL, AARCH64_INS_SWPALB, AARCH64_INS_SWPALH, AARCH64_INS_SWPB, AARCH64_INS_SWPH,
        AARCH64_INS_SWPL, AARCH64_INS_SWPLB, AARCH64_INS_SWPLH
    ].map(\.rawValue))

    /// Two destinations: operands 0 and 1.
    private static let pairLoads: Set<UInt32> = Set([
        AARCH64_INS_LDAXP, AARCH64_INS_LDNP, AARCH64_INS_LDP, AARCH64_INS_LDPSW, AARCH64_INS_LDXP
    ].map(\.rawValue))



    private func writeFloatResult(_ reg: PhysReg, _ value: AbstractValue,
                                  merging: AbstractValue, into registers: inout State) {
        guard reg.kind == .vector, [16, 32, 64].contains(reg.widthBits) else {
            write(reg, value, into: &registers)
            return
        }
        if case .immediate(let raw) = value {
            let mask: UInt64 = reg.widthBits == 64 ? .max : (UInt64(1) << reg.widthBits) - 1
            write(reg, .immediate(raw & mask), into: &registers)
            return
        }
        var scalar = Self.floatOperand(value, bits: reg.widthBits)
        if case .unary(.floatResult(let width, _), let inner) = scalar, width == reg.widthBits { scalar = inner }
        guard scalar != .unknown else { write(reg, .unknown, into: &registers); return }
        let zero = Self.zeroAbove(merging, bits: reg.widthBits)
        write(reg, .unary(.floatResult(bits: reg.widthBits, upperZero: zero), scalar), into: &registers)
    }

    /// A proof about the low 64-bit physical word, not a numeric FP range.
    /// If NEP merges unknown upper bits, a narrow result does not define them.
    private static func zeroAbove(_ value: AbstractValue, bits: Int, depth: Int = 0) -> Bool {
        guard depth < 8, [16, 32, 64].contains(bits) else { return false }
        if bits == 64 { return true }
        let mask = (UInt64(1) << bits) - 1
        switch value {
        case .unary(.floatResult(let width, let zero), _): return [16, 32, 64].contains(width) && zero && width <= bits
        case .unary(.floatFromBits(let width), let integer):
            return [16, 32, 64].contains(width) && (width <= bits || fitsLowMask(integer, mask: mask))
        case .unary(.bitPattern(let width), _): return [16, 32, 64].contains(width) && width <= bits
        case .loadedBits(_, let bytes): return [2, 4].contains(bytes) && bytes * 8 <= bits
        case .aggregate(let lanes): return lanes.first.map { zeroAbove($0, bits: bits, depth: depth + 1) } ?? false
        case .select(_, let yes, let no):
            return zeroAbove(yes, bits: bits, depth: depth + 1) && zeroAbove(no, bits: bits, depth: depth + 1)
        default: return fitsLowMask(value, mask: mask)
        }
    }

    /// Loads clear the rest of the destination register, even when the stored
    /// scalar had unknown upper register bits before it reached memory.
    private static func reloadedFloat(_ value: AbstractValue, bits: Int?) -> AbstractValue {
        guard let bits else { return value }
        switch value {
        case .unary(.floatResult(let width, _), let scalar) where bits == width:
            return .unary(.floatResult(bits: width, upperZero: true), scalar)
        case .select(let condition, let yes, let no):
            return .select(condition: condition, whenTrue: reloadedFloat(yes, bits: bits), whenFalse: reloadedFloat(no, bits: bits))
        default: return value
        }
    }

    /// A computed FP value reaching a GPR through a memory copy is its raw
    /// bits. Integer conversion nodes are already integer and stay untouched.
    private static func integerRegisterValue(_ value: AbstractValue, bits: Int) -> AbstractValue {
        switch value {
        case .unary(.floatResult(let width, _), _), .unary(.floatFromBits(let width), _):
            guard [16, 32, 64].contains(width) else { return .unknown }
            let read = min(width, bits)
            let raw = bitPattern(of: value, bits: width)
            return read < width ? .binary(.bitAnd, raw, .immediate((UInt64(1) << read) - 1)) : raw
        case .select(let condition, let yes, let no):
            return .select(condition: condition, whenTrue: integerRegisterValue(yes, bits: bits), whenFalse: integerRegisterValue(no, bits: bits))
        default: return value
        }
    }

    private func write(_ reg: PhysReg, _ incoming: AbstractValue, into registers: inout State) {
        guard reg.kind != .zero else { return }   // writes to xzr are discarded
        let value = reg.kind == .gpr ? Self.integerRegisterValue(incoming, bits: reg.widthBits) : incoming
        // A `z` register's low 128 bits are the `v` register of its number,
        // and SVE and SME tuples and tiles overlap several: no vector value
        // survives a write to a register the tracer does not model.
        if reg.kind == .other {
            for number in 0..<32 {
                registers[Location(PhysReg(kind: .vector, number: number, widthBits: 128))] = .unknown
            }
        }
        if Probe.isActive, let log = TracerWriteLog.current { log.keys.insert(reg.key) }
        // A truncated copy (`mov w9, w22`) or a floating register cannot hold
        // an async context or continuation pointer, though its key aliases xN.
        switch value {
        case .asyncContext, .asyncCalleeContext, .asyncResumeParent:
            guard reg.kind == .gpr, reg.widthBits == 64 else {
                registers[Location(reg)] = .unknown
                return
            }
        default:
            break
        }
        // Every 32-bit write zero-extends, including symbolic arithmetic whose
        // result can overflow the word. Constants alone missed `mov w0, w0`
        // and `add w0, w0, #1` with an incoming UInt64 argument.
        if reg.kind == .gpr, reg.widthBits == 32 {
            registers[Location(reg)] = narrowed(value, bits: 32)
            return
        }
        registers[Location(reg)] = value
    }

    private func bitwiseComplement(_ value: AbstractValue) -> AbstractValue {
        if case .immediate(let bits) = value { return .immediate(~bits) }
        if case .unary(.bitwiseNot, let inner) = value { return inner }
        guard value != .unknown, Self.expressionDepth(value) < 8 else { return .unknown }
        return .unary(.bitwiseNot, value)
    }

    private func narrowed(_ value: AbstractValue, bits: Int) -> AbstractValue {
        if bits == 64 { return value }
        let mask: UInt64 = bits == 64 ? .max : (1 << bits) - 1
        if case .binary(let op, _, _) = value, op.isComparison { return value }
        let lowBitsSource: AbstractValue
        if case .binary(.bitAnd, let inner, .immediate(let existing)) = value {
            if existing & mask == existing { return value }
            lowBitsSource = existing & mask == mask ? inner : value
        } else {
            lowBitsSource = value
        }
        // The canonical LSL/ASR pair only supplies new bits above the
        // load width. A narrower view discards those replicated sign bits.
        if case .binary(.arithmeticShiftRight,
                        .binary(.shiftLeft, let input, .immediate(let left)), .immediate(let right)) = lowBitsSource,
           left == right, right > 0, right < 64, bits <= 64 - Int(right) {
            return narrowed(input, bits: bits)
        }
        // `fmov w0, s1` writes a Float's 32 bits, which already fit the word.
        if case .unary(.bitPattern(let width), _) = value, width <= bits { return value }
        return expression(.bitAnd, value, .immediate(mask))
    }

    /// An ordinary call preserves only the low 64 bits of v8-v15. A whole
    /// vector is tracked as two lanes, so keeping it unchanged invents the
    /// upper lane after a call (`movi v8.2d, #0; bl ...; str q8, [sp]`).
    /// Keep the low lane, including scalar values already tracked on their
    /// own, and forget the high lane. A CFG join may select whole vectors.
    /// A scalar in a vector register is the whole register with its high
    /// lane zero (`fmov d8, x9` clears it), so it keeps only its low lane
    /// too, as a one-lane aggregate: read narrower it is still the scalar,
    /// read whole the high lane is unknown. Kept bare, `fmov d8, x9; bl
    /// helper; str q8, [x19]` rendered `mem128[arg0] = 7`, a zero high lane
    /// the helper had set to 19.
    static func callPreservedVectorValue(_ value: AbstractValue) -> AbstractValue {
        switch value {
        case .unknown:
            return .unknown
        case .aggregate(let lanes):
            guard let low = lanes.first else { return .unknown }
            // A scalar a call already cut to its low lane stays one: a
            // second call (`fmov s8, s0; bl a; bl b; str s8, …`) has nothing
            // more to forget.
            return lanes.count == 1 ? value : .aggregate([low, .unknown])
        case .select(let condition, let whenTrue, let whenFalse):
            return .select(condition: condition,
                           whenTrue: callPreservedVectorValue(whenTrue),
                           whenFalse: callPreservedVectorValue(whenFalse))
        default:
            return .aggregate([value])
        }
    }

    /// Expand a decoded Advanced SIMD MOVI into its eight-byte words. An
    /// immediate of zero is not always zero: `movi v0.4s, #0, msl #8`
    /// puts 0xff in every 32-bit element. The arrangement is therefore part
    /// of the operation, alongside the immediate and its LSL/MSL modifier.
    static func moviValue(_ detail: StructuredInsn) -> AbstractValue? {
        guard detail.id == AARCH64_INS_MOVI, detail.operands.count == 2,
              let dest = detail.operands[0].operand.register, dest.kind == .vector,
              dest.widthBits == 64 || dest.widthBits == 128,
              detail.operands.allSatisfy({ $0.vectorIndex == nil && $0.extender == AARCH64_EXT_INVALID }),
              let immediate = detail.operands[1].operand.immediateValue else { return nil }
        let shift = detail.operands[1].shift
        let elementBits: Int, totalBits: Int
        switch detail.operands[0].vectorArrangement {
        case AARCH64LAYOUT_VL_8B: (elementBits, totalBits) = (8, 64)
        case AARCH64LAYOUT_VL_16B: (elementBits, totalBits) = (8, 128)
        case AARCH64LAYOUT_VL_4H: (elementBits, totalBits) = (16, 64)
        case AARCH64LAYOUT_VL_8H: (elementBits, totalBits) = (16, 128)
        case AARCH64LAYOUT_VL_2S: (elementBits, totalBits) = (32, 64)
        case AARCH64LAYOUT_VL_4S: (elementBits, totalBits) = (32, 128)
        case AARCH64LAYOUT_VL_D, AARCH64LAYOUT_VL_1D: (elementBits, totalBits) = (64, 64)
        case AARCH64LAYOUT_VL_2D: (elementBits, totalBits) = (64, 128)
        default:
            // Existing synthetic zero instructions lack layout metadata.
            // Only an unmodified zero has the same bits for every layout.
            guard detail.operands[0].vectorArrangement == AARCH64LAYOUT_INVALID,
                  immediate == 0, shift.type == AARCH64_SFT_INVALID, shift.amount == 0 else { return nil }
            return dest.widthBits == 128 ? .aggregate([.immediate(0), .immediate(0)]) : .immediate(0)
        }
        guard totalBits <= dest.widthBits else { return nil }
        let element: UInt64
        if elementBits == 64 {
            // Capstone already expands the encoded eight-bit byte mask.
            guard shift.type == AARCH64_SFT_INVALID, shift.amount == 0 else { return nil }
            element = UInt64(bitPattern: immediate)
            guard (0..<8).allSatisfy({
                let byte = (element >> UInt64($0 * 8)) & 0xff
                return byte == 0 || byte == 0xff
            }) else { return nil }
        } else {
            guard (0...255).contains(immediate) else { return nil }
            switch shift.type {
            case AARCH64_SFT_INVALID:
                guard shift.amount == 0 else { return nil }
                element = UInt64(immediate)
            case AARCH64_SFT_LSL:
                guard shift.amount % 8 == 0, shift.amount < UInt32(elementBits) else { return nil }
                element = UInt64(immediate) << UInt64(shift.amount)
            case AARCH64_SFT_MSL:
                guard elementBits == 32, shift.amount == 8 || shift.amount == 16 else { return nil }
                element = (UInt64(immediate) << UInt64(shift.amount)) | ((1 << UInt64(shift.amount)) - 1)
            default: return nil
            }
        }
        var word: UInt64 = 0
        for offset in stride(from: 0, to: 64, by: elementBits) { word |= element << UInt64(offset) }
        return totalBits == 128 ? .aggregate([.immediate(word), .immediate(word)]) : .immediate(word)
    }

    /// Keep partial FP facts through a same-width scalar register copy.
    /// Every arm must fit in the copied word; full-width/truncating copies
    /// retain the ordinary FMOV projection and zero-extension rules.
    static func partialFloatingCopy(_ value: AbstractValue, bits: Int) -> AbstractValue? {
        guard bits == 32 || bits == 64 else { return nil }
        func scalar(_ value: AbstractValue, depth: Int) -> (value: AbstractValue, partial: Bool)? {
            guard depth < 8 else { return nil }
            switch value {
            case .unary(.floatResult(let width, let zero), _):
                guard [16, 32, 64].contains(width), width <= bits else { return nil }
                return (value, width < bits && !zero)
            case .aggregate(let lanes) where lanes.count == 1:
                return scalar(lanes[0], depth: depth + 1)
            case .select(let condition, let yes, let no):
                guard let yes = scalar(yes, depth: depth + 1), let no = scalar(no, depth: depth + 1) else { return nil }
                return (.select(condition: condition, whenTrue: yes.value, whenFalse: no.value), yes.partial || no.partial)
            default: return nil
            }
        }
        guard let copied = scalar(value, depth: 0), copied.partial else { return nil }
        return copied.value
    }

    /// What a scalar view of a vector register holds: `d0` is the low 64 bits
    /// of v0, `s0` the low 32. An `.aggregate` is the whole register as its
    /// eight-byte lanes, so `movi v0.2d, #0; str d0, [sp]` stores lane 0 alone;
    /// stored whole, `printf("%f|%d", 0.0, 1)` rendered the double as `(0, 0)`.
    /// A view narrower than a lane keeps a constant lane's low bits and
    /// declines anything else. Project through a select of packed values as
    /// well: a scalar is a select of lanes, never a select of whole tuples.
    /// Other scalar values pass through as they were.
    static func scalarView(_ value: AbstractValue, bits: Int, interpretResult: Bool = true) -> AbstractValue {
        // Upstream's one-lane wrapper denotes a preserved scalar, not a
        // packed raw word. Retain its precision until an actual view is read.
        if case .aggregate(let lanes) = value, lanes.count == 1 {
            let scalar = scalarView(lanes[0], bits: bits == 128 ? 64 : bits, interpretResult: interpretResult)
            return bits == 128 ? .aggregate([bitPattern(of: scalar, bits: 64)]) : scalar
        }
        // Packed lanes are raw words, including those produced by DUP from
        // an integer argument. Reading d0 gives those bits an FP meaning.
        if bits < 128, let lane = packedLane(of: value, index: 0, bits: bits) {
            return float(fromBits: lane, bits: bits)
        }
        if interpretResult {
            switch value {
            case .unary(.floatResult(let width, let zero), _):
                guard [16, 32, 64].contains(width) else { return .unknown }
                if bits == 128 {
                    let low = width == 64 || zero ? bitPattern(of: value, bits: width) : .unknown
                    return .aggregate([low, .unknown])
                }
                return floatOperand(value, bits: bits)
            case .unary(.floatFromBits, _), .unary(.bitPattern, _): return floatOperand(value, bits: bits)
            case .select(let condition, let yes, let no):
                let yes = scalarView(yes, bits: bits)
                let no = scalarView(no, bits: bits)
                guard yes != .unknown, no != .unknown else { return .unknown }
                return .select(condition: condition, whenTrue: yes, whenFalse: no)
            default: break
            }
        }
        return value
    }

    /// Nil means no packed value was found, so the existing scalar meaning
    /// stays intact. An opaque arm mixed with packed lanes is unknown: its
    /// value cannot safely stand in for one eight-byte lane.
    private static func packedLane(of value: AbstractValue, index: Int, bits: Int) -> AbstractValue? {
        switch value {
        case .aggregate(let lanes):
            guard lanes.indices.contains(index) else { return .unknown }
            let lane = lanes[index]
            if bits == 64 { return lane }
            if case .unary(.bitPattern(let width), _) = lane, [16, 32, 64].contains(bits) {
                return width <= bits ? lane : .binary(.bitAnd, lane, .immediate((UInt64(1) << bits) - 1))
            }
            // A scalar kept across a call (`callPreservedVectorValue`): its
            // narrower view is the scalar, as it was before the call.
            if lanes.count == 1 { return lane }
            guard (1..<64).contains(bits), case .immediate(let word) = lane else { return .unknown }
            return .immediate(word & ((1 << UInt64(bits)) - 1))
        case .select(let condition, let whenTrue, let whenFalse):
            let yes = packedLane(of: whenTrue, index: index, bits: bits)
            let no = packedLane(of: whenFalse, index: index, bits: bits)
            guard yes != nil || no != nil else { return nil }
            guard let yes, let no else { return .unknown }
            if case .immediate(let taken) = condition { return taken != 0 ? yes : no }
            if yes == no { return yes }
            guard condition != .unknown, yes != .unknown, no != .unknown else { return .unknown }
            return .select(condition: condition, whenTrue: yes, whenFalse: no)
        default:
            return nil
        }
    }

    /// An InstructionSemantics term over this state, folded by the same
    /// helpers the transfer cases use.
    private func evaluate(_ term: SemanticTerm, _ detail: StructuredInsn, in registers: State) -> AbstractValue {
        switch term {
        case .operand(let index):
            return index < detail.operands.count ? source(detail.operands[index], in: registers) : .unknown
        case .register(let index):
            guard index < detail.operands.count, let register = detail.operands[index].operand.register else { return .unknown }
            return source(StructuredOperandInfo(operand: .register(register),
                shift: (AARCH64_SFT_INVALID, 0), extender: AARCH64_EXT_INVALID), in: registers)
        case .constant(let value):
            return .immediate(value)
        case .binary(let op, let lhs, let rhs):
            return expression(op, evaluate(lhs, detail, in: registers), evaluate(rhs, detail, in: registers))
        case .complement(let inner):
            return bitwiseComplement(evaluate(inner, detail, in: registers))
        case .signExtend(let inner, let bits):
            return signExtended(evaluate(inner, detail, in: registers), bits: bits)
        case .zeroExtend(let inner, let bits):
            return narrowed(evaluate(inner, detail, in: registers), bits: bits)
        }
    }

    private func signExtended(_ value: AbstractValue, bits: Int) -> AbstractValue {
        let shift = UInt64(64 - bits)
        return expression(.arithmeticShiftRight,
                          expression(.shiftLeft, value, .immediate(shift)), .immediate(shift))
    }

    /// Build or fold a symbolic expression. A small depth cap prevents long
    /// compiler-generated chains (and especially loop-carried values) from
    /// ballooning while retaining the short expressions source code uses for
    /// ivar arithmetic and return values.
    private func expression(
        _ op: AbstractBinaryOperator,
        _ lhs: AbstractValue,
        _ rhs: AbstractValue
    ) -> AbstractValue {
        // A frame address less an unknown size stays a frame address below
        // it: `sub x9, sp, x12; mov sp, x9` allocates x12 bytes whatever x12
        // is, and the allocation (`allocationBase`, `.frameDynamic`) bounds
        // what the buffer reaches. Folded to unknown, it escaped the whole
        // frame, and every spilled value with it.
        if op == .subtract, rhs == .unknown, Self.containsFrame(lhs) { return .binary(.subtract, lhs, .unknown) }
        guard lhs != .unknown, rhs != .unknown else { return .unknown }
        if op == .bitAnd, case .immediate(let mask) = rhs {
            if mask == .max { return lhs }
            if case .binary(.bitAnd, let inner, .immediate(let previous)) = lhs {
                return expression(.bitAnd, inner, .immediate(previous & mask))
            }
            if Self.fitsLowMask(lhs, mask: mask) { return lhs }
        }
        if case .immediate(let left) = lhs, case .immediate(let right) = rhs {
            let folded: UInt64? = switch op {
            case .add: left &+ right
            case .subtract: left &- right
            case .multiply: left &* right
            // sdiv semantics on the bit patterns: Int.min / -1 wraps to Int.min
            // (and its remainder is 0), as the instruction does.
            case .divide:
                right != 0
                    ? UInt64(bitPattern: Int64(bitPattern: left).dividedReportingOverflow(by: Int64(bitPattern: right)).partialValue)
                    : nil
            case .remainder:
                right != 0
                    ? UInt64(bitPattern: Int64(bitPattern: left).remainderReportingOverflow(dividingBy: Int64(bitPattern: right)).partialValue)
                    : nil
            case .unsignedDivide: right != 0 ? left / right : nil
            case .unsignedRemainder: right != 0 ? left % right : nil
            case .bitAnd: left & right
            case .bitOr: left | right
            case .bitXor: left ^ right
            case .shiftLeft: right < 64 ? left &<< right : nil
            case .shiftRight: right < 64 ? left &>> right : nil
            case .arithmeticShiftRight:
                right < 64
                    ? UInt64(bitPattern: Int64(bitPattern: left) >> Int64(right))
                    : nil
            case .multiplyHigh:
                UInt64(bitPattern: Int64(bitPattern: left).multipliedFullWidth(by: Int64(bitPattern: right)).high)
            case .unsignedMultiplyHigh:
                left.multipliedFullWidth(by: right).high
            case .equal: left == right ? 1 : 0
            case .notEqual: left != right ? 1 : 0
            case .less: Int64(bitPattern: left) < Int64(bitPattern: right) ? 1 : 0
            case .lessEqual: Int64(bitPattern: left) <= Int64(bitPattern: right) ? 1 : 0
            case .greater: Int64(bitPattern: left) > Int64(bitPattern: right) ? 1 : 0
            case .greaterEqual: Int64(bitPattern: left) >= Int64(bitPattern: right) ? 1 : 0
            // Unsigned comparisons fold over the raw bit patterns (which are
            // already UInt64), so two constants collapse with the machine's own
            // unsigned semantics.
            case .unsignedLess: left < right ? 1 : 0
            case .unsignedLessEqual: left <= right ? 1 : 0
            case .unsignedGreater: left > right ? 1 : 0
            case .unsignedGreaterEqual: left >= right ? 1 : 0
            }
            return folded.map(AbstractValue.immediate) ?? .unknown
        }
        if case .immediate(0) = rhs {
            switch op {
            case .add, .subtract, .bitOr, .bitXor, .shiftLeft, .shiftRight,
                 .arithmeticShiftRight:
                return lhs
            case .multiply, .bitAnd, .multiplyHigh, .unsignedMultiplyHigh: return .immediate(0)
            case .divide, .remainder, .unsignedDivide, .unsignedRemainder:
                return .unknown // by zero — don't simplify
            case .equal, .notEqual, .less, .lessEqual, .greater, .greaterEqual,
                 .unsignedLess, .unsignedLessEqual, .unsignedGreater, .unsignedGreaterEqual:
                break // a comparison against 0 is meaningful; keep it symbolic
            }
        }
        // `a - (a / b) * b` is `a % b`, the shape the compiler lowers a remainder
        // to (sdiv, then mul + sub or msub). Fold it back to the modulo.
        if op == .subtract,
           case .binary(.multiply, let quotient, let divisor) = rhs,
           case .binary(let division, let numerator, let denominator) = quotient,
           division == .divide || division == .unsignedDivide,
           numerator == lhs, denominator == divisor {
            return .binary(division == .divide ? .remainder : .unsignedRemainder, lhs, divisor)
        }
        if let folded = MagicDivision.fold(op, lhs, rhs) {
            return folded
        }
        guard Self.expressionDepth(lhs) < 8, Self.expressionDepth(rhs) < 8 else { return .unknown }
        return .binary(op, lhs, rhs)
    }

    /// These are computed word values, not a source Bool atom whose incoming
    /// upper bits may be unspecified. Consumers can read the complete 0/1.
    static func isCompleteBooleanWord(_ value: AbstractValue) -> Bool {
        fitsLowMask(value, mask: 1)
    }

    /// A local range proof keeps width normalization idempotent without
    /// discarding masks on unconstrained arguments or arithmetic results.
    private static func fitsLowMask(_ value: AbstractValue, mask: UInt64) -> Bool {
        switch value {
        case .immediate(let bits): return bits & mask == bits
        case .binary(let op, _, _) where op.isComparison: return mask & 1 == 1
        case .binary(.bitAnd, _, .immediate(let inner)): return inner & mask == inner
        case .binary(let op, let lhs, let rhs) where op == .bitOr || op == .bitXor:
            return fitsLowMask(lhs, mask: mask) && fitsLowMask(rhs, mask: mask)
        case .select(_, let whenTrue, let whenFalse):
            return fitsLowMask(whenTrue, mask: mask) && fitsLowMask(whenFalse, mask: mask)
        default: return false
        }
    }

    /// Build a floating-point binary node. Unlike `expression`, it never folds
    /// constants or applies algebraic identities (`x + 0`, `x * 0`) — those hold
    /// for two's-complement integers but not for IEEE floats (`-0.0`, `NaN`,
    /// `Inf`), and an FP register never carries an `.immediate` anyway.
    private func floatBinary(
        _ op: AbstractBinaryOperator, _ lhs: AbstractValue, _ rhs: AbstractValue, bits: Int
    ) -> AbstractValue {
        let lhs = Self.floatOperand(lhs, bits: bits)
        let rhs = Self.floatOperand(rhs, bits: bits)
        guard lhs != .unknown, rhs != .unknown,
              Self.expressionDepth(lhs) < 8, Self.expressionDepth(rhs) < 8
        else { return .unknown }
        return .binary(op, lhs, rhs)
    }

    /// `operandBits` is the width of the float register the operand was read
    /// from, nil for an integer register.
    private func floatUnary(_ op: AbstractUnaryOperator, _ value: AbstractValue, operandBits: Int?) -> AbstractValue {
        let value = operandBits.map { Self.floatOperand(value, bits: $0) } ?? value
        guard value != .unknown, Self.expressionDepth(value) < 8 else { return .unknown }
        return .unary(op, value)
    }

    /// An immediate or deferred load read from a float register as an operand
    /// is an IEEE bit pattern of the operation's width (`mov x8,
    /// #0x4059000000000000; fmov d1, x8; fdiv d0, d0, d1` divides by 100.0).
    /// Marked, it renders as its decimal wherever the expression goes; bare,
    /// it read as an integer unless the expression beside it said float.
    static func floatOperand(_ value: AbstractValue, bits: Int) -> AbstractValue {
        guard [16, 32, 64].contains(bits) else { return .unknown }
        switch value {
        case .immediate, .loaded, .loadedBits: return .unary(.floatConstant(bits: bits), value)
        case .unary(.bitPattern(let width), let scalar):
            guard [16, 32, 64].contains(width) else { return .unknown }
            if width == bits { return scalar }
            let raw: AbstractValue = bits < width
                ? .binary(.bitAnd, value, .immediate((UInt64(1) << bits) - 1)) : value
            guard expressionDepth(raw) < 8 else { return .unknown }
            return .unary(.floatFromBits(bits: bits), raw)
        case .unary(.floatResult(let width, let zero), let scalar) where width != bits:
            guard [16, 32, 64].contains(width), bits < width || zero else { return .unknown }
            var raw = bitPattern(of: value, bits: width)
            if bits < width {
                raw = .binary(.bitAnd, raw, .immediate((UInt64(1) << bits) - 1))
            } else if case .unary(.floatFromBits(let source), _) = scalar, source == width {
                // bitPattern peels matching constructors. The resulting
                // raw expression still supplies only the original low bits.
                let mask = (UInt64(1) << width) - 1
                if !fitsLowMask(raw, mask: mask) {
                    raw = .binary(.bitAnd, raw, .immediate(mask))
                }
            }
            guard expressionDepth(raw) < 8 else { return .unknown }
            return .unary(.floatFromBits(bits: bits), raw)
        case .unary(.floatFromBits(let width), let integer) where bits != width:
            guard [16, 32, 64].contains(width) else { return .unknown }
            let mask = (UInt64(1) << min(width, bits)) - 1
            let raw = fitsLowMask(integer, mask: mask) ? integer
                : .binary(.bitAnd, integer, .immediate(mask))
            guard expressionDepth(raw) < 8 else { return .unknown }
            // Keep the interpretation around the whole raw selection. The
            // move helper may project its arms back to bare integer literals.
            return .unary(.floatFromBits(bits: bits), raw)
        case .select(let condition, let whenTrue, let whenFalse):
            // Each arm is a word of IEEE bits; the condition remains integer.
            guard expressionDepth(value) < 8 else { return .unknown }
            return .select(condition: condition,
                           whenTrue: floatOperand(whenTrue, bits: bits),
                           whenFalse: floatOperand(whenFalse, bits: bits))
        case .aggregate: return .unknown
        default: return value
        }
    }

    /// A float register's `bits` read as an integer: `a.bitPattern`. An
    /// immediate is the same bits either way, and the bits of
    /// `Double(bitPattern: i)` are i.
    static func bitPattern(of value: AbstractValue, bits: Int) -> AbstractValue {
        switch value {
        case .unknown, .immediate: return value
        case .unary(.floatResult(let width, _), .unary(.floatFromBits(let source), let integer))
            where width == bits && source == bits: return integer
        case .unary(.floatFromBits(let width), let integer) where width == bits: return integer
        case .select(let condition, let whenTrue, let whenFalse):
            // A projected vector lane may select raw bit patterns. Convert
            // each arm so known words stay words through a scalar FP spill.
            guard expressionDepth(value) < 8 else { return .unknown }
            return .select(condition: condition,
                           whenTrue: bitPattern(of: whenTrue, bits: bits),
                           whenFalse: bitPattern(of: whenFalse, bits: bits))
        default: return expressionDepth(value) < 8 ? .unary(.bitPattern(bits: bits), value) : .unknown
        }
    }

    /// A store's data operand as the word it writes. A vector register holds
    /// a general register's bits as the float they spell (`dup v0.2d, x0`,
    /// `fmov d0, x0`), which is how a float use reads them; memory has no
    /// register file, so the stored word is the integer again. Without this
    /// `dup v0.2d, x0; stp q0, q0, [x8]` filled an Int struct with
    /// `Double(bitPattern: arg0)`.
    private func storedSource(_ operand: StructuredOperandInfo, in registers: State) -> AbstractValue {
        let value = source(operand, in: registers)
        guard operand.operand.register?.kind == .vector else { return value }
        return Self.storedWords(value)
    }

    /// Whether a store of `bytes` from a register writes less than the
    /// register holds: a general register stored narrower than a word. A
    /// vector register's store is its own width (`str s0` is the Float).
    static func storeKeepsOnlyLowBytes(bytes: Int, isGeneralRegister: Bool) -> Bool {
        isGeneralRegister && bytes < 8
    }

    static func storedWords(_ value: AbstractValue) -> AbstractValue {
        switch value {
        case .unary(.floatFromBits, let integer): return integer
        case .aggregate(let lanes): return .aggregate(lanes.map(storedWords))
        default: return value
        }
    }

    /// An integer register's low `bits` read as a float of that width:
    /// `Double(bitPattern: i)`. An immediate is the float constant it spells,
    /// and the float of `a.bitPattern` is a. A word's zero-extension mask is
    /// dropped, since only its low 32 bits are read.
    static func float(fromBits value: AbstractValue, bits: Int) -> AbstractValue {
        switch value {
        case .unknown, .immediate: return value
        case .unary(.bitPattern(let width), let float) where width == bits: return float
        case .select(let condition, let whenTrue, let whenFalse):
            guard expressionDepth(value) < 8 else { return .unknown }
            return .select(condition: condition,
                           whenTrue: float(fromBits: whenTrue, bits: bits),
                           whenFalse: float(fromBits: whenFalse, bits: bits))
        case .binary(.bitAnd, let integer, .immediate(0xffff_ffff)) where bits == 32:
            return float(fromBits: integer, bits: bits)
        default: return expressionDepth(value) < 8 ? .unary(.floatFromBits(bits: bits), value) : .unknown
        }
    }

    /// The tracked flags value from the most recent modelled compare, keyed so it
    /// flows through the register map and the block meet like any other state.
    private static let flagsKey = Location.flags
    private static let flagsWidthKey = Location.flagsWidth

    private static let flagCodes: [AArch64CC_CondCode] = [
        AArch64CC_EQ, AArch64CC_NE, AArch64CC_HS, AArch64CC_LO,
        AArch64CC_MI, AArch64CC_PL, AArch64CC_VS, AArch64CC_VC,
        AArch64CC_HI, AArch64CC_LS, AArch64CC_GE, AArch64CC_LT,
        AArch64CC_GT, AArch64CC_LE,
    ]

    /// Flags from two constant operands, kept unfolded so their NZCV can be
    /// computed exactly; nil when either operand is not a constant.
    private func constantFlags(_ op: AbstractBinaryOperator, _ lhs: AbstractValue, _ rhs: AbstractValue) -> AbstractValue? {
        guard case .immediate = lhs, case .immediate = rhs else { return nil }
        return .binary(op, lhs, rhs)
    }

    /// The flags of a `tst` or `ands`: constants unfolded, like a compare's,
    /// and any other value under an all-ones mask, which `expression` never
    /// leaves in place. A test must not read as what it folded to:
    /// `sub x8, x0, x1; mov x9, #-1; tst x8, x9` tests the difference, whose
    /// `.subtract` bare would read as `cmp x0, x1`, with a carry and an
    /// overflow the test clears.
    private func testFlags(_ lhs: AbstractValue, _ rhs: AbstractValue, value: AbstractValue) -> AbstractValue {
        if let constants = constantFlags(.bitAnd, lhs, rhs) { return constants }
        // Even an unknown result has test identity and known-clear C/V.
        return .binary(.bitAnd, value, .immediate(.max))
    }

    /// NZCV of `lhs op rhs` at `width` bits, for constant operands of a
    /// compare (`subtract`), a compare-negative or flag-setting add (`add`),
    /// or a test (`bitAnd`). The carry of an add is its unsigned carry-out
    /// and of a subtract its absence of borrow; a test clears C and V. A
    /// comparison read off the folded value got these wrong: `cmn w8, w9` of
    /// 0 and 0 leaves C clear, so `hs` is false.
    static func constantNZCV(_ flags: AbstractValue, width: Int) -> UInt64? {
        guard case .binary(let op, .immediate(let rawA), .immediate(let rawB)) = flags else { return nil }
        let mask: UInt64 = width == 32 ? 0xffff_ffff : .max
        let sign: UInt64 = width == 32 ? 0x8000_0000 : 0x8000_0000_0000_0000
        let a = rawA & mask, b = rawB & mask
        let result: UInt64, carry: Bool, overflow: Bool
        switch op {
        case .subtract:
            result = (a &- b) & mask
            carry = a >= b
            overflow = (a & sign) != (b & sign) && (result & sign) != (a & sign)
        case .add:
            result = (a &+ b) & mask
            carry = width == 32 ? (a + b) > mask : a.addingReportingOverflow(b).overflow
            overflow = (a & sign) == (b & sign) && (result & sign) != (a & sign)
        case .bitAnd:
            result = a & b
            carry = false
            overflow = false
        default:
            return nil
        }
        return (result & sign != 0 ? 8 : 0) | (result == 0 ? 4 : 0) | (carry ? 2 : 0) | (overflow ? 1 : 0)
    }

    private static func literalFlagCondition(_ flags: UInt64, code: AArch64CC_CondCode) -> Bool {
        let n = flags & 8 != 0, z = flags & 4 != 0, c = flags & 2 != 0, v = flags & 1 != 0
        switch code {
        case AArch64CC_EQ: return z
        case AArch64CC_NE: return !z
        case AArch64CC_HS: return c
        case AArch64CC_LO: return !c
        case AArch64CC_MI: return n
        case AArch64CC_PL: return !n
        case AArch64CC_VS: return v
        case AArch64CC_VC: return !v
        case AArch64CC_HI: return c && !z
        case AArch64CC_LS: return !c || z
        case AArch64CC_GE: return n == v
        case AArch64CC_LT: return n != v
        case AArch64CC_GT: return !z && n == v
        case AArch64CC_LE: return z || n != v
        default: return false
        }
    }

    func flagCondition(_ flags: AbstractValue, code: AArch64CC_CondCode, width: AbstractValue?, requireComplete: Bool = false, selectDepth: Int = 0) -> AbstractValue? {
        // Both always conditions hold independently of the tracked NZCV.
        // Literal flags previously reached the default-false case first.
        if code == AArch64CC_AL || code == AArch64CC_NV { return .immediate(1) }
        // CFG merges retain a selected producer, not a selected arithmetic
        // result to compare with zero. Bound this query independently of the
        // existing retained-state graph, whose switch selects may be deeper.
        guard selectDepth <= 8 else { return nil }
        if case .aggregate(let conditions) = flags,
           let index = Self.flagCodes.firstIndex(of: code), index < conditions.count {
            return conditions[index]
        }
        if case .select(let condition, let taken, let fall) = flags {
            let takenWidth: AbstractValue?, fallWidth: AbstractValue?
            if case .select(let widthCondition, let first, let second)? = width {
                guard widthCondition == condition else { return nil }
                takenWidth = first; fallWidth = second
            } else {
                guard width == .immediate(32) || width == .immediate(64) else { return nil }
                takenWidth = width; fallWidth = width
            }
            if case .immediate(let selected) = condition {
                return flagCondition(selected != 0 ? taken : fall, code: code,
                                     width: selected != 0 ? takenWidth : fallWidth,
                                     requireComplete: requireComplete, selectDepth: selectDepth + 1)
            }
            guard let yes = flagCondition(taken, code: code, width: takenWidth,
                                          requireComplete: requireComplete, selectDepth: selectDepth + 1),
                  let no = flagCondition(fall, code: code, width: fallWidth,
                                         requireComplete: requireComplete, selectDepth: selectDepth + 1)
            else { return nil }
            return selectedFlagCondition(condition, whenTrue: yes, whenFalse: no, requireComplete: requireComplete)
        }
        // A common flags payload can survive while only its width is selected.
        if case .select(let condition, let takenWidth, let fallWidth)? = width {
            if case .immediate(let selected) = condition {
                return flagCondition(flags, code: code, width: selected != 0 ? takenWidth : fallWidth,
                                     requireComplete: requireComplete, selectDepth: selectDepth + 1)
            }
            guard let yes = flagCondition(flags, code: code, width: takenWidth,
                                          requireComplete: requireComplete, selectDepth: selectDepth + 1),
                  let no = flagCondition(flags, code: code, width: fallWidth,
                                         requireComplete: requireComplete, selectDepth: selectDepth + 1)
            else { return nil }
            return selectedFlagCondition(condition, whenTrue: yes, whenFalse: no, requireComplete: requireComplete)
        }
        // An unpaired or missing width must not silently become 64 bits.
        guard width == .immediate(32) || width == .immediate(64) else { return nil }
        if let nzcv = Self.constantNZCV(flags, width: width == .immediate(32) ? 32 : 64) {
            return .immediate(Self.literalFlagCondition(nzcv, code: code) ? 1 : 0)
        }
        if case .binary(.bitAnd, let tested, .immediate(.max)) = flags {
            let condition = testCondition(tested, code: code, width: width == .immediate(32) ? 32 : 64)
            if requireComplete && condition == .unknown { return nil }
            return condition
        }
        if case .binary(.add, let lhs, let rhs) = flags {
            return additionCondition(lhs, rhs, code: code, width: width == .immediate(32) ? 32 : 64)
        }
        if case .binary(.subtract, let lhs, let rhs) = flags {
            // Constants fold exactly, at the compare's width and with its
            // overflow: `cmp w8, w9` of 0xffffffff and 1 is negative, so
            // `pl` is false, though the 64-bit difference is positive.
            var constants = false
            if case .immediate = lhs, case .immediate = rhs { constants = true }
            // A 32-bit compare reads words. A signed order compares their
            // sign-extended values: a w register reads as its zero-extended
            // bits, and `cmp w9, w8; b.lt` with w8 = -100000 read `… <
            // 0xfffe7960`, the branch inverted for every non-negative w9.
            // Every other code compares them cut to the word: `source` leaves
            // a shifted or extended operand wider, and `cmp w0, w1, lsl #4;
            // cset eq` of 0 and 0x10000000 read `0 == 0x100000000`. MI and PL
            // are the difference's sign, which is not `a < b` when it overflows.
            let wordCompare = width == .immediate(32) && Self.comparisonOperator(code) != nil
            if requireComplete || constants || wordCompare
                || code == AArch64CC_MI || code == AArch64CC_PL {
                return subtractionCondition(lhs, rhs, code: code, width: width == .immediate(32) ? 32 : 64)
            }
            // Through `expression` so a comparison of two known constants folds to
            // its 0/1 result (`(0 != 0)` → 0) instead of printing the trivial compare.
            guard let op = Self.comparisonOperator(code) else { return nil }
            return expression(op, lhs, rhs)
        }
        return nil
    }

    private func selectedFlagCondition(_ condition: AbstractValue, whenTrue: AbstractValue, whenFalse: AbstractValue, requireComplete: Bool) -> AbstractValue? {
        // An ordinary branch may keep known alternatives under an unknown
        // Boolean. A conditional compare requires its incoming condition.
        if requireComplete && (whenTrue == .unknown || whenFalse == .unknown) { return nil }
        if whenTrue == whenFalse { return whenTrue }
        guard Self.expressionDepth(condition) < 8,
              Self.expressionDepth(whenTrue) < 8, Self.expressionDepth(whenFalse) < 8
        else { return nil }
        return .select(condition: condition, whenTrue: whenTrue, whenFalse: whenFalse)
    }

    /// A test's condition. `tst` and `ands` set N and Z from the result and
    /// clear C and V, so every code is exact: the carry and overflow codes
    /// are constants, and a signed order compares the result with 0. A
    /// 32-bit result is a word whose sign is bit 31. Read zero-extended,
    /// `tst w1, w0; b.ge` was `(w1 & w0) >= 0`, which always holds.
    /// One operand of a 32-bit test is a W read, so the result fits the word.
    private func testCondition(_ tested: AbstractValue, code: AArch64CC_CondCode, width: Int) -> AbstractValue? {
        let signed = width == 32 ? Self.signExtended32(tested) { expression($0, $1, $2) } : tested
        switch code {
        case AArch64CC_EQ: return expression(.equal, tested, .immediate(0))
        case AArch64CC_NE: return expression(.notEqual, tested, .immediate(0))
        case AArch64CC_HS, AArch64CC_VS, AArch64CC_HI: return .immediate(0)
        case AArch64CC_LO, AArch64CC_VC, AArch64CC_LS: return .immediate(1)
        case AArch64CC_MI, AArch64CC_LT: return expression(.less, signed, .immediate(0))
        case AArch64CC_PL, AArch64CC_GE: return expression(.greaterEqual, signed, .immediate(0))
        case AArch64CC_GT: return expression(.greater, signed, .immediate(0))
        case AArch64CC_LE: return expression(.lessEqual, signed, .immediate(0))
        default: return nil
        }
    }

    private func additionCondition(_ lhs: AbstractValue, _ rhs: AbstractValue, code: AArch64CC_CondCode, width: Int) -> AbstractValue {
        // N xor V is the sign of the mathematical sum, not its wrapped result.
        // A constant RHS permits the simpler equivalent signed threshold.
        if [AArch64CC_EQ, AArch64CC_NE, AArch64CC_LT, AArch64CC_GE, AArch64CC_GT, AArch64CC_LE].contains(code),
           case .immediate(let bits) = rhs {
            let c = width == 32 ? Int64(Int32(truncatingIfNeeded: bits)) : Int64(bitPattern: bits)
            let minimum = width == 32 ? Int64(Int32.min) : Int64.min
            if c == minimum, code != AArch64CC_EQ, code != AArch64CC_NE {
                return .immediate(code == AArch64CC_LT || code == AArch64CC_LE ? 1 : 0)
            }
            if let op = Self.comparisonOperator(code) {
                let negated = UInt64(0) &- UInt64(bitPattern: c)
                let threshold = width == 32 ? UInt64(bitPattern: Int64(Int32(truncatingIfNeeded: negated))) : negated
                return expression(op, width == 32 ? signExtended(lhs, bits: 32) : lhs,
                                  .immediate(threshold))
            }
        }
        let a = narrowed(lhs, bits: width), b = narrowed(rhs, bits: width)
        let result = narrowed(expression(.add, a, b), bits: width)
        let signMask = UInt64(1) << (width - 1)
        func sign(_ value: AbstractValue) -> AbstractValue {
            expression(.notEqual, expression(.bitAnd, value, .immediate(signMask)), .immediate(0))
        }
        func not(_ value: AbstractValue) -> AbstractValue { expression(.bitXor, value, .immediate(1)) }
        let n = sign(result), z = expression(.equal, result, .immediate(0))
        let carry = expression(.unsignedLess, result, a)
        let overflow = expression(.bitAnd, expression(.equal, sign(a), sign(b)), expression(.notEqual, n, sign(a)))
        let lt = expression(.bitXor, n, overflow)
        switch code {
        case AArch64CC_EQ: return z
        case AArch64CC_NE: return not(z)
        case AArch64CC_HS: return carry
        case AArch64CC_LO: return not(carry)
        case AArch64CC_MI: return n
        case AArch64CC_PL: return not(n)
        case AArch64CC_VS: return overflow
        case AArch64CC_VC: return not(overflow)
        case AArch64CC_HI: return expression(.bitAnd, carry, not(z))
        case AArch64CC_LS: return expression(.bitOr, not(carry), z)
        case AArch64CC_GE: return not(lt)
        case AArch64CC_LT: return lt
        case AArch64CC_GT: return expression(.bitAnd, not(z), not(lt))
        case AArch64CC_LE: return expression(.bitOr, z, lt)
        default: return .unknown
        }
    }

    /// A 32-bit value's low half sign-extended, `(v << 32) >>ˢ 32`, through
    /// `build`. A value masked below bit 31 (`v & 0xff`), a small constant,
    /// or a choice between such values has a clear sign bit and is its own
    /// extension.
    static func signExtended32(
        _ value: AbstractValue, _ build: (AbstractBinaryOperator, AbstractValue, AbstractValue) -> AbstractValue
    ) -> AbstractValue {
        func signBitClear(_ value: AbstractValue) -> Bool {
            switch value {
            case .binary(.bitAnd, _, .immediate(let mask)), .immediate(let mask): mask <= 0x7fff_ffff
            case .select(_, let whenTrue, let whenFalse): signBitClear(whenTrue) && signBitClear(whenFalse)
            default: false
            }
        }
        if signBitClear(value) { return value }
        return build(.arithmeticShiftRight, build(.shiftLeft, value, .immediate(32)), .immediate(32))
    }

    private func subtractionCondition(_ lhs: AbstractValue, _ rhs: AbstractValue, code: AArch64CC_CondCode, width: Int) -> AbstractValue {
        func unsigned(_ value: AbstractValue) -> AbstractValue {
            width == 32 ? expression(.bitAnd, value, .immediate(0xffff_ffff)) : value
        }
        func signed(_ value: AbstractValue) -> AbstractValue {
            width == 32 ? Self.signExtended32(value) { expression($0, $1, $2) } : value
        }
        let a = unsigned(lhs), b = unsigned(rhs)
        if code == AArch64CC_MI || code == AArch64CC_PL {
            let n = expression(.less, signed(expression(.subtract, lhs, rhs)), .immediate(0))
            return code == AArch64CC_MI ? n : expression(.bitXor, n, .immediate(1))
        }
        if code == AArch64CC_VS || code == AArch64CC_VC {
            let leftSign = expression(.less, signed(lhs), .immediate(0))
            let rightSign = expression(.less, signed(rhs), .immediate(0))
            let resultSign = expression(.less, signed(expression(.subtract, lhs, rhs)), .immediate(0))
            let v = expression(.bitAnd, expression(.notEqual, leftSign, rightSign), expression(.notEqual, resultSign, leftSign))
            return code == AArch64CC_VS ? v : expression(.bitXor, v, .immediate(1))
        }
        guard let op = Self.comparisonOperator(code) else { return .unknown }
        return expression(op, op.isUnsignedComparison || op == .equal || op == .notEqual ? a : signed(lhs),
                          op.isUnsignedComparison || op == .equal || op == .notEqual ? b : signed(rhs))
    }

    /// Explicit NZCV writers, including decoder versions that omit the flags
    /// bit. A modelled writer (CCMP) reinstates its new state below; the others
    /// must not leave a stale integer comparison available to a consumer.
    private static let unmodeledFlagWriters: Set<UInt32> = Set([
        AARCH64_INS_FCMP, AARCH64_INS_FCMPE, AARCH64_INS_FCCMP, AARCH64_INS_FCCMPE,
        AARCH64_INS_CCMP, AARCH64_INS_CCMN, AARCH64_INS_BICS, AARCH64_INS_ADCS,
        AARCH64_INS_SBCS,
    ].map(\.rawValue))

    /// The comparison a condition code denotes after a subtract-based compare.
    /// Signed and unsigned variants remain distinct; overflow and always/never
    /// codes are handled only where an exact flag model is available.
    private static func comparisonOperator(_ cc: AArch64CC_CondCode) -> AbstractBinaryOperator? {
        if cc == AArch64CC_EQ { return .equal }
        if cc == AArch64CC_NE { return .notEqual }
        // Signed ordered (LT/GE/GT/LE) and the sign-flag codes (MI/PL) map to the
        // signed operators; the unsigned ordered codes (LO/HS/HI/LS) map to the
        // unsigned operators — preserving, not merging, the machine's signedness.
        if cc == AArch64CC_GE || cc == AArch64CC_PL { return .greaterEqual }
        if cc == AArch64CC_LT || cc == AArch64CC_MI { return .less }
        if cc == AArch64CC_GT { return .greater }
        if cc == AArch64CC_LE { return .lessEqual }
        if cc == AArch64CC_HS { return .unsignedGreaterEqual }
        if cc == AArch64CC_LO { return .unsignedLess }
        if cc == AArch64CC_HI { return .unsignedGreater }
        if cc == AArch64CC_LS { return .unsignedLessEqual }
        return nil
    }

    private static func expressionDepth(_ value: AbstractValue) -> Int {
        switch value {
        case .unary(.floatResult, let operand): return expressionDepth(operand)
        case .binary(.bitAnd, let value, .immediate(0xffff_ffff)):
            // Word normalization adds no computation dependency. Charging it
            // again made bounded 32-bit CCMP overflow predicates exceed the
            // pre-existing arithmetic-depth limit after symbolic W reads.
            return expressionDepth(value)
        case .binary(_, let lhs, let rhs): return 1 + max(expressionDepth(lhs), expressionDepth(rhs))
        case .unary(_, let operand): return 1 + expressionDepth(operand)
        case .select(let condition, let whenTrue, let whenFalse):
            return 1 + max(expressionDepth(condition), expressionDepth(whenTrue), expressionDepth(whenFalse))
        default: return 0
        }
    }

    /// Forget every register or slot whose value was read from a self field:
    /// after a store through self it is a snapshot, not the field. Recovered
    /// from the pre-merge stash (983aa25), with its native-execution oracle.
    /// One of the function's own arguments, which no call can change.
    private static func isArgument(_ value: AbstractValue) -> Bool {
        if case .argument = value { return true }
        return false
    }

    /// An immediate, or a vector register's words all immediates.
    private static func isConstant(_ value: AbstractValue) -> Bool {
        switch value {
        case .immediate: return true
        case .aggregate(let words): return !words.isEmpty && words.allSatisfy(isConstant)
        default: return false
        }
    }

    private static func invalidateSelfFieldAliases(in registers: inout State) {
        let keys = registers.compactMap { key, value in containsSelfFieldValue(value) ? key : nil }
        // A register keeps its word across the call; only the name `self[0]`
        // goes stale. `ldr x27, [x20]; bl …; ldr x23, [x27, #0x58]` still
        // reads the class's second generic argument.
        for key in keys { registers[key] = registers[key] == .selfFieldValue(offset: 0) ? .selfIsaSnapshot : nil }
    }

    /// A by-value `self` arrives as scalar register words. Its incoming
    /// fields remain physical values across a call when saved in preserved
    /// registers, but the name `self.a` may now denote a different value.
    /// Preserve only the proven trivial entry scalars under explicit bindings;
    /// all other self-field expressions retain the ordinary invalidation.
    private static func freezeValueSelfFieldAliases(in registers: inout State, offsets: Set<Int>) {
        for key in registers.keys {
            guard let value = registers[key], containsSelfFieldValue(value) else { continue }
            registers[key] = entrySnapshot(value, offsets: offsets)
        }
    }

    static func entrySnapshot(_ value: AbstractValue, offsets: Set<Int>) -> AbstractValue? {
        switch value {
        case .selfFieldValue(let offset):
            return offsets.contains(offset) ? .entrySelfFieldValue(offset: offset) : nil
        case .unary(let op, let operand):
            return entrySnapshot(operand, offsets: offsets).map { .unary(op, $0) }
        case .binary(let op, let lhs, let rhs):
            guard let lhs = entrySnapshot(lhs, offsets: offsets),
                  let rhs = entrySnapshot(rhs, offsets: offsets) else { return nil }
            return .binary(op, lhs, rhs)
        case .select(let condition, let yes, let no):
            guard let condition = entrySnapshot(condition, offsets: offsets),
                  let yes = entrySnapshot(yes, offsets: offsets),
                  let no = entrySnapshot(no, offsets: offsets) else { return nil }
            return .select(condition: condition, whenTrue: yes, whenFalse: no)
        case .aggregate(let words):
            let frozenWords = words.compactMap { entrySnapshot($0, offsets: offsets) }
            return frozenWords.count == words.count ? .aggregate(frozenWords) : nil
        default:
            return value
        }
    }

    private static func entrySnapshotOffsets(in value: AbstractValue) -> Set<Int> {
        switch value {
        case .entrySelfFieldValue(let offset): return [offset]
        case .unary(_, let operand): return entrySnapshotOffsets(in: operand)
        case .binary(_, let lhs, let rhs): return entrySnapshotOffsets(in: lhs).union(entrySnapshotOffsets(in: rhs))
        case .select(let condition, let yes, let no):
            return entrySnapshotOffsets(in: condition).union(entrySnapshotOffsets(in: yes)).union(entrySnapshotOffsets(in: no))
        case .aggregate(let words):
            return words.reduce(into: Set<Int>()) { $0.formUnion(entrySnapshotOffsets(in: $1)) }
        default: return []
        }
    }

    /// Forget every value read from a field of a class argument. Unlike
    /// `self`'s, these fields can be reached through other names: two
    /// parameters may be one object, and a pointer of unknown origin may be
    /// any of them, so every write outside the frame reaches this, not only
    /// one through the argument.
    private func invalidateArgumentFieldAliases(in registers: inout State) {
        for key in registers.compactMap({ key, value in containsMutableArgumentField(value) ? key : nil }) {
            registers[key] = nil
        }
    }

    private func containsMutableArgumentField(_ value: AbstractValue) -> Bool {
        switch value {
        case .argumentField(let argument, _): return argumentObjectFields[argument] != nil
        case .unary(_, let operand): return containsMutableArgumentField(operand)
        case .binary(_, let lhs, let rhs): return containsMutableArgumentField(lhs) || containsMutableArgumentField(rhs)
        case .select(let condition, let yes, let no):
            return containsMutableArgumentField(condition) || containsMutableArgumentField(yes) || containsMutableArgumentField(no)
        case .aggregate(let values): return values.contains(where: containsMutableArgumentField)
        default: return false
        }
    }

    /// The class argument and byte offset an instruction's memory operand
    /// names: through the argument itself, or through `arg + constant`. A
    /// register index is not a constant offset (`Wvd` access reads
    /// `[x19, x20]`), and a post-index access reads the base itself, the
    /// object's header, so neither names a field.
    private func argumentObjectAccess(_ detail: StructuredInsn, in registers: State) -> (argument: Int, offset: Int)? {
        guard !argumentObjectFields.isEmpty,
              let operand = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base, let index, let displacement) = operand.operand,
              let base, index == nil, !detail.postIndex
        else { return nil }
        let effective = Int(displacement)
        switch registers[Location(base)] {
        case .argument(let argument)? where argumentObjectFields[argument] != nil:
            return (argument, effective)
        case .binary(.add, .argument(let argument), .immediate(let delta))?
            where argumentObjectFields[argument] != nil && delta < 1 << 32:
            return (argument, Int(delta) + effective)
        default:
            return nil
        }
    }

    /// The value an access of `bytes` at `access` reads, when that is exactly
    /// one field. Part of a field, or a wider read that runs past it, is not.
    private func argumentObjectField(_ access: (argument: Int, offset: Int), bytes: Int) -> AbstractValue? {
        guard argumentObjectFields[access.argument]?[access.offset] == bytes else { return nil }
        return .argumentField(argument: access.argument, offset: access.offset)
    }

    /// A write outside the frame forgets what was read from class arguments.
    /// The register a full-width store stored from then holds the field's new
    /// value, so `h.v += 1; return h.v` needs no reload. Runs before the store
    /// is applied, which reads no field value from the state.
    /// A store through a pointer that may point into `self` makes every
    /// register holding an earlier field load a snapshot: `let old = a;
    /// p.pointee = 5; return a &+ old &* 3` is `ldr x8, [x20, #0x10]; str
    /// x9, [x0]; ldr x9, [x20, #0x10]`, and both loads rendered `self.a`.
    /// The compiler reloads because it cannot rule the alias out, and
    /// neither can this. Exempt are the memories that cannot be `self`:
    /// the function's own frame and the indirect result (`noalias`). (An
    /// async context and a fresh array cannot be either, but exempting them
    /// changed no fixture, 2026-12-14.) A store to a field of
    /// self is handled where it is applied. A by-value self whose fields
    /// arrived in registers is not memory at all (`Linked.held`: `strh w20,
    /// [x19, #0x10]` through `self.r` leaves x19 the entry word).
    /// Nor can memory a call just allocated be `self`, which was there
    /// before the call: a coroutine's frame filled from self's fields read
    /// `mem64[r0 + 0x10] = x23` for `= self.d` (libMultiYield.O
    /// `Holder.wide.read`).
    private func noteSelfFieldMayWrite(_ detail: StructuredInsn, into registers: inout State, facts: FunctionFacts) {
        guard !selfFieldsAreEntryWords, detail.operands.contains(where: { $0.operand.isMemory }),
              !Self.readOnlyMemoryIDs.contains(detail.id.rawValue)
        else { return }
        switch memoryTarget(detail, in: registers) {
        case .stackSlot?, .selfField?, .resultSlot?: return
        case .throughValue(.callResult(let site), _)?
            where facts.calls[site].map({ Self.freshAllocationCallees.contains($0.callee) }) == true: return
        default: break
        }
        Self.invalidateSelfFieldAliases(in: &registers)
    }

    /// Runtime calls that return memory nothing else points to yet. Only
    /// the one a fixture needs: `swift_allocObject` and `swift_task_alloc`
    /// are the same case and changed no render (2026-12-15), an object's
    /// initialising stores being followed by a call or a store that
    /// forgets the fields anyway.
    private static let freshAllocationCallees: Set<String> = ["swift_coroFrameAlloc"]

    private func noteArgumentObjectWrite(_ detail: StructuredInsn, into registers: inout State) {
        guard detail.operands.contains(where: { $0.operand.isMemory }),
              !Self.readOnlyMemoryIDs.contains(detail.id.rawValue)
        else { return }
        if case .stackSlot? = memoryTarget(detail, in: registers) { return }
        var stored: (register: PhysReg, field: AbstractValue)?
        if detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR,
           let source = detail.operands.first, let register = source.operand.register,
           let bytes = Self.accessBytes(detail),
           let field = argumentObjectAccess(detail, in: registers).flatMap({ argumentObjectField($0, bytes: bytes) }) {
            let value = self.source(source, in: registers)
            if value != .unknown, !Self.isConstant(value), !Self.isArgument(value) { stored = (register, field) }
        }
        invalidateArgumentFieldAliases(in: &registers)
        if let stored {
            write(stored.register, stored.field, into: &registers)
            registers[Location(stored.register)] = stored.field
        }
    }

    private static func containsSelfFieldValue(_ value: AbstractValue) -> Bool {
        switch value {
        case .selfFieldValue: return true
        case .unary(_, let operand): return containsSelfFieldValue(operand)
        case .binary(_, let lhs, let rhs):
            return containsSelfFieldValue(lhs) || containsSelfFieldValue(rhs)
        case .select(let condition, let yes, let no):
            return containsSelfFieldValue(condition) || containsSelfFieldValue(yes)
                || containsSelfFieldValue(no)
        case .aggregate(let values): return values.contains(where: containsSelfFieldValue)
        default: return false
        }
    }

    private static func referencesOriginalObjCSelf(_ value: AbstractValue) -> Bool {
        switch value {
        case .selfPointer, .selfField, .selfFieldValue, .selfVTableMethod, .selfIsaSnapshot:
            return true
        case .unary(_, let operand), .loadedFrom(let operand, _):
            return referencesOriginalObjCSelf(operand)
        case .binary(_, let lhs, let rhs):
            return referencesOriginalObjCSelf(lhs) || referencesOriginalObjCSelf(rhs)
        case .select(let condition, let yes, let no):
            return referencesOriginalObjCSelf(condition) || referencesOriginalObjCSelf(yes)
                || referencesOriginalObjCSelf(no)
        case .aggregate(let values):
            return values.contains(where: referencesOriginalObjCSelf)
        default:
            return false
        }
    }

    private func objcFrameReadEffect(_ detail: StructuredInsn, in registers: State) -> FrameMemoryEffect? {
        guard !Self.plainStoreIDs.contains(detail.id.rawValue), detail.operands.contains(where: {
            guard case .memory(let base?, let index, _) = $0.operand else { return false }
            if base.kind == .stackPointer { return true }
            let baseValue = registers[Location(base)] ?? .unknown
            if Self.containsFrame(baseValue) || (baseValue == .unknown && registers.reach.logicalCount > 0) {
                return true
            }
            return index.flatMap { registers[Location($0)] }.map(Self.containsFrame) == true
        }) else { return nil }
        guard case .stackSlot(.stack(let offset))? = memoryTarget(detail, in: registers),
              let bytes = Self.accessBytes(detail), bytes > 0,
              case let (end, false) = offset.addingReportingOverflow(Int64(bytes))
        else { return FrameMemoryEffect(arithmetic: .checked, everything: true) }
        return FrameMemoryEffect(.finite(lower: offset, upper: end), arithmetic: .checked)
    }

    /// The frame word a bound `objc_storeStrong(id *location, id value)`
    /// writes: its `location` is an exact address in this frame. Only the
    /// imported runtime function has this contract; a function of the
    /// image that shares the name is an ordinary call.
    private static func strongStoreSlot(_ call: CallFacts, in registers: State) -> Int64? {
        guard call.knownArityApplies, call.namedABIContract, call.callee == "objc_storeStrong",
              case .frame(let slot)? = registers[.x(0)], slot <= Int64.max - 8 else { return nil }
        return slot
    }

    private func objcCallReadEffects(
        _ call: CallFacts, at address: UInt64, in registers: State
    ) -> (originalSelf: Bool, frame: FrameMemoryEffect, publishesFrame: Bool, stack: Bool) {
        let superSend = call.namedABIContract && call.callee == "objc_msgSendSuper2"
        let nullary: Bool
        if objcProvenNullaryStubSites.contains(address) {
            nullary = true
        } else if call.namedABIContract, superSend || call.callee == "objc_msgSend",
                  case .loaded(let slot)? = registers[.x(1)], let selector = objcInitializerSelectors[slot] {
            nullary = !selector.contains(":")
        } else {
            nullary = false
        }
        let wholeFrame = FrameMemoryEffect(arithmetic: .checked, everything: true)
        var effect = FrameMemoryEffect(arithmetic: .checked)
        let stack = !nullary && call.retainedRegister == nil && !call.passesNoStackArguments
        if stack {
            if case .frame(let sp)? = registers[.sp] {
                effect = FrameMemoryEffect(.atOrAbove(sp), arithmetic: .checked)
            } else {
                effect = wholeFrame
            }
        }
        let passed = if let retained = call.retainedRegister {
            [Location.x(retained)]
        } else if nullary {
            [Location.x(0), .x(8)]
        } else {
            call.passedRegisters
        }
        var originalSelf = false
        var publishesFrame = false
        let strongSlot = Self.strongStoreSlot(call, in: registers)
        for (register, value) in registers.registerFacts.selected(passed) {
            guard let value else { continue }
            originalSelf = originalSelf || Self.referencesOriginalObjCSelf(value)
            guard Self.containsFrame(value) else { continue }
            if register == .x(0), superSend, case .frame(let offset) = value,
               case let (end, false) = offset.addingReportingOverflow(16) {
                // Super2 consumes the header itself and sends the installed
                // object receiver to the IMP. Other frame inputs can escape.
                effect = effect.union(FrameMemoryEffect(.finite(lower: offset, upper: end), arithmetic: .checked))
            } else if register == .x(0), let strongSlot {
                // The helper reads the one word it replaces, to release
                // it, and does not keep the address.
                effect = effect.union(FrameMemoryEffect(.finite(lower: strongSlot, upper: strongSlot + 8),
                                                        arithmetic: .checked))
            } else {
                effect = wholeFrame
                publishesFrame = true
            }
        }
        return (originalSelf, effect, publishesFrame, stack)
    }

    /// A byte copy reads encodings, including for bare FP arguments whose
    /// interpretation is supplied only by the register bank of their store.
    private static func stackBits(at offset: Int64, bytes: Int, in registers: State) -> AbstractValue {
        let value = stackValue(at: offset, bytes: bytes, in: registers)
        guard value != .unknown, (1...8).contains(bytes) else { return value }
        let raw: AbstractValue
        if case .immediate(let bank)? = registers.frame[offset, .bank], [16, 32, 64].contains(bank) {
            raw = bitPattern(of: value, bits: Int(bank))
            if bank <= bytes * 8 { return raw }
        } else {
            raw = integerRegisterValue(value, bits: bytes * 8)
        }
        // A previous copy may already have erased the producer's bank. Its
        // raw encoding still must be restricted to this copy's byte count.
        guard bytes < 8 else { return raw }
        let mask = (UInt64(1) << (bytes * 8)) - 1
        if case .immediate(let word) = raw { return .immediate(word & mask) }
        if case .unary(.bitPattern(let width), _) = raw,
           [16, 32, 64].contains(width), width <= bytes * 8 { return raw }
        return fitsLowMask(raw, mask: mask) ? raw : .binary(.bitAnd, raw, .immediate(mask))
    }

    /// Read one scalar or a SIMD-packed run of eight-byte stack values.
    private static func stackValue(at offset: Int64, bytes: Int, in registers: State) -> AbstractValue {
        guard bytes > 8 else {
            if let width = registers.frame[offset, .width] {
                guard case .immediate(let knownBytes) = width, knownBytes >= bytes else { return .unknown }
            }
            return registers.frame[offset] ?? .unknown
        }
        let words = stride(from: 0, to: bytes, by: 8).map {
            let wordOffset = offset + Int64($0)
            let word = stackValue(at: wordOffset, bytes: min(8, bytes - $0), in: registers)
            // Q registers contain raw words. A scalar FP spill must lose its
            // semantic FP interpretation before entering that representation.
            if case .immediate(let bank)? = registers.frame[wordOffset, .bank], bank == 32 || bank == 64 {
                return bitPattern(of: word, bits: Int(bank))
            }
            return word
        }
        // A Q-register reload can retain one known lane while the other is
        // unknown, just like the vector state after an ordinary call.
        guard words.contains(where: { $0 != .unknown }) else { return .unknown }
        return .aggregate(words)
    }

    /// Store a scalar or unpack a SIMD value into consecutive stack words.
    private static func storeStack(
        _ value: AbstractValue,
        at offset: Int64,
        bytes: Int,
        outgoing: Bool,
        from register: PhysReg? = nil,
        writeEffect: FrameMemoryEffect? = nil,
        into registers: inout State
    ) {
        // Entry-relative caller-owned memory may be the opaque return buffer.
        // An exact coordinate does not establish disjointness from that space.
        let (end, overflow) = offset.addingReportingOverflow(Int64(bytes))
        if Self.hasResultContents(registers), overflow || end > 0 {
            Self.poisonResult(&registers)
        }
        // A byte/halfword store can overwrite part of an older tracked word.
        // Forget intersecting snapshots rather than retaining their old bits.
        // Known callee writes retain call-time wrapping fact endpoints.
        // Local stores keep their existing deferred, trapping exact policy.
        let effect = writeEffect ?? FrameMemoryEffect.legacyTracerExactWrite(start: offset, bytes: Int64(bytes))
        registers.frame.forget(effect, removing: [.value, .width, .outgoing])
        // Which register file wrote the word: a reload into the other one
        // reinterprets its bits. Whole SIMD stores contain raw words; a store
        // with no register (a modelled copy) leaves the bank unknown.
        var file: AbstractValue?
        if let register, register.kind == .gpr {
            file = .immediate(0)
        } else if let register, register.kind == .vector, register.widthBits == 128 {
            file = .immediate(128)
        } else if let register, register.kind == .vector, [16, 32, 64].contains(register.widthBits) {
            file = .immediate(UInt64(register.widthBits))
        }
        let words: [AbstractValue]
        if bytes > 8, packedLane(of: value, index: 0, bits: 64) != nil {
            words = (0..<max(1, (bytes + 7) / 8)).map {
                packedLane(of: value, index: $0, bits: 64) ?? .unknown
            }
        } else if register?.kind == .vector, register?.widthBits == 128 {
            // A scalar fact in a Q register describes only its low FP lane.
            // Its upper lane remains unknown; the stored low word is bits.
            words = [bitPattern(of: value, bits: 64)]
        } else {
            words = [value]
        }
        for (index, word) in words.enumerated() {
            let wordOffset = offset + Int64(index * 8)
            let bank: FrameFactChange<AbstractValue> = file.map { .assign($0) } ?? .erase
            let argument: FrameFactChange<AbstractValue> = outgoing ? .assign(word) : .leave
            registers.frame.patch(at: wordOffset, value: .assign(word),
                width: .assign(.immediate(UInt64(min(8, bytes - index * 8)))),
                bank: bank, outgoing: argument)
        }
    }

    /// The value an operand supplies: a register's tracked value, or a literal.
    private func source(_ operand: StructuredOperandInfo, in registers: State) -> AbstractValue {
        if let shifted = operand.shiftedImmediate { return .immediate(UInt64(bitPattern: shifted)) }
        guard let reg = operand.operand.register else { return .unknown }
        if reg.kind == .zero { return .immediate(0) }
        var value = registers.registerFacts.snapshotForCopy(Location(reg)).value ?? .unknown
        if reg.kind == .vector { value = Self.scalarView(value, bits: reg.widthBits) }
        // A 32-bit register is the low word of its 64-bit key. `cmp w8, w9`
        // with x8 = 0x1_0000_0001 compares 1, not the whole value. A known
        // constant is cut exactly, and sign- or zero-extended when the
        // operand says so (`add x0, x1, w2, sxtw`).
        if reg.kind == .gpr, reg.widthBits == 32 {
            switch value {
            case .asyncContext, .asyncCalleeContext, .asyncResumeParent, .indirectResultPointer:
                return .unknown // a truncated opaque pointer is not that pointer
            default: break
            }
            value = narrowed(value, bits: 32)
            switch operand.extender {
            case AARCH64_EXT_SXTW: value = signExtended(value, bits: 32)
            case AARCH64_EXT_SXTH: value = signExtended(value, bits: 16)
            case AARCH64_EXT_SXTB: value = signExtended(value, bits: 8)
            case AARCH64_EXT_UXTH: value = narrowed(value, bits: 16)
            case AARCH64_EXT_UXTB: value = narrowed(value, bits: 8)
            default: break
            }
        }
        switch operand.shift.type {
        case AARCH64_SFT_INVALID: return value
        case AARCH64_SFT_LSL:
            return expression(.shiftLeft, value, .immediate(UInt64(operand.shift.amount)))
        case AARCH64_SFT_LSR, AARCH64_SFT_ASR:
            let op: AbstractBinaryOperator = operand.shift.type == AARCH64_SFT_ASR
                ? .arithmeticShiftRight : .shiftRight
            if op == .arithmeticShiftRight, reg.kind == .gpr, reg.widthBits == 32 {
                value = signExtended(value, bits: 32)
            }
            return expression(op, value, .immediate(UInt64(operand.shift.amount)))
        case AARCH64_SFT_ROR where reg.kind == .gpr:
            // A rotate within the register's width, which only the logical
            // instructions apply: `(v >> n) | (v << (W - n))`. A W rotate's
            // bits past 32 fall to the instruction's W write.
            let width = UInt64(reg.widthBits), amount = UInt64(operand.shift.amount) % width
            guard amount != 0 else { return value }
            return expression(.bitOr, expression(.shiftRight, value, .immediate(amount)),
                              expression(.shiftLeft, value, .immediate(width - amount)))
        default:
            return .unknown
        }
    }

    private func destinationRegister(_ detail: StructuredInsn) -> PhysReg? {
        detail.operands.first?.operand.register
    }

    private enum MemoryTarget {
        case stackSlot(Location)
        case absolute(UInt64)
        /// A byte offset into the object an image slot points to.
        case throughStaticPointer(slot: UInt64, offset: Int)
        /// A byte offset into what a call's result, or a load through it,
        /// points to.
        case throughValue(AbstractValue, offset: Int)
        /// A byte offset into `self`.
        case selfField(Int)
        /// A byte offset into `self`'s class metadata vtable — a load through the
        /// metadata pointer that lives at `self + 0`.
        case vtableMethod(Int)
        /// A store of an element into the array-literal built at `site`, at the
        /// given byte offset within the array object.
        case arrayElement(site: UInt64, offset: Int)
        /// A byte offset into the incoming x8 result buffer.
        case resultSlot(Int)
        /// A byte offset into the function's own async context.
        case asyncSlot(Int)
        /// A byte offset into the awaited callee's context (x22 at an
        /// await-return funclet).
        case asyncCalleeSlot(Int)
    }

    private static let calleeParentKey = Location.calleeParent

    private static func isFullWidthGPR(_ operand: StructuredOperandInfo) -> Bool {
        guard let register = operand.operand.register else { return false }
        return register.widthBits == 64 && (register.kind == .gpr || register.kind == .zero)
    }

    /// Only explicit read-only opcodes prove no memory write; operand access
    /// flags omit effects for atomics and other instructions on this decoder.
    private static let readOnlyMemoryIDs: Set<UInt32> = Set([
        AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDP, AARCH64_INS_LDNP,
        AARCH64_INS_LDPSW, AARCH64_INS_LDRB, AARCH64_INS_LDURB,
        AARCH64_INS_LDRH, AARCH64_INS_LDURH, AARCH64_INS_LDRSB, AARCH64_INS_LDURSB,
        AARCH64_INS_LDRSH, AARCH64_INS_LDURSH, AARCH64_INS_LDRSW, AARCH64_INS_LDURSW,
    ].map(\.rawValue))

    /// Return true when a write may affect any context byte. Only a complete
    /// negative private-frame extent is disjoint under the ordinary frame ABI.
    private static func isPrivateFrameWrite(_ target: MemoryTarget?, bytes: Int?) -> Bool {
        guard case .stackSlot(let key)? = target, let start = stackOffset(from: key),
              let bytes, bytes > 0 else { return false }
        let (end, overflow) = start.addingReportingOverflow(Int64(bytes))
        return !overflow && start < 0 && end <= 0
    }

    /// Every other writable space may alias the opaque entry result. Only
    /// its own exact stores and a complete private-frame extent are exempt.
    private func invalidateResultMemoryForWrite(_ target: MemoryTarget?, bytes: Int?, into registers: inout State) {
        guard Self.hasResultContents(registers), !Self.isPrivateFrameWrite(target, bytes: bytes) else { return }
        if case .resultSlot? = target { return }
        Self.poisonResult(&registers)
    }

    private func invalidateAsyncMemoryForWrite(_ target: MemoryTarget?, bytes: Int?, into registers: inout State) -> Bool {
        if Self.isPrivateFrameWrite(target, bytes: bytes) { return false }
        if case .asyncSlot(let offset)? = target, let bytes, bytes > 0 {
            // Relative offsets do not establish disjoint allocations. A write
            // through the parent can also reach the child's cached parent word,
            // unless it lies inside the context its record says every caller
            // allocates: distinct live allocations do not overlap.
            let (end, overflow) = offset.addingReportingOverflow(bytes)
            let insideOwn = ownContextSize.map { !overflow && offset >= 0 && end <= $0 } ?? false
            let mayReachCallee = !insideOwn && (registers[Self.calleeParentKey] != nil
                || registers.values.contains(.asyncCalleeContext))
            if !insideOwn { registers[Self.calleeParentKey] = nil }
            for key in registers.keys {
                guard case .contextSlot(let start) = key else { continue }
                if Self.byteRangesOverlap(start, 8, offset, bytes) { registers[key] = nil }
            }
            return mayReachCallee
        }
        if case .asyncCalleeSlot(let offset)? = target, let bytes, bytes > 0 {
            // The child's extent is unknown: child+32 may be parent+16.
            // Forget the other identity's facts and decline chain-wide claims.
            let mayReachOwn = registers.keys.contains(where: Self.isContextSlot)
            for key in registers.keys where Self.isContextSlot(key) { registers[key] = nil }
            if Self.byteRangesOverlap(0, 8, offset, bytes) { registers[Self.calleeParentKey] = nil }
            return mayReachOwn
        }
        for key in registers.keys where Self.isContextSlot(key) { registers[key] = nil }
        registers[Self.calleeParentKey] = nil
        return true
    }

    /// Whether a store writes the block the last `swift_task_alloc` call
    /// returned, at or past its start, through the unchanged result: an
    /// awaited callee's context being filled in (`stp x22, x8, [x0]`, its
    /// Parent and ResumeParent words). The block is new, so the store
    /// reaches neither this function's own context nor its result.
    func storesIntoTaskAllocation(_ insn: Instruction, registers: State, facts: FunctionFacts) -> Bool {
        guard let detail = insn.detail, !detail.writeback,
              detail.operands.contains(where: { $0.operand.isMemory && $0.isWritten }),
              let memory = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base?, nil, let displacement) = memory.operand, base.kind == .gpr, displacement >= 0,
              case .callResult(let site)? = registers[Location(base)],
              facts.calls[site]?.callee == "swift_task_alloc" || taskAllocationSites.contains(site)
        else { return false }
        return true
    }

    private static func byteRangesOverlap(_ a: Int, _ aBytes: Int, _ b: Int, _ bBytes: Int) -> Bool {
        let (aEnd, aOverflow) = a.addingReportingOverflow(aBytes)
        let (bEnd, bOverflow) = b.addingReportingOverflow(bBytes)
        return aOverflow || bOverflow || (a < bEnd && b < aEnd)
    }

    static let plainStoreIDs: Set<UInt32> = Set([
        AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STRB, AARCH64_INS_STURB,
        AARCH64_INS_STRH, AARCH64_INS_STURH, AARCH64_INS_STP, AARCH64_INS_STNP,
        // Release stores write like plain ones (`stlr x0, [x8]`, a lazy
        // witness-table cache); the ordering is not shown.
        AARCH64_INS_STLR, AARCH64_INS_STLRB, AARCH64_INS_STLRH,
    ].map(\.rawValue))

    /// The write a plain store makes, and which proven target it lands in:
    /// the frame, the async contexts, an array literal and the indirect
    /// result are each modelled by their own pass.
    static let plainLoadIDs: Set<UInt32> = Set([
        AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_LDRB, AARCH64_INS_LDURB,
        AARCH64_INS_LDRH, AARCH64_INS_LDURH, AARCH64_INS_LDRSB, AARCH64_INS_LDURSB,
        AARCH64_INS_LDRSH, AARCH64_INS_LDURSH, AARCH64_INS_LDRSW, AARCH64_INS_LDURSW,
        AARCH64_INS_LDP, AARCH64_INS_LDNP, AARCH64_INS_LDPSW,
    ].map(\.rawValue))

    /// The constant addresses `detail` reads, writes or forms, from the
    /// state before it. An access is one whose base is a proven address
    /// with no index; a pair access touches one word per register.
    private func dataReferences(_ detail: StructuredInsn, in registers: State) -> [DataReference] {
        if detail.id == AARCH64_INS_ADD {
            guard detail.operands.count == 3,
                  case .address(let base) = source(detail.operands[1], in: registers),
                  case .immediate(let offset) = source(detail.operands[2], in: registers)
            else { return [] }
            return [DataReference(address: base &+ offset, kind: .address)]
        }
        let kind: DataReference.Kind
        if Self.plainStoreIDs.contains(detail.id.rawValue) {
            kind = .write
        } else if Self.plainLoadIDs.contains(detail.id.rawValue) {
            kind = .read
        } else {
            return []
        }
        guard case .absolute(let address)? = memoryTarget(detail, in: registers) else { return [] }
        let words = detail.operands.prefix { !$0.operand.isMemory }.compactMap(\.operand.register)
        guard let first = words.first else { return [] }
        let bytes = UInt64(first.widthBits / 8)
        return words.indices.map { DataReference(address: address &+ UInt64($0) * bytes, kind: kind) }
    }

    /// Where a plain 64-bit load or store of one register reaches, when
    /// that is a word of the frame or of the function's own async context
    /// (`ldr x8, [x11, #0x70]` with x11 a reloaded copy of x22).
    private func wordAccess(_ detail: StructuredInsn, in registers: State) -> WordAccess? {
        guard [AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_STR, AARCH64_INS_STUR].contains(detail.id),
              !detail.writeback, !detail.postIndex, detail.operands.count == 2,
              case .register(let register) = detail.operands[0].operand,
              register.kind == .gpr || register.kind == .zero, register.widthBits == 64
        else { return nil }
        switch memoryTarget(detail, in: registers) {
        case .stackSlot(.stack(let offset))?: return .frame(offset)
        case .asyncSlot(let offset)?: return .context(offset)
        default: return nil
        }
    }

    /// The frame bytes a plain load or store reaches, when its address is
    /// a placed frame word and the access moves no base register.
    private func frameAccess(_ detail: StructuredInsn, in registers: State) -> FrameAccess? {
        let isStore = Self.plainStoreIDs.contains(detail.id.rawValue)
        guard isStore || Self.plainLoadIDs.contains(detail.id.rawValue), !detail.writeback, !detail.postIndex,
              case .stackSlot(.stack(let offset))? = memoryTarget(detail, in: registers),
              let bytes = Self.accessBytes(detail)
        else { return nil }
        return FrameAccess(offset: offset, bytes: bytes, isStore: isStore)
    }

    private func memoryWrite(_ detail: StructuredInsn, in registers: State) -> MemoryWrite? {
        guard Self.plainStoreIDs.contains(detail.id.rawValue),
              let operand = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base, let index, let displacement) = operand.operand, let base
        else { return nil }
        let target = switch memoryTarget(detail, in: registers) {
        case .stackSlot?: "frame"
        case .asyncSlot?, .asyncCalleeSlot?: "context"
        case .arrayElement?: "array"
        case .resultSlot?: "result"
        default: base.kind == .stackPointer ? "frame" : "address"
        }
        // A store of the function's own async context links a callee's
        // context to it (`stp x22, resume, [x0]`): async-call bookkeeping,
        // proven by the stored value, not by the base register's name.
        let linksContext = detail.operands.contains { info in
            !info.operand.isMemory && source(info, in: registers) == .asyncContext
        }
        let kind = linksContext && target == "address" ? "context" : target
        let pair = detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP
        let sources = detail.operands.prefix(pair ? 2 : 1).filter { !$0.operand.isMemory }
        // A release store's width is its own: stlrb writes one byte from a w
        // register. Computed here so accessBytes, which other passes read,
        // keeps its answers.
        let releaseBytes: Int? = switch detail.id {
        case AARCH64_INS_STLRB: 1
        case AARCH64_INS_STLRH: 2
        case AARCH64_INS_STLR: sources.first?.operand.register.map { $0.widthBits / 8 }
        default: nil
        }
        guard !sources.isEmpty, let bytes = releaseBytes ?? Self.accessBytes(detail) else { return nil }
        let each = pair ? bytes / 2 : bytes
        func name(_ register: PhysReg?) -> String? {
            guard let register else { return nil }
            switch register.kind {
            case .gpr: return (register.widthBits == 32 ? "w" : "x") + String(register.number)
            case .zero: return "0"
            case .vector: return (register.widthBits == 128 ? "q" : register.widthBits == 64 ? "d" : "s") + String(register.number)
            default: return nil
            }
        }
        return MemoryWrite(
            kind: kind,
            base: registers[Location(base)] ?? .unknown,
            baseRegister: name(base) ?? "?",
            valueRegisters: sources.map { name($0.operand.register) },
            displacement: detail.postIndex ? 0 : displacement,
            indexRegister: operand.extender == AARCH64_EXT_INVALID ? name(index) : nil,
            index: index.flatMap { registers[Location($0)] } ?? .unknown,
            indexShift: operand.shift.type == AARCH64_SFT_LSL ? Int(operand.shift.amount) : 0,
            indexed: index != nil && (operand.extender != AARCH64_EXT_INVALID
                || (operand.shift.type != AARCH64_SFT_INVALID && operand.shift.type != AARCH64_SFT_LSL)),
            bytes: each,
            values: sources.map { info in
                guard info.operand.register?.kind == .gpr else { return storedSource(info, in: registers) }
                return narrowed(source(info, in: registers), bits: min(each * 8, 64))
            })
    }

    /// Where a memory operand points, when its base is a known frame offset or a
    /// known absolute address. A register index (`[x0, w1, uxtw #3]`) is left
    /// unresolved rather than guessed.
    /// `ldrsw xN, [xM]` where xM holds what a class's vtable slot held:
    /// the first word of the record that slot points to. Only a plain
    /// 64-bit load at displacement 0 from a slot of self's vtable or of
    /// the vtable of an object loaded at +0 qualifies.
    private func descriptorRelativeWord(_ detail: StructuredInsn, dest: PhysReg, in registers: State) -> AbstractValue? {
        guard detail.id == AARCH64_INS_LDRSW, dest.kind == .gpr, dest.widthBits == 64, !detail.postIndex,
              let operand = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base, let index, let displacement) = operand.operand,
              let base, index == nil, displacement == 0, let record = registers[Location(base)]
        else { return nil }
        switch record {
        case .selfVTableMethod, .loadedFrom(.loadedFrom(_, offset: 0), offset: _):
            return .unary(.relativeWord, record)
        default:
            return nil
        }
    }

    private func memoryTarget(_ detail: StructuredInsn, in registers: State) -> MemoryTarget? {
        guard let operand = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base, let index, let displacement) = operand.operand,
              let base, index == nil
        else { return nil }
        // Post-index accesses the base itself; the displacement applies after.
        let effective = detail.postIndex ? 0 : displacement
        if case .callResult(let site)? = registers[Location(base)], objcSuperResultAdoptions.contains(site) {
            return .selfField(Int(effective))
        }
        switch registers[Location(base)] {
        case .frame(let offset):
            return .stackSlot(Self.stackKey(FrameCoordinatePlanner.exactStart(
                offset, displacement: displacement, postIndex: detail.postIndex)))
        case .address(let address): return .absolute(address &+ UInt64(bitPattern: effective))
        case .loaded(let slot): return .throughStaticPointer(slot: slot, offset: Int(effective))
        case .callResult, .loadedFrom(.callResult, _), .genericMetadata, .loadedFrom(.genericMetadata, _), .genericWitnessTable,
             .existentialWitnessTable,
             .loadedThrough(_, -8), .selfVTableMethod, .loadedFrom(.selfVTableMethod, _),
             // The word before what an argument points to, and one load
             // through it: a value-witness table, when the argument is
             // metadata (`ldur x22, [x2, #-0x8]; ldr x8, [x22, #0x10]`). Only
             // a call that passes the same argument as its metadata names it
             // (`valueWitnessCall`); as a value it is unknown. Only the
             // function slots, the eight every table has and an enum's three
             // after its size, stride and flags: the size at `+0x40` sizes a dynamic stack
             // allocation (`add x8, x8, #0xf; …; mov sp, x19`), and as a
             // tracked value it took the frame's slots with it.
             // A class object held in a field of self, and its isa: the
             // two loads of a vtable dispatch on it (`ldr x8, [x20]; ldr x8,
             // [x8, #slot]`). Unknown as values; only a call through the
             // slot is named, from the field's declared class.
             // A plain load only: a dispatch never writes its base back.
             .selfFieldValue where effective == 0 && !detail.postIndex && !detail.writeback,
             .loadedFrom(.selfFieldValue, 0) where effective >= 0 && effective % 8 == 0
                 && !detail.postIndex && !detail.writeback,
             // The same through an argument: its isa, then the slot.
             .argument where effective == 0 && !detail.postIndex && !detail.writeback,
             // An opaque existential argument's metadata and witness tables
             // (word 3 of its container, then one table per protocol of a
             // composition, up to eight); named only for a call that hands
             // the metadata and its table on (`existentialWitnessCall`).
             .argument where (effective == 0x18 || Self.existentialTableWords.contains(Int(effective)))
                 && effective % 8 == 0 && !detail.postIndex && !detail.writeback,
             // Its metadata's value-witness table (the word before the
             // metadata) and that table's function slots, as for metadata
             // passed as an argument.
             .loadedFrom(.argument, 0x18) where effective == -8 && !detail.postIndex && !detail.writeback,
             .loadedFrom(.loadedFrom(.argument, 0x18), -8) where effective % 8 == 0
                 && ((0 ..< 0x40).contains(effective) || (0x58 ... 0x68).contains(effective))
                 && !detail.postIndex && !detail.writeback,
             .loadedFrom(.argument, 0) where effective >= 0 && effective % 8 == 0
                 && !detail.postIndex && !detail.writeback,
             // And through an object held in a class argument's field.
             .argumentField where effective == 0 && !detail.postIndex && !detail.writeback,
             .loadedFrom(.argumentField, 0) where effective >= 0 && effective % 8 == 0
                 && !detail.postIndex && !detail.writeback,
             .argument where effective == -8,
             .loadedFrom(.argument, -8) where effective % 8 == 0
                 && ((0 ... 0x40).contains(effective) || (0x58 ... 0x68).contains(effective)),
             // A loop pass's pointer register at the top of a lap: a load
             // through it is the word there. The pass claims nothing for a
             // lap that stores, so the word is the same all lap.
             .local(Self.registerPlaceholderBase...) where effective % 8 == 0:
            return .throughValue(registers[Location(base)] ?? .unknown, offset: Int(effective))
        // A requirement word of one of an opaque existential argument's
        // tables (`ldr x8, [x1, #8]` after `ldr x1, [x0, #0x28]`).
        case .loadedFrom(.argument, let table)? where Self.existentialTableWords.contains(table)
                && table % 8 == 0 && effective >= 8 && effective % 8 == 0
                && !detail.postIndex && !detail.writeback:
            return .throughValue(registers[Location(base)] ?? .unknown, offset: Int(effective))
        // A word of a generic witness table, and down its base-protocol
        // words: a base protocol's table (`ldr x1, [x2, #8]`), then a
        // requirement of it. Unknown as values; only a call through one is
        // named, when every word is proven a base-protocol word
        // (`genericWitnessCall`).
        case .loadedFrom(let table, let word)? where Self.isGenericWitnessTablePath(table)
                && word >= 8 && word % 8 == 0 && effective >= 8 && effective % 8 == 0
                && !detail.postIndex && !detail.writeback:
            return .throughValue(registers[Location(base)] ?? .unknown, offset: Int(effective))
        case .selfPointer: return .selfField(Int(effective))
        case .selfField(let field): return .selfField(field + Int(effective))
        // A load through the metadata pointer at `self + 0` (a class instance's
        // isa) reaches the vtable — the second `ldr` of a virtual dispatch.
        case .selfFieldValue(0), .selfIsaSnapshot: return .vtableMethod(Int(effective))
        // A store into a freshly-allocated array literal, keyed by its site.
        case .arrayLiteral(let site, _): return .arrayElement(site: site, offset: Int(effective))
        case .indirectResultPointer: return .resultSlot(Int(effective))
        case .indirectResultField(let base): return .resultSlot(base + Int(effective))
        case .asyncContext: return .asyncSlot(Int(effective))
        case .asyncCalleeContext: return .asyncCalleeSlot(Int(effective))
        default: return nil
        }
    }

    /// Exact memory width of the signed subword GPR load family.
    static func signedLoadBits(_ detail: StructuredInsn) -> Int? {
        guard let destination = detail.operands.first?.operand.register,
              destination.kind == .gpr, [32, 64].contains(destination.widthBits)
        else { return nil }
        switch detail.id {
        case AARCH64_INS_LDRSB, AARCH64_INS_LDURSB,
             AARCH64_INS_LDRSH, AARCH64_INS_LDURSH:
            return accessBytes(detail).map { $0 * 8 }
        case AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
            return destination.widthBits == 64 ? 32 : nil
        default:
            return nil
        }
    }

    /// LDRB/H write a W register, but their memory view is smaller still.
    static func zeroExtendingSubwordLoadBits(_ detail: StructuredInsn) -> Int? {
        guard let destination = detail.operands.first?.operand.register,
              destination.kind == .gpr, destination.widthBits == 32
        else { return nil }
        switch detail.id {
        case AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_LDRH, AARCH64_INS_LDURH:
            return accessBytes(detail).map { $0 * 8 }
        default:
            return nil
        }
    }

    /// Access width in bytes.
    ///
    /// `aarch64_op_mem` carries no width, so it comes from the instruction id plus
    /// the destination register's width: `ldr w0` reads 4 bytes, `ldr x0` reads
    /// 8, and `ldp x19, x20` reads 16 — which is exactly how a 16-byte
    /// `Swift.String` field is loaded.
    private static func accessBytes(_ detail: StructuredInsn) -> Int? {
        let registerBytes = detail.operands.first?.operand.register.map { $0.widthBits / 8 }
        switch detail.id {
        case AARCH64_INS_LDRB, AARCH64_INS_LDURB, AARCH64_INS_STRB, AARCH64_INS_STURB,
             AARCH64_INS_LDRSB, AARCH64_INS_LDURSB:
            return 1
        case AARCH64_INS_LDRH, AARCH64_INS_LDURH, AARCH64_INS_STRH, AARCH64_INS_STURH,
             AARCH64_INS_LDRSH, AARCH64_INS_LDURSH:
            return 2
        case AARCH64_INS_LDRSW, AARCH64_INS_LDURSW:
            return 4
        case AARCH64_INS_LDR, AARCH64_INS_LDUR, AARCH64_INS_STR, AARCH64_INS_STUR:
            return registerBytes
        case AARCH64_INS_LDP, AARCH64_INS_LDNP, AARCH64_INS_STP, AARCH64_INS_STNP:
            return registerBytes.map { $0 * 2 }
        default:
            return nil
        }
    }

    private static let storeIDs: Set<UInt32> = Set([
        AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STRB, AARCH64_INS_STURB,
        AARCH64_INS_STRH, AARCH64_INS_STURH, AARCH64_INS_STP, AARCH64_INS_STNP,
    ].map(\.rawValue))

    /// Record a `self` field access, when this instruction makes one.
    private func noteFieldAccess(
        _ insn: Instruction,
        _ detail: StructuredInsn,
        in registers: State,
        _ recordAccess: ((UInt64, SelfFieldAccess) -> Void)?
    ) {
        guard let recordAccess,
              case .selfField(let offset)? = memoryTarget(detail, in: registers),
              let bytes = Self.accessBytes(detail)
        else { return }
        let isWrite = Self.storeIDs.contains(detail.id.rawValue)
        let storedValues: [AbstractValue]? = if isWrite,
            detail.id == AARCH64_INS_STP || detail.id == AARCH64_INS_STNP {
            detail.operands.prefix(2).map { storedSource($0, in: registers) }
        } else {
            nil
        }
        let isPairedLoad = detail.id == AARCH64_INS_LDP || detail.id == AARCH64_INS_LDNP
        recordAccess(insn.address, SelfFieldAccess(
            offset: offset,
            bytes: bytes,
            isWrite: isWrite,
            storedValue: isWrite ? detail.operands.first.map { storedSource($0, in: registers) } : nil,
            storedValues: storedValues,
            registerBytes: isPairedLoad ? bytes / 2 : nil
        ))
    }

    /// Stack slots share the register map, under a key no register can collide with.
    private static func stackKey(_ frameOffset: Int64) -> Location { .stack(frameOffset) }

    /// The key an entry convention gives an argument word on the stack:
    /// `stack0` for the eight bytes at the entry sp, `stack1` the next.
    static func incomingStackKey(slot: Int) -> String { "stack\(slot)" }
    /// The slot such a key names, as a location in entry-sp coordinates.
    static func incomingStackLocation(key: String) -> Location? {
        guard key.hasPrefix("stack"), let slot = Int(key.dropFirst("stack".count)), slot >= 0 else { return nil }
        return stackKey(Int64(slot) * 8)
    }
    private static func stackWidthKey(_ frameOffset: Int64) -> Location { .stackWidth(frameOffset) }
    private static func stackFileKey(_ frameOffset: Int64) -> Location { .stackFile(frameOffset) }

    /// The register-state key for a word of the function's own async context
    /// this funclet stored, by byte offset.
    static func contextSlotKey(_ offset: Int) -> Location { .contextSlot(offset) }
    private static func isContextSlot(_ key: Location) -> Bool {
        if case .contextSlot = key { return true }
        return false
    }

    private static func asyncOwnerSlots(in registers: State) -> [Int: AbstractValue] {
        Dictionary(uniqueKeysWithValues: registers.compactMap { key, value -> (Int, AbstractValue)? in
            guard case .contextSlot(let offset) = key, value != .unknown else { return nil }
            return (offset, value)
        })
    }

    private static func outgoingKey(_ frameOffset: Int64) -> Location { .outgoing(frameOffset) }
    private static func stackOffset(from key: Location) -> Int64? {
        if case .stack(let offset) = key { return offset }
        return nil
    }

    // MARK: - Escaped frame memory

    /// Frame memory reachable through an escaped address. A frame address
    /// escapes once it leaves what the tracer follows: passed to a call,
    /// stored anywhere but an exactly tracked frame slot, transformed beyond
    /// the tracer's arithmetic, or dropped from a slot or a join while it is
    /// still in memory or a register. From then on any call, and any store
    /// through a pointer of unknown origin, may rewrite what it reaches.
    ///
    /// - `.frameEscaped(k)`: an address at offset k, reaching up to the next
    ///   prologue register-save slot or the frame top; from an incoming
    ///   stack argument (k >= 0), upward without bound.
    /// - `.frameBelow(k)`: an address inside a dynamic allocation below k
    ///   (`.frameDynamic(k)`), which reaches nothing at or above k.
    /// - `.frameEscapedAll`: an address of unknown offset; it reaches everything.
    ///
    /// They are MAY facts: `meet` unions them, and they never clear.
    private static let frameEscapeAllKey = Location.frameEscapedAll

    /// The function's own async context reached a place the tracer does not
    /// follow: stored outside a context slot, handed to a call, transformed,
    /// or dropped. From then on any call may rewrite it. The awaited callee's
    /// context has its own marker: a call handed it (`swift_task_dealloc`)
    /// may rewrite that context, whose parent header is all that is known of
    /// it. MAY facts, like the frame markers.
    /// `.contextEscaped(k)`: a durable pointer into the own context. The
    /// payload remains for state compatibility, but every value denotes the
    /// whole allocation: unknown code may use a negative displacement.
    private static let calleeContextEscapeKey = Location.calleeContextEscaped

    private static func hasAsyncOwnerReach(in registers: State) -> Bool {
        registers.keys.contains { key in
            if case .contextEscaped = key { return true }
            return false
        }
    }

    /// A state key that is the only record of a value in a register, a frame
    /// slot, a context slot or a result-buffer word.
    private static func holdsValue(_ key: Location) -> Bool {
        switch key {
        case .x, .v, .sp, .stack, .contextSlot, .result: true
        default: false
        }
    }

    private static func isEscapeMarker(_ key: Location) -> Bool {
        switch key {
        case .frameEscaped, .frameBelow, .frameEscapedAll, .frameDynamic, .contextEscaped, .calleeContextEscaped, .resultTracked: true
        default: false
        }
    }

    private static func contains(_ target: AbstractValue, in value: AbstractValue) -> Bool {
        if value == target { return true }
        switch value {
        case .binary(_, let lhs, let rhs): return contains(target, in: lhs) || contains(target, in: rhs)
        case .unary(_, let operand): return contains(target, in: operand)
        case .select(let condition, let whenTrue, let whenFalse):
            return contains(target, in: condition) || contains(target, in: whenTrue) || contains(target, in: whenFalse)
        case .aggregate(let values): return values.contains { contains(target, in: $0) }
        default: return false
        }
    }

    private static func containsContext(_ value: AbstractValue) -> Bool {
        contains(.asyncContext, in: value) || contains(.asyncCalleeContext, in: value)
    }

    /// A value leaves what the tracer follows: a result alias poisons its
    /// buffer; a frame address or async context pointer escapes.
    private static func markEscape(_ value: AbstractValue, into registers: inout State,
                                   keepingProjected: Bool = false, keepingContextBorrowed: Bool = false) {
        if !keepingProjected, projectedOrigin(of: value, in: registers) != nil {
            registers[frameEscapeAllKey] = .immediate(1)
            if hasResultContents(registers) { poisonResult(&registers) }
        }
        // A pointer lost from a reachable frame slot or a CFG join can still
        // be used through that memory. Forgetting its exact alias must not
        // leave a whole-result claim that a later unknown call can overwrite.
        if isResultPointer(value) { poisonResult(&registers) }
        if containsFrame(value), hasResultContents(registers) { poisonResult(&registers) }
        if !keepingContextBorrowed, contains(.asyncContext, in: value) {
            registers[.contextEscaped(0)] = .immediate(1)
        }
        if !keepingContextBorrowed, contains(.asyncCalleeContext, in: value) {
            registers[calleeContextEscapeKey] = .immediate(1)
        }
        markFrameEscape(value, into: &registers)
    }

    /// The complete producer accepts no loads, calls or nonliteral stores.
    /// Literal/vector outputs cannot transport an input pointer into a new
    /// register. Its input context aliases are therefore borrowed for this
    /// call, while its exact store footprints still invalidate memory.
    private static func hasNoncapturingLiteralBody(_ effect: CalleeMemoryEffect?) -> Bool {
        guard case .literalStores(_, _, let outputs?)? = effect else { return false }
        return outputs.allSatisfy {
            switch $0.value {
            case .literal, .vector128: return true
            case .input, .unknown: return false
            }
        }
    }

    private static func hasLiteralProjectionFootprint(_ effect: CalleeMemoryEffect?) -> Bool {
        guard case .literalStores(let stores, _, let outputs?)? = effect,
              stores.allSatisfy({ $0.offset == 0 && [1, 2, 4, 8].contains($0.bytes) }) else { return false }
        return outputs.allSatisfy {
            switch $0.value {
            case .literal, .vector128: true
            case .input, .unknown: false
            }
        }
    }

    /// Sources are latent metadata for the original producer. Copies and
    /// spills retain that producer; arithmetic/load transformations widen MAY
    /// reach rather than turning the result into a precise frame address.
    static func projectedOrigin(of value: AbstractValue, in state: State) -> ProjectedFrameOrigin? {
        switch value {
        case .callResult(let site): return state.projectedOrigin(at: site)
        case .select(_, let a, let b):
            let left = projectedOrigin(of: a, in: state), right = projectedOrigin(of: b, in: state)
            return left.flatMap { l in right.map(l.union) } ?? left ?? right
        case .aggregate(let values):
            return values.compactMap { projectedOrigin(of: $0, in: state) }.reduce(nil as ProjectedFrameOrigin?) {
                $0?.union($1) ?? $1
            }
        case .binary(_, let a, let b):
            return projectedOrigin(of: a, in: state) != nil || projectedOrigin(of: b, in: state) != nil ? .whole : nil
        case .unary(_, let operand), .loadedFrom(let operand, _):
            return projectedOrigin(of: operand, in: state) != nil ? .whole : nil
        default: return nil
        }
    }

    private static func projectionSourceOrigin(_ value: AbstractValue, in state: State) -> ProjectedFrameOrigin? {
        if case .frame(let offset) = value {
            // The boxed alignment adjustment is nonnegative and at most 256.
            return offset <= Int64.max - 256 ? .atOrAbove(offset) : .whole
        }
        return containsFrame(value) || projectedOrigin(of: value, in: state) != nil ? .whole : nil
    }

    private static func projectionResultOrigin(container: AbstractValue, before: State) -> ProjectedFrameOrigin? {
        var origin = projectionSourceOrigin(container, in: before)
        guard case .frame(let start) = container else { return origin }
        let (end, overflow) = start.addingReportingOverflow(8)
        guard !overflow else { return .whole }
        let word = FrameMemoryEffect(.finite(lower: start, upper: end), arithmetic: .checked)
        for (offset, value) in before.frame {
            let width: Int64
            if case .immediate(let bytes)? = before.frame[offset, .width], let known = Int64(exactly: bytes), known > 0 {
                width = known
            } else { width = Int64.max }
            guard word.mayInvalidate(FrameMemoryExtent(start: offset, bytes: width)),
                  let payload = projectionSourceOrigin(value, in: before) else { continue }
            let captured: ProjectedFrameOrigin
            if offset == start && width == 8, case .atOrAbove(let base) = payload {
                // (16 + mask) & ~mask is at least 16. The first word is the
                // box header's address, not the payload address itself.
                let (lower, overflow) = base.addingReportingOverflow(16)
                captured = overflow ? .whole : .atOrAbove(lower)
            } else { captured = .whole }
            origin = origin?.union(captured) ?? captured
        }
        return origin
    }

    static func containsFrame(_ value: AbstractValue) -> Bool {
        switch value {
        case .frame: return true
        case .binary(_, let lhs, let rhs): return containsFrame(lhs) || containsFrame(rhs)
        case .unary(_, let operand): return containsFrame(operand)
        case .select(let condition, let whenTrue, let whenFalse):
            return containsFrame(condition) || containsFrame(whenTrue) || containsFrame(whenFalse)
        case .aggregate(let values): return values.contains(where: containsFrame)
        default: return false
        }
    }

    /// The frame offset a dynamic allocation hangs below: `frame(k) - n` for
    /// a non-constant n, then any offsets within the block.
    private static func allocationBase(_ value: AbstractValue) -> Int64? {
        switch value {
        case .binary(.subtract, .frame(let base), let size):
            if case .immediate = size { return nil }
            return containsFrame(size) ? nil : base
        case .binary(.add, let lhs, let rhs), .binary(.subtract, let lhs, let rhs):
            return containsFrame(rhs) ? nil : allocationBase(lhs)
        default:
            return nil
        }
    }

    private static func markFrameEscape(_ value: AbstractValue, into registers: inout State) {
        guard containsFrame(value) else { return }
        if case .frame(let offset) = value {
            registers[.frameEscaped(offset)] = .immediate(1)
        } else if let base = allocationBase(value), registers[.frameDynamic(base)] != nil {
            registers[.frameBelow(base)] = .immediate(1)
        } else {
            registers[frameEscapeAllKey] = .immediate(1)
        }
    }

    /// Forget every frame fact an escaped address can reach. A forgotten slot
    /// that held a frame address still holds it in memory, so that address
    /// escapes too, until nothing new escapes.
    private static func forgetEscapedFrame(in registers: inout State, evidence: TraceLayoutEvidence) {
        var seen = -1
        while true {
            let markers = registers.keys.filter(isEscapeMarker).count
            guard markers != seen else { return }
            seen = markers
            guard let reach = escapedReach(registers, evidence: evidence) else { return }
            forgetFrame(in: &registers, effect: reach)
        }
    }

    /// The write footprint of the durable escape markers; nil when no
    /// frame address has escaped. Only register-save evidence bounds it.
    private static func escapedReach(_ registers: State, evidence: TraceLayoutEvidence) -> FrameMemoryEffect? {
        let effect = registers.reach.effect(using: evidence, arithmetic: .wrapping)
        // Dynamic-only/allocation evidence does not escape any frame region.
        return effect.isEmpty ? nil : effect
    }

    /// Forget the frame facts the effect may reach. A forgotten frame
    /// address is still in memory: it escapes.
    private static func forgetFrame(in registers: inout State, effect: FrameMemoryEffect) {
        var lost: [AbstractValue] = []
        registers.frame.forget(effect, removing: [.value, .width, .outgoing]) { lost.append($0) }
        for value in lost { markEscape(value, into: &registers) }
    }

    /// Forget facts in storage the next unproved callee can allocate or reuse.
    /// Without an exact call-time sp, no tracked frame extent is proved above
    /// that boundary. The shared owner preserves MAY reach of forgotten values.
    private static func forgetCalleeStack(in registers: inout State) {
        let boundary: Int64?
        if case .frame(let top)? = registers[.sp] {
            boundary = top
        } else {
            boundary = probedAllocationBase(registers)
        }
        forgetFrame(in: &registers, effect: .calleeStack(below: boundary))
    }

    /// The frame offset k a probed allocation hangs below. The marker lives
    /// only while sp holds the value it moved to (any other write to sp
    /// drops it), and each allocation in its chain moved sp down from the
    /// last, so the callee stack starts below k.
    private static func probedAllocationBase(_ registers: State) -> Int64? {
        registers[.probedAllocation].flatMap(chainBase)
    }

    /// The frame offset under a chain of subtractions from it.
    private static func chainBase(_ allocation: AbstractValue) -> Int64? {
        var value = allocation
        while case .binary(.subtract, let inner, _) = value { value = inner }
        guard case .frame(let base) = value else { return nil }
        return base
    }

    /// Track `___chkstk_darwin`'s proof. Its return proves `sp - x9` is a
    /// valid downward allocation, so sp moving from exact `frame(k)`, or
    /// from a proven allocation below it, to that less the probed x9 or its
    /// 16-byte rounding allocates below k. A memory write can change what a
    /// reload of the size reads, so it ends the proof; any other write to
    /// sp ends the allocation's.
    private static func noteProbedAllocation(_ insn: Instruction, spBefore: AbstractValue?,
                                             storesOnlyToOwnFrame: Bool = false,
                                             summaryProven: Bool = false,
                                             into registers: inout State) {
        // A store to an unescaped slot of this frame cannot change what the
        // size was read from (Swift spills the new sp before moving it:
        // `stur x9, [x29, #-0xb0]; mov sp, x9`).
        if registers[.probedSize] != nil, mayWriteMemory(insn), !storesOnlyToOwnFrame { registers[.probedSize] = nil }
        let sp = registers[.sp]
        guard sp != spBefore else { return }
        let previous = registers[.probedAllocation]
        if previous != nil { registers[.probedAllocation] = nil }
        // sp moved from itself by a constant (outgoing stack arguments pushed
        // below a probed allocation, `sub sp, sp, #0x20` or `str x8, [sp,
        // #-0x10]!`) still hangs below the allocation's base when its value
        // does: a pop that folds back to the allocation, or a push below it.
        // A pop past what was pushed folds to no subtraction chain and ends
        // the proof (every size may be zero).
        if let previous, spBefore == previous, shiftsStackPointerByConstant(insn), let shifted = sp {
            let now = foldingPop(shifted)
            // A shift of `previous`, or a fold back into it, walks to its base.
            if let base = chainBase(now) {
                registers[.sp] = now
                registers[.probedAllocation] = rebasedIfDeep(now, base: base, into: &registers)
                return
            }
        }
        guard let spBefore, case .binary(.subtract, spBefore, let size)? = sp else { return }
        // The probed size, or a size the tracer holds only as unknown at a
        // move the function's preservation summary proves (it names sizes by
        // their loads): `ldr x8, [x0]; ldr x8, [x8, #0x80]; ldur x8, [x8,
        // #-0x8]; ldr x8, [x8, #0x40]` in an unnamed body, whose x0 is no
        // argument the tracer knows.
        let probedMatch = registers[.probedSize].map { size == $0 || size == roundedTo16($0) } ?? false
        guard probedMatch || (summaryProven && !containsFrame(size)) else { return }
        if case .frame = spBefore {} else if spBefore != previous { return }
        // Each allocation in a chain nests sp one subtraction deeper, and the
        // arithmetic depth limit made the seventh unknown (one GoodLinks
        // function makes seven, one per keyed container). A deep chain
        // is rebased to "some amount below its base", which names no size
        // and keeps the base the proof needs.
        // The register sp was moved from holds the buffer's address, and
        // the function reaches the buffer through it from here on. sp
        // keeps its arithmetic, which the next allocation is proven from.
        // Unoptimized code spills the address first (`stur x4, [x29,
        // #-0xb0]; mov sp, x4`), so a frame word that holds it is renamed
        // with the registers.
        if let allocated = sp {
            for (location, value) in registers where value == allocated {
                switch location {
                case .x, .stack: registers[location] = .stackBuffer(insn.address)
                default: break
                }
            }
        }
        guard let current = sp, let base = chainBase(current) else {
            registers[.probedAllocation] = sp
            return
        }
        registers[.probedAllocation] = rebasedIfDeep(current, base: base, into: &registers)
    }

    /// A deep allocation sp rebased to "some amount below its base", which
    /// names no size: the value sp and the allocation marker then hold.
    /// A push of outgoing stack arguments that brings sp to that depth keeps
    /// its constant (`frame(base) - ? - c`), so its pop still folds back.
    private static func rebasedIfDeep(_ value: AbstractValue, base: Int64, into registers: inout State) -> AbstractValue {
        guard expressionDepth(value) >= allocationChainDepth else { return value }
        var rebased = AbstractValue.binary(.subtract, .frame(base), .unknown)
        if case .binary(.subtract, _, .immediate(let pushed)) = value { rebased = .binary(.subtract, rebased, .immediate(pushed)) }
        registers[.sp] = rebased
        return rebased
    }

    /// `(x - c) + d`, the pop of a push, as the same value without the pair:
    /// x when c == d, `x - (c - d)` when c > d. Exact in wrapping arithmetic.
    private static func foldingPop(_ value: AbstractValue) -> AbstractValue {
        guard case .binary(.add, .binary(.subtract, let inner, .immediate(let pushed)), .immediate(let popped)) = value,
              pushed >= popped
        else { return value }
        return pushed == popped ? inner : .binary(.subtract, inner, .immediate(pushed - popped))
    }

    /// `add`/`sub sp, sp, #imm`, or a pre- or post-indexed access through sp.
    private static func shiftsStackPointerByConstant(_ insn: Instruction) -> Bool {
        guard let detail = insn.detail else { return false }
        if detail.writeback || detail.postIndex {
            return detail.operands.contains { info in
                if case .memory(let base?, _, _) = info.operand { return base.kind == .stackPointer }
                return false
            }
        }
        guard detail.id == AARCH64_INS_ADD || detail.id == AARCH64_INS_SUB, detail.operands.count == 3,
              detail.operands[0].operand.register?.kind == .stackPointer,
              detail.operands[1].operand.register?.kind == .stackPointer
        else { return false }
        return detail.operands[2].shiftedImmediate != nil
    }

    /// The depth at which a chain of probed allocations rebases sp, below
    /// the arithmetic depth limit an operand must stay under (8).
    private static let allocationChainDepth = 6

    /// The zero edge of a block's closing `cbz`/`cbnz` (`ZeroEdge`).
    struct ZeroEdge: Equatable {
        let register: String
        let slot: Int64
        let successor: UInt64
    }

    /// The registers a block has spilled to exact frame slots as of `insn`,
    /// register to slot: a plain 64-bit `str`/`stur` of a general register
    /// adds one; a write of the register, a store that may overlap its slot,
    /// a store of unknown extent, or a call ends it. Each slot's word is then
    /// its register's, which edge refinement relies on. Read before `insn`'s
    /// transfer, so its address is the one it stores to.
    private func nextSpills(
        _ insn: Instruction, after spills: [String: Int64], in registers: State
    ) -> [String: Int64] {
        guard let detail = insn.detail, insn.controlFlow != .call else { return [:] }
        let written = detail.writtenRegisterKeys
        var current = spills.filter { !written.contains($0.key) }
        guard Self.mayWriteMemory(insn) else { return current }
        guard !detail.writeback, !detail.postIndex,
              case .stackSlot(let key)? = memoryTarget(detail, in: registers),
              let start = Self.stackOffset(from: key), let bytes = Self.accessBytes(detail)
        else { return [:] }
        current = current.filter { _, slot in !(start < slot &+ 8 && slot < start &+ Int64(bytes)) }
        if detail.id == AARCH64_INS_STR || detail.id == AARCH64_INS_STUR, bytes == 8,
           let source = detail.operands.first?.operand.register, source.kind == .gpr, source.widthBits == 64 {
            current[source.key] = start
        }
        return current
    }

    /// The edge on which a block's closing 64-bit `cbz`/`cbnz` finds
    /// `register` zero: the target of a `cbz`, the fallthrough of a `cbnz`.
    /// None when both edges reach the same block.
    private static func zeroEdge(of block: BasicBlock, spills: [String: Int64]) -> ZeroEdge? {
        guard let last = block.instructions.last, let detail = last.detail,
              detail.id == AARCH64_INS_CBZ || detail.id == AARCH64_INS_CBNZ,
              let tested = detail.operands.first?.operand.register, tested.kind == .gpr,
              tested.widthBits == 64, let slot = spills[tested.key], let target = last.branchTarget
        else { return nil }
        let register = tested.key
        let next = last.address &+ 4
        guard target != next else { return nil }
        return ZeroEdge(register: register, slot: slot,
                        successor: detail.id == AARCH64_INS_CBZ ? target : next)
    }

    /// The error edge of a block's closing `cbz`/`cbnz` on x21, for the
    /// call whose flag or error that x21 is.
    struct ErrorEdge: Equatable {
        /// What the callee did not produce on this edge: the call's
        /// result, or the awaited one.
        let result: AbstractValue
        let successor: UInt64
        /// The call whose left-over x21 the test reads, for a callee whose
        /// signature does not say it throws a typed error: a vtable slot, a
        /// witness or a closure has no name at all where the tracer runs.
        /// The edge then holds only in a state whose x21 is what that call
        /// left over an armed zero (`callLeftError`). Nil for a callee
        /// whose signature throws a typed error: its edge always holds.
        var armedCall: UInt64? = nil
    }

    /// Whether `edge` is an error edge in `state`, the state its block ends
    /// in. x21 was zero going into the call and is not zero on this edge,
    /// so the callee wrote it: it threw, typed or not, and made no result.
    /// `viaClass(g, n) { do { return try g.read(n) } catch { note(error) }
    /// }` calls `read` through its vtable slot and read `let r0 =
    /// Gauge.read(self: arg0, arg1)` then `note(r0)`, the thrown error
    /// named as the result. An x21 that is anything else (never armed, or
    /// a named callee's own error) proves nothing here, and the edge is
    /// left as it was.
    static func errorEdgeHolds(_ edge: ErrorEdge, in state: State) -> Bool {
        guard let site = edge.armedCall else { return true }
        return state[.x(21)] == .callLeftError(site)
    }

    /// The conditional branch on which an await-return funclet separates
    /// its awaited callee's two outcomes, and the address the thrown one
    /// continues at: a 64-bit `cbz`/`cbnz` of x20 that closes the
    /// straight line from the funclet's first instruction, with nothing
    /// in that line writing x20 and no branch of the funclet landing in
    /// it. x20 there is still the flag the funclet was entered with. Nil
    /// for any other shape (a `csel` on x20, a spill and reload): the
    /// outcomes are not separated, and the awaited value is not seeded.
    static func awaitOutcomeBranch(in instructions: [Instruction]) -> (branch: UInt64, thrown: UInt64)? {
        let targets = Set(instructions.compactMap(\.branchTarget))
        for insn in instructions {
            guard let detail = insn.detail, !targets.contains(insn.address) else { return nil }
            switch insn.controlFlow {
            case nil, .sequential?, .call?:
                if detail.writtenRegisterKeys.contains("x20") { return nil }
            case .conditionalBranch?:
                guard detail.id == AARCH64_INS_CBZ || detail.id == AARCH64_INS_CBNZ,
                      let tested = detail.operands.first?.operand.register,
                      tested.widthBits == 64, tested.key == "x20", let target = insn.branchTarget
                else { return nil }
                let next = insn.address &+ 4
                guard target != next else { return nil }
                return (insn.address, detail.id == AARCH64_INS_CBNZ ? target : next)
            default:
                return nil
            }
        }
        return nil
    }

    /// The edge on which a block's closing 64-bit `cbz`/`cbnz` finds x21
    /// set by the block's last call, where that call is to a function whose
    /// signature throws a typed error: the target of a `cbnz`, the
    /// fallthrough of a `cbz`. On that edge the callee produced no result:
    /// x0 is the error where both the result and the error are direct
    /// (swift/lib/IRGen/GenCall.cpp, `combineResultAndTypedErrorType`: the
    /// error shares the result's integer registers) and undefined where
    /// either is indirect (`hasIndirectTypedErrorResultSlot`). A callee
    /// with any other signature, or none, has the edge on condition
    /// (`ErrorEdge.armedCall`). None when anything but that call may have
    /// written x21 since, when the callee is proven not to throw, or when
    /// both edges reach the same block.
    private static func errorEdge(of block: BasicBlock, facts: FunctionFacts) -> ErrorEdge? {
        guard let last = block.instructions.last, let detail = last.detail,
              detail.id == AARCH64_INS_CBZ || detail.id == AARCH64_INS_CBNZ,
              let tested = detail.operands.first?.operand.register, tested.kind == .gpr,
              tested.widthBits == 64, tested.key == "x21", let target = last.branchTarget
        else { return nil }
        let next = last.address &+ 4
        guard target != next else { return nil }
        for insn in block.instructions.dropLast().reversed() {
            if insn.controlFlow == .call {
                let call = facts.call(insn)
                guard !call.provablyDoesNotThrow else { return nil }
                let successor = detail.id == AARCH64_INS_CBNZ ? target : next
                if call.throwsTypedError { return ErrorEdge(result: .callResult(insn.address), successor: successor) }
                // Any other callee: the edge is its error edge only where
                // x21 is what this call left over an armed zero, which the
                // state says (`errorEdgeHolds`).
                return ErrorEdge(result: .callResult(insn.address), successor: successor, armedCall: insn.address)
            }
            guard let written = insn.detail?.writtenRegisterKeys, !written.contains("x21") else { return nil }
        }
        return nil
    }

    /// A predecessor's state along one edge: on its zero edge, the tested
    /// register and the slot it was spilled to are both zero; on its error
    /// edge, nothing is the call's result, in a register or spilled.
    private static func refined(
        _ state: State, along edge: ZeroEdge?, error: ErrorEdge?, to successor: UInt64
    ) -> State {
        let onErrorEdge = error.map { $0.successor == successor && errorEdgeHolds($0, in: state) } ?? false
        let zeroRegister = edge.flatMap { $0.successor == successor ? Location(key: $0.register) : nil }
        guard onErrorEdge || zeroRegister != nil else { return state }
        var refined = state
        if onErrorEdge, let error {
            for key in state.compactMap({ key, value in contains(error.result, in: value) ? key : nil }) {
                refined[key] = nil
            }
        }
        guard let edge, let register = zeroRegister else { return refined }
        refined[register] = .immediate(0)
        refined[.stack(edge.slot)] = .immediate(0)
        return refined
    }

    /// `(n + 15) & ~15` as the tracer spells it.
    private static func roundedTo16(_ value: AbstractValue) -> AbstractValue {
        .binary(.bitAnd, .binary(.add, value, .immediate(15)), .immediate(~UInt64(15)))
    }

    /// A store, an atomic, or an instruction without detail.
    private static func mayWriteMemory(_ insn: Instruction) -> Bool {
        guard insn.detail != nil else { return true }
        let mnemonic = insn.text.prefix { !$0.isWhitespace }
        return mnemonic.hasPrefix("st") || mnemonic.hasPrefix("swp") || mnemonic.hasPrefix("cas")
            || ["ldadd", "ldclr", "ldeor", "ldset", "ldsmax", "ldsmin", "ldumax", "ldumin"]
                .contains { mnemonic.hasPrefix($0) }
    }

    /// Entry-provenance pointers predate this function's private allocation.
    /// That does not exclude caller-owned slots at positive frame offsets.
    private func predatesPrivateFrame(_ value: AbstractValue?) -> Bool {
        switch value {
        case .argumentField(let argument, _)?:
            // HFA/by-value fields are entry snapshots. A mutable class field
            // can instead contain an address created in this function.
            return argumentObjectFields[argument] == nil
        case .argument?, .selfPointer?, .selfField?, .indirectResultPointer?,
             .indirectResultField?, .asyncContext?, .asyncCalleeContext?:
            return true
        default:
            return false
        }
    }

    /// A memory write's effect on frame facts, before the write is applied.
    /// A frame address stored anywhere but an exactly tracked frame slot
    /// escapes. A write whose frame extent the tracer cannot bound forgets
    /// what it may reach; a write through a pointer of unknown origin forgets
    /// every escaped region. Exact `str`/`stp`-family stores to a frame slot
    /// are left to `apply`, which models them.
    /// Returns whether a register operand read as a value held a frame
    /// address or a context pointer (the caller checks the result kept it).
    private func noteFrameMemoryWrite(
        _ insn: Instruction, into registers: inout State, frame: FrameLayout
    ) -> (frame: Bool, context: Bool) {
        guard let detail = insn.detail else { return (false, false) }
        var memory: (base: PhysReg?, index: PhysReg?, displacement: Int64)?
        for info in detail.operands {
            if case .memory(let base, let index, let displacement) = info.operand {
                memory = (base, index, detail.postIndex ? 0 : displacement)
            }
        }
        // Register operands only: a memory operand's base and index are
        // addresses, carried inside it.
        let inputKeys = detail.operands.lazy.compactMap { info -> Location? in
            guard let register = info.operand.register, register.kind != .zero, info.isRead || info.access == 0
            else { return nil }
            return Location(register)
        }
        // Snapshot selected register values, not all State components. Retain
        // each input independently for escape transactions below.
        let valueInputs = registers.registerFacts.selected(inputKeys).lazy.compactMap { $0.value }
        let reads = (frame: registers.registerFacts.containsSelected(inputKeys) { _, value in
                         value.map { Self.containsFrame($0) || Self.projectedOrigin(of: $0, in: registers) != nil } ?? false
                     }, context: valueInputs.contains(where: Self.containsContext))
        guard let memory, !Self.readOnlyMemoryIDs.contains(detail.id.rawValue) else { return reads }
        let target = memoryTarget(detail, in: registers)
        let modelledSlot: Bool = if case .stackSlot? = target {
            Self.modelledStackStoreIDs.contains(detail.id.rawValue)
        } else { false }
        // A tracked slot keeps a stored frame address in view, unless the
        // slot itself is reachable through an escaped address.
        var tracked = false
        if modelledSlot, case .stackSlot(let key)? = target, let start = Self.stackOffset(from: key) {
            let bytes = Int64(Self.accessBytes(detail) ?? 8)
            tracked = !(Self.escapedReach(registers, evidence: frame.escapeEvidence)?.mayInvalidate(
                FrameMemoryExtent(start: start, bytes: bytes)) ?? false)
        }
        // A context pointer stored into a context slot by a full-width store
        // stays followed (`.contextSlot`, the callee's parent header): that is how
        // -Onone spills it and how an await links the callee to its parent.
        let contextSlotStore: Bool = switch target {
        case .asyncSlot?, .asyncCalleeSlot?:
            [AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STP].contains(detail.id)
                && detail.operands.filter({ $0.operand.register != nil }).allSatisfy(Self.isFullWidthGPR)
        default: false
        }
        if !tracked {
            for value in valueInputs {
                if contextSlotStore { Self.markFrameEscape(value, into: &registers) } else { Self.markEscape(value, into: &registers) }
            }
        }
        switch target {
        case .stackSlot(let key)?:
            guard !modelledSlot, let start = Self.stackOffset(from: key) else { break }
            let bytes = Self.accessBytes(detail).map(Int64.init)
            let region: FrameMemoryEffect.Region = bytes.map {
                .finite(lower: start, upper: start &+ $0)
            } ?? .atOrAbove(start)
            Self.forgetFrame(in: &registers, effect: FrameMemoryEffect([region], arithmetic: .wrapping))
        case .absolute?, .selfField?, .vtableMethod?, .arrayElement?, .resultSlot?, .asyncSlot?, .asyncCalleeSlot?:
            // Entry self, result and context pointers can name storage in
            // the caller's frame. Their address-space tags are not proof
            // of disjointness from positive entry-relative coordinates.
            Self.forgetCallerOwnedFrame(into: &registers)
        // A store through a loaded pointer is the untracked store it was
        // before loads through one were named.
        case nil, .throughStaticPointer?, .throughValue?:
            let base = memory.base.flatMap { registers[Location($0)] }
            let indexed = memory.index != nil
            if let base, let origin = Self.projectedOrigin(of: base, in: registers) {
                let writes = !indexed && memory.displacement == 0 && (Self.accessBytes(detail) ?? 0) > 0
                    ? origin.writeEffect : ProjectedFrameOrigin.whole.writeEffect
                Self.forgetFrame(in: &registers, effect: writes)
            }
            if let base, Self.containsFrame(base) {
                // Inside a dynamic allocation below k, a write at a constant
                // displacement stays below k plus its extent.
                if !indexed, let allocation = Self.allocationBase(base),
                   registers[.frameDynamic(allocation)] != nil,
                   let bytes = Self.accessBytes(detail) {
                    let limit = allocation &+ max(memory.displacement, 0) &+ Int64(bytes)
                    Self.forgetFrame(in: &registers, effect: FrameMemoryEffect([.startsBelow(limit)], arithmetic: .wrapping))
                } else {
                    Self.forgetFrame(in: &registers, effect: FrameMemoryEffect(arithmetic: .wrapping, everything: true))
                }
            } else {
                Self.forgetCallerOwnedFrame(into: &registers)
                if !(predatesPrivateFrame(base) && !indexed) {
                    Self.forgetEscapedFrame(in: &registers, evidence: frame.escapeEvidence)
                }
            }
        }
        return (false, false)
    }

    /// Whether a call reads nothing from the outgoing stack area: a runtime
    /// entry point of known C arity up to eight, or a non-generic Swift
    /// function whose parameters fit in eight registers. A scalar takes one,
    /// a `String` two, anything else at most four (a larger loadable value
    /// travels by reference).
    private static func passesNoStackArguments(_ callee: String, namedABIContract: Bool) -> Bool {
        if let arity = DisassembledFunction.knownCArity(of: callee, namedABIContract: namedABIContract) { return arity <= 8 }
        guard let signature = DisassembledFunction.splitSignature(callee), !signature.isAsync,
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head),
              !signature.head[..<range.lowerBound].contains("<")
        else { return false }
        let scalars: Set<String> = ["Swift.Int", "Swift.UInt", "Swift.Int64", "Swift.UInt64", "Swift.Int32",
            "Swift.UInt32", "Swift.Int16", "Swift.UInt16", "Swift.Int8", "Swift.UInt8", "Swift.Bool",
            "Swift.Double", "Swift.Float", "Builtin.Word", "Builtin.Int1", "Builtin.Int64", "Builtin.RawPointer"]
        let registers = DisassembledFunction.splitTopLevelArguments(signature.head[range]).reduce(0) { total, parameter in
            var type = parameter.trimmingCharacters(in: .whitespaces)
            if let colon = type.range(of: ": ") { type = String(type[colon.upperBound...]) }
            if type.hasPrefix("inout ") { return total + 1 }
            return total + (scalars.contains(type) ? 1 : type == "Swift.String" ? 2 : 4)
        }
        return registers <= 8
    }

    /// What a callee entered at `base` may read as stack arguments: every
    /// frame word stored since the last call (`.outgoing`) at or above
    /// `base` and below the prologue's register save area, in offset order.
    /// The save area ends them: the arguments run upward from sp without a
    /// gap in bytes, and a register saved on entry is not one. They begin
    /// at sp: after that first word the rest need not be contiguous, 8-byte
    /// aligned to sp, or few. Words below
    /// `base` are the callee's own stack (`forgetCalleeStack`).
    private static func possibleStackArguments(
        from base: Int64, in registers: State, saveSlots: Set<Int64>
    ) -> [AbstractValue] {
        let end = saveSlots.lazy.filter { $0 >= base }.min()
        var words: [(offset: Int64, value: AbstractValue)] = []
        for component in registers.frame.components where component.field == .outgoing {
            guard component.offset >= base, end.map({ component.offset < $0 }) ?? true else { continue }
            words.append((component.offset, component.value))
        }
        // The first stack argument is at sp. With nothing stored there, a
        // word further up is this frame's own local, not an argument.
        guard words.contains(where: { $0.offset == base }) else { return [] }
        return words.sorted { $0.offset < $1.offset }.map(\.value)
    }

    /// The stores `apply` writes into a frame slot exactly.
    private static let modelledStackStoreIDs: Set<UInt32> = Set([
        AARCH64_INS_STR, AARCH64_INS_STUR, AARCH64_INS_STRB, AARCH64_INS_STURB,
        AARCH64_INS_STRH, AARCH64_INS_STURH, AARCH64_INS_STP, AARCH64_INS_STNP,
    ].map(\.rawValue))

    /// Apply a writeback/post-index memory operand's effect on its base register.
    /// `writeback`/`postIndex` are flags from the decoder — the old path sniffed
    /// for a trailing `!` in the operand text.
    private func applyWriteback(_ detail: StructuredInsn, into registers: inout State) {
        guard detail.writeback,
              let operand = detail.operands.first(where: { $0.operand.isMemory }),
              case .memory(let base, _, let displacement) = operand.operand,
              let base
        else { return }
        // Pre-index: the displacement is in the memory operand. Post-index: it is
        // a separate trailing immediate, and mem.disp is 0.
        let delta = detail.postIndex
            ? (detail.operands.last?.operand.immediateValue ?? 0)
            : displacement
        switch registers[Location(base)] {
        case .frame(let offset):
            registers[Location(base)] = .frame(FrameCoordinatePlanner.exactWriteback(offset, delta: delta))
        case .address(let address): registers[Location(base)] = .address(address &+ UInt64(bitPattern: delta))
        // sp inside a dynamic allocation moves by the constant: the push of
        // outgoing stack arguments (`str x8, [sp, #-0x10]!`) and its pop.
        case let value? where base.kind == .stackPointer && Self.chainBase(value) != nil && delta != Int64.min:
            registers[Location(base)] = expression(
                delta < 0 ? .subtract : .add, value, .immediate(UInt64(delta.magnitude)))
        // A loop pass's placeholder for a pointer register at the top of a
        // lap: `ldr x10, [x8], #8` leaves x8 eight bytes on.
        case .local(let id)? where id >= Self.registerPlaceholderBase && delta != Int64.min:
            registers[Location(base)] = expression(
                delta < 0 ? .subtract : .add, .local(id), .immediate(UInt64(delta.magnitude)))
        // A pre-indexed block-header store advances a copy of the current
        // async context in an outgoing argument register. Carry that address
        // to the Objective-C send. Callee-saved registers such as x20 can
        // hold an indirect result buffer across an unrelated call; publishing
        // their context alias would discard the ResumeParent return fact.
        case .asyncContext? where delta > 0 && base.kind == .gpr && (0...7).contains(base.number):
            registers[Location(base)] = expression(.add, .asyncContext, .immediate(UInt64(delta)))
        default: registers[Location(base)] = .unknown
        }
    }

    // MARK: - Helpers

    static func trimTrailingUnknown(_ values: [AbstractValue]) -> [AbstractValue]? {
        guard let last = values.lastIndex(where: { $0 != .unknown }) else { return nil }
        return Array(values[0...last])
    }

    func testExpression(
        _ op: AbstractBinaryOperator, _ lhs: AbstractValue, _ rhs: AbstractValue
    ) -> AbstractValue {
        expression(op, lhs, rhs)
    }
}

/// The registers `ValueTracer.write` touched during one instruction's
/// transfer, kept only while a probe checks that every write was modelled.
final class TracerWriteLog: @unchecked Sendable {
    @TaskLocal static var current: TracerWriteLog?
    var keys = Set<String>()
}
