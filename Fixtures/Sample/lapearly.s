// Straight-line loops that can leave before the closing branch. The lap
// is cut at each way out, and each piece says what the registers it
// writes become before the test that ends it, so a way out sees the
// updates before it and none after. Each count is loaded from memory,
// so no pass for counters names it.
//
//   ee_twice   x5 is bumped before the way out and added to after it:
//              `x5 = (x5 + 1)` in the first piece, `x5 = (x5 + x9)` in
//              the second, which reads the first's x5.
//   ee_dead    x9 is loaded before the way out but tested and used only
//              through x10, and loaded again after it: the first load is
//              dead, so the first piece prints x10 and x0 but not x9.
//   ee_flags   the way out tests flags set by a compare of x10, which
//              nothing else reads: the first piece prints it.
//   ee_over    x6 is read at the top of the lap and written in both
//              pieces, so only the second piece's value reaches the next
//              lap and the first piece leaves it out.
//   ee_vector  a Double sum in d0 with a way out: its change would have
//              no piece to be printed in, so nothing is claimed.
//   ee_store   a store in a lap with a way out: nothing is claimed.
    .text
    .macro count
    ldr x1, [x2]
    mov x5, #0
    .endm

    .globl _ee_twice
    .p2align 2
_ee_twice:
    count
1:  ldr x9, [x0], #8
    add x5, x5, #1
    cbz x9, 2f
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret

    .globl _ee_dead
    .p2align 2
_ee_dead:
    count
1:  ldr x9, [x0]
    ldr x10, [x0], #8
    cbz x10, 2f
    ldr x9, [x0]
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret

    .globl _ee_flags
    .p2align 2
_ee_flags:
    count
1:  ldr x9, [x0], #8
    eor x10, x9, x3
    cmp x10, #7
    b.eq 2f
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret

    .globl _ee_over
    .p2align 2
_ee_over:
    count
1:  add x5, x5, x6
    ldr x9, [x0], #8
    mov x6, x9
    cbz x9, 2f
    mov x6, #3
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret

    .globl _ee_vector
    .p2align 2
_ee_vector:
    count
    movi d0, #0
1:  ldr d1, [x0], #8
    fadd d0, d0, d1
    cbz x3, 2f
    subs x1, x1, #1
    b.ne 1b
2:  ret

    .globl _ee_store
    .p2align 2
_ee_store:
    count
1:  ldr x9, [x0], #8
    cbz x9, 2f
    add x5, x5, x9
    str x5, [x3]
    subs x1, x1, #1
    b.ne 1b
2:  mov x0, x5
    ret
