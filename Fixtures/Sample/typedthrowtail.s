// Authored typed-throwing bodies for two shapes the compiler does not
// reliably emit. The types are typedthrowtail.swift's. Fault's tags are
// low 0, mid 1, high 2.
.text
.p2align 2

// TypedThrowTail.forked(Swift.Bool, Swift.Bool) throws(TypedThrowTail.Fault) -> ()
// One throwing path end that reaches two shared returns with different
// tags: b false returns nothing; b true throws .mid when c is true and
// .high when it is not. The block that sets x21 and tests c is the
// predecessor of both tails, and neither tag is the one it throws.
.globl _$s14TypedThrowTail6forkedyySb_SbtAA5FaultOYKF
_$s14TypedThrowTail6forkedyySb_SbtAA5FaultOYKF:
    tbz w0, #0, 3f
    mov w21, #1
    tbz w1, #0, 2f
1:
    mov w0, #1
    ret
2:
    mov w0, #2
    ret
3:
    tbz w1, #0, 2b
    b 1b

// TypedThrowTail.wideTail(Swift.Int) throws(TypedThrowTail.Fault) -> TypedThrowTail.Big
// A five-word result: x8 is the result buffer, x0 mode, x1 the error
// buffer. mode == 0 throws .high, stored through x1, and joins the
// return's tail, which leaves 1 in x0: the tag of .mid, which is not
// thrown. x0 is undefined to the caller under this convention.
.globl _$s14TypedThrowTail8wideTailyAA3BigVSiAA5FaultOYKF
_$s14TypedThrowTail8wideTailyAA3BigVSiAA5FaultOYKF:
    cbnz x0, 1f
    mov w9, #2
    strb w9, [x1]
    mov w21, #1
    b 2f
1:
    mov x9, #7
    stp x9, x9, [x8]
    stp x9, x9, [x8, #16]
    str x9, [x8, #32]
2:
    mov w0, #1
    ret
.subsections_via_symbols
