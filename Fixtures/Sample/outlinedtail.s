// A function that ends in a branch to an outlined fragment returns what
// the fragment leaves in x0. The fragment has no signature, so only its
// body says whether that is a value. (Swift -Osize: `modeName() -> String`
// becomes `b OUTLINED_FUNCTION_4`, and the fragment builds the string.)
//
// _ot_value:    the fragment writes x0 and x1 and returns: a result.
// _ot_void:     the fragment stores through x0 and returns: x0 is the
//               caller's own argument, nothing is returned.
// _ot_released: the fragment sets x0 and branches to free(): x0 at the
//               exit is whatever free leaves, and free returns nothing.
// _ot_called:   the fragment sets x0 and then calls: not proven.
// _ot_either:   two blocks: one path ends in the value fragment, the
//               other in the void one.
// _ot_twin_a/b: two names at one address, as identical code folding
//               leaves them (the corpus function is such a `sub_`).
// _ot_declared: a branch to `Mod.store(Int) -> ()`, whose body leaves a
//               scratch value in x0: its signature says it returns
//               nothing, and the signature wins.
// _ot_trapped:  the fragment writes x0 and traps: it never returns, so
//               neither does its caller (the Go runtime's `abort`).
// _ot_worked:   a function with a call of its own before the same tail
//               as _ot_value: a result.
    .text
    .globl _ot_value
    .p2align 2
_ot_value:
    b _OUTLINED_FUNCTION_0

    .globl _ot_void
    .p2align 2
_ot_void:
    b _OUTLINED_FUNCTION_1

    .globl _ot_released
    .p2align 2
_ot_released:
    b _OUTLINED_FUNCTION_2

    .globl _ot_called
    .p2align 2
_ot_called:
    b _OUTLINED_FUNCTION_3

    .globl _ot_worked
    .p2align 2
_ot_worked:
    stp x29, x30, [sp, #-16]!
    bl _OUTLINED_FUNCTION_1
    ldp x29, x30, [sp], #16
    b _OUTLINED_FUNCTION_0

    .globl _ot_trapped
    .p2align 2
_ot_trapped:
    b _OUTLINED_FUNCTION_4

    .globl _ot_declared
    .p2align 2
_ot_declared:
    b _$s3Mod5storeyySiF

    .p2align 2
_$s3Mod5storeyySiF:
    mov x0, #0
    ret

    .globl _ot_either
    .p2align 2
_ot_either:
    cbz x0, 1f
    b _OUTLINED_FUNCTION_0
1:
    b _OUTLINED_FUNCTION_1

    .globl _ot_twin_a
    .globl _ot_twin_b
    .p2align 2
_ot_twin_a:
_ot_twin_b:
    b _OUTLINED_FUNCTION_0

    .p2align 2
_OUTLINED_FUNCTION_0:
    mov w0, #0x6166
    movk w0, #0x7473, lsl #16
    mov x1, #-0x1c00000000000000
    ret

    .p2align 2
_OUTLINED_FUNCTION_1:
    str xzr, [x0]
    ret

    .p2align 2
_OUTLINED_FUNCTION_2:
    mov x0, x19
    b _free

    .p2align 2
_OUTLINED_FUNCTION_3:
    stp x29, x30, [sp, #-16]!
    mov x0, #1
    bl _OUTLINED_FUNCTION_1
    ldp x29, x30, [sp], #16
    ret

    .p2align 2
_OUTLINED_FUNCTION_4:
    mov x0, #0
    brk #1
