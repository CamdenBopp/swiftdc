// An authored caller for genericresult.swift.
.text
.p2align 2

// GenericResult.keepsNeighbour(Swift.Int, Swift.Int) -> Swift.Int
// Calls copy(a) and returns b. The result buffer is the word at sp, and
// b is kept in the word right after it across the call. An Int's buffer
// is eight bytes, so that word is no part of the call's result; what it
// holds after a call that was handed a frame address is not followed.
.globl _$s13GenericResult14keepsNeighbouryS2i_SitF
_$s13GenericResult14keepsNeighbouryS2i_SitF:
    sub sp, sp, #48
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    str x0, [sp, #16]
    str x1, [sp, #8]
    add x0, sp, #16
    adrp x1, _$sSiN@GOTPAGE
    ldr x1, [x1, _$sSiN@GOTPAGEOFF]
    mov x8, sp
    bl _$s13GenericResult4copyyxxlF
    ldr x0, [sp, #8]
    ldp x29, x30, [sp, #32]
    add sp, sp, #48
    ret
.subsections_via_symbols
