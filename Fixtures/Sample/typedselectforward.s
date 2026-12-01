// Authored bodies for typedselectforward.swift, each
// `(Swift.Int) throws(TypedSelectForward.Fault) -> Swift.Int` but
// sideBit. Fault's tags are low 0, mid 1, high 2. rawFlag, unmasked and
// sideBit forward their callee's outcome in shapes the compiler does not
// emit here; every other one breaks a single half of the proof and must
// keep its unresolved exit.
.text
.p2align 2

.macro ENTER
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    mov x19, x0
.endm
.macro LEAVE
    ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret
.endm

// rawFlag: x21 is left as pick set it. Throws what pick throws, otherwise
// returns pick(x) + 1.
.globl _$s18TypedSelectForward7rawFlagyS2iAA5FaultOYKF
_$s18TypedSelectForward7rawFlagyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    and x9, x0, #0xff
    cmp x21, #0
    csinc x0, x9, x0, ne
    LEAVE

// unmasked: the error's x0 is handed on as it came. Throws what pick
// throws, otherwise returns pick(x) + 1.
.globl _$s18TypedSelectForward8unmaskedyS2iAA5FaultOYKF
_$s18TypedSelectForward8unmaskedyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x0, x0, ne
    LEAVE

// mismatched: x0 is selected on the flag, x21 on x. With x == 0 and a
// throw the flag is kept, but with x != 0 it is set whatever pick did:
// the exit does not throw exactly when pick threw.
.globl _$s18TypedSelectForward10mismatchedyS2iAA5FaultOYKF
_$s18TypedSelectForward10mismatchedyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csinc x0, x9, x0, ne
    cmp x19, #0
    csel x21, x21, x8, eq
    LEAVE

// staleFlags: a second compare sits between the flag's and the selects,
// so both select on x == 5 and neither on the flag.
.globl _$s18TypedSelectForward10staleFlagsyS2iAA5FaultOYKF
_$s18TypedSelectForward10staleFlagsyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    cmp x19, #5
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// joined: x == 0 skips the call and reaches the same selects. On that
// path x21 and x0 are the entry's, not pick's.
.globl _$s18TypedSelectForward6joinedyS2iAA5FaultOYKF
_$s18TypedSelectForward6joinedyS2iAA5FaultOYKF:
    ENTER
    cbz x19, 1f
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
1:
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// otherOrigin: where pick threw, x0 is count(x), not pick's error: the
// tag it throws is whatever count returned.
.globl _$s18TypedSelectForward11otherOriginyS2iAA5FaultOYKF
_$s18TypedSelectForward11otherOriginyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward5countyS2iF
    mov x20, x0
    mov x0, x19
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x20, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// narrowMask: one bit of a three-case tag. pick's .high (2) leaves as
// .low (0): a different error.
.globl _$s18TypedSelectForward10narrowMaskyS2iAA5FaultOYKF
_$s18TypedSelectForward10narrowMaskyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0x1
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// gappedMask: the byte without its low bit. pick's .mid (1) would leave
// as .low (0); the mask is no run of low bits.
.globl _$s18TypedSelectForward10gappedMaskyS2iAA5FaultOYKF
_$s18TypedSelectForward10gappedMaskyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xfe
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// sideBit: `(Swift.Int) throws(TypedSelectForward.Side) -> Swift.Int`.
// One bit holds both of Side's tags, so the mask keeps the error whole.
// Throws what pickSide throws, otherwise returns pickSide(x) + 1.
.globl _$s18TypedSelectForward7sideBityS2iAA4SideOYKF
_$s18TypedSelectForward7sideBityS2iAA4SideOYKF:
    ENTER
    bl _$s18TypedSelectForward8pickSideyS2iAA0E0OYKF
    mov w8, #1
    and x9, x0, #0x1
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// otherType: the callee throws Other, this function Fault. The tag is
// reused across two types: Other.c leaves as Fault.high, a conversion.
.globl _$s18TypedSelectForward9otherTypeyS2iAA5FaultOYKF
_$s18TypedSelectForward9otherTypeyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward9pickOtheryS2iAA0E0OYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// bigCallee: pickBig returns through x8 and throws through the buffer in
// x1, so its x0 at a throw is undefined, not its error.
.globl _$s18TypedSelectForward9bigCalleeyS2iAA5FaultOYKF
_$s18TypedSelectForward9bigCalleeyS2iAA5FaultOYKF:
    ENTER
    sub sp, sp, #64
    mov x8, sp
    add x1, sp, #48
    bl _$s18TypedSelectForward7pickBigyAA0E0VSiAA5FaultOYKF
    add sp, sp, #64
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// unarmed: the first pick's flag is never tested, so x21 going into the
// second may already be set: a second pick that returns leaves the first
// one's flag, and the exit throws though the call it names did not.
.globl _$s18TypedSelectForward7unarmedyS2iAA5FaultOYKF
_$s18TypedSelectForward7unarmedyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov x0, x19
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// asyncCallee: pickAsync is async, and hands its error to a resume
// function. Called like this its x0 and x21 follow no rule read here.
.globl _$s18TypedSelectForward11asyncCalleeyS2iAA5FaultOYKF
_$s18TypedSelectForward11asyncCalleeyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward9pickAsyncyS2iYaAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// mergedCallee: the callee is a merged function, whose entry need not
// follow the signature printed after `merged`.
_$s18TypedSelectForward4pickyS2iAA5FaultOYKFTm:
    b _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
.globl _$s18TypedSelectForward12mergedCalleeyS2iAA5FaultOYKF
_$s18TypedSelectForward12mergedCalleeyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKFTm
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// doubleResult: `(Swift.Int) throws(TypedSelectForward.Fault) ->
// Swift.Double`. The result leaves in d0, so x0 where pick returned is
// not what this function returns.
.globl _$s18TypedSelectForward12doubleResultySdSiAA5FaultOYKF
_$s18TypedSelectForward12doubleResultySdSiAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    scvtf d0, x0
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE

// opaqueExit: x == 0 leaves through a register, an exit no error proof
// follows; the other path is the forward's own shape.
.globl _$s18TypedSelectForward10opaqueExityS2iAA5FaultOYKF
_$s18TypedSelectForward10opaqueExityS2iAA5FaultOYKF:
    ENTER
    cbz x19, 1f
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x21, x8, eq
    csinc x0, x9, x0, ne
    LEAVE
1:
    adrp x16, _$s18TypedSelectForward4pickyS2iAA5FaultOYKF@PAGE
    add x16, x16, _$s18TypedSelectForward4pickyS2iAA5FaultOYKF@PAGEOFF
    ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    br x16

// flagBothWays: x21 is set where pick returned and kept where it threw:
// non-zero on both, so the exit always throws.
.globl _$s18TypedSelectForward12flagBothWaysyS2iAA5FaultOYKF
_$s18TypedSelectForward12flagBothWaysyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    mov w8, #1
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, x8, x21, eq
    csinc x0, x9, x0, ne
    LEAVE

// swallowed: x21 is cleared where pick threw, so the exit never throws.
.globl _$s18TypedSelectForward9swallowedyS2iAA5FaultOYKF
_$s18TypedSelectForward9swallowedyS2iAA5FaultOYKF:
    ENTER
    bl _$s18TypedSelectForward4pickyS2iAA5FaultOYKF
    and x9, x0, #0xff
    cmp x21, #0
    csel x21, xzr, x21, ne
    csinc x0, x9, x0, ne
    LEAVE
.subsections_via_symbols
