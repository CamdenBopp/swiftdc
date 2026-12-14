// A call whose result only feeds an overflow test (the shape of a
// -fsanitize=undefined `use(a) + b`): `adds x8, x0, x19; b.vs` sets V
// from cc_use(a) + b. That condition does not read as a comparison, so it
// renders `?`, and the call must still render as a statement. b comes
// from `mrs`, which the tracer does not model, so no traced condition
// names the call and its result is not bound.
// True: if cc_use(a) + b overflows, cc_trap(); return b << 1.
    .text
    .globl _cc_use
    .p2align 2
_cc_use:
    add x0, x0, #1
    ret

    .globl _cc_trap
    .p2align 2
_cc_trap:
    ret

    .globl _cc_overflow
    .p2align 2
_cc_overflow:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mrs x19, TPIDRRO_EL0
    bl _cc_use
    adds x8, x0, x19
    b.vs 1f
2:
    lsl x0, x19, #1
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    ret
1:
    bl _cc_trap
    b 2b
