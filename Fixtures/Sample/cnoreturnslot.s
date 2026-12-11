// Hand-written: clang calls an import through its stub, never through the
// pointer slot, so this is the only way to reach the second naming site.
// noreturn_slot(x): x != 0 loads `abort` from its GOT slot and calls it
// through the register; the block after the call is the x == 0 path's.
// True behaviour: x != 0 aborts, x == 0 returns noreturn_g(0).
.text
.globl _noreturn_slot
.p2align 2
_noreturn_slot:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w0, 1f
    adrp x8, _abort@GOTPAGE
    ldr x8, [x8, _abort@GOTPAGEOFF]
    blr x8
1:
    bl _noreturn_g
    ldp x29, x30, [sp], #16
    ret
