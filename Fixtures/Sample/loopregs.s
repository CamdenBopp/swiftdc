// Straight-line loops whose state is in registers. Each loads its count
// from memory, so no counter starts at a constant or an argument and the
// pass that names loop counters leaves it alone.
//
//   lr_sum    s += *p++ while --n: the pointer is x0 and the sum x5, so the
//             sum's update, which reads the pointer, comes first.
//   lr_store  the same with a store in the lap: nothing is claimed.
//   lr_call   the same with a call in the lap: nothing is claimed.
//   lr_swap   x0 and x1 trade values every lap: no order of the two
//             updates reads both before assigning, so nothing is claimed.
//   lr_float  a Double sum in d0: it changes, and is not traced.
//   lr_wide   the sum adds a 32-bit load, which is not traced: x5 = ?.
//   lr_early  leaves on a zero element, not only at a trap: the lap is
//             not straight, and nothing is claimed.
//   lr_below  counts the elements below 10 as unsigned values (`cmp;
//             cinc lo`): the update's test is unsigned, `<ᵁ`, and a
//             plain `<` would count every negative element too.
//   lr_quot   adds each element divided by x3, unsigned (`udiv`): `/`
//             does not say which division, so x5 = ?.
    .text
    .macro count
    ldr x1, [x2]
    mov x5, #0
    .endm

    .globl _lr_sum
    .p2align 2
_lr_sum:
    count
1:  ldr x9, [x0], #8
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ret

    .globl _lr_store
    .p2align 2
_lr_store:
    count
1:  ldr x9, [x0], #8
    add x5, x5, x9
    str x5, [x3]
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ret

    .globl _lr_call
    .p2align 2
_lr_call:
    stp x29, x30, [sp, #-16]!
    count
1:  ldr x9, [x0], #8
    add x5, x5, x9
    bl _lr_ext
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ldp x29, x30, [sp], #16
    ret

    .globl _lr_swap
    .p2align 2
_lr_swap:
    ldr x2, [x2]
1:  mov x9, x0
    mov x0, x1
    mov x1, x9
    subs x2, x2, #1
    b.ne 1b
    ret

    .globl _lr_float
    .p2align 2
_lr_float:
    count
    movi d0, #0
1:  ldr d1, [x0], #8
    fadd d0, d0, d1
    subs x1, x1, #1
    b.ne 1b
    ret

    .globl _lr_wide
    .p2align 2
_lr_wide:
    count
1:  ldr w9, [x0], #4
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ret

    .globl _lr_early
    .p2align 2
_lr_early:
    count
1:  ldr x9, [x0], #8
    cbz x9, 2f
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret

    .globl _lr_below
    .p2align 2
_lr_below:
    count
1:  ldr x9, [x0], #8
    cmp x9, #10
    cinc x5, x5, lo
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ret

    .globl _lr_quot
    .p2align 2
_lr_quot:
    count
1:  ldr x9, [x0], #8
    udiv x9, x9, x3
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
    mov x0, x5
    ret
