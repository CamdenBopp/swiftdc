// Authored bodies for stackscalar.swift, each `(Swift.Int × 9) ->
// Swift.Int`: a..h in x0 to x7, i in the eight bytes at the entry sp.
// They pin which frame word a load reads, in entry-sp coordinates.
.text
.p2align 2

// overwritten: the function stores b over i's slot, which it owns once
// entered, and returns what it reads back: b.
.globl _$s11StackScalar11overwrittenyS2i_S8itF
_$s11StackScalar11overwrittenyS2i_S8itF:
    str x1, [sp]
    ldr x0, [sp]
    ret

// ownLocal: [sp] after `sub sp` is this function's own word, where it
// put c. Returns c, not i.
.globl _$s11StackScalar8ownLocalyS2i_S8itF
_$s11StackScalar8ownLocalyS2i_S8itF:
    sub sp, sp, #16
    str x2, [sp]
    ldr x0, [sp]
    add sp, sp, #16
    ret

// pushedFrame: the frame record is pushed with writeback, so i is at
// [sp, #16]. Returns i.
.globl _$s11StackScalar11pushedFrameyS2i_S8itF
_$s11StackScalar11pushedFrameyS2i_S8itF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #16
    ret

// savedPair: [sp] after the push is the saved x19, which holds d. The
// word was written by this function. Returns d, not i.
.globl _$s11StackScalar9savedPairyS2i_S8itF
_$s11StackScalar9savedPairyS2i_S8itF:
    mov x19, x3
    stp x19, x30, [sp, #-16]!
    ldr x0, [sp]
    ldp x19, x30, [sp], #16
    ret

// movedStack: sp moves by an amount no constant gives (a), so where
// [sp] is from the entry is unknown. Returns an unknown word.
.globl _$s11StackScalar05movedA0yS2i_S8itF
_$s11StackScalar05movedA0yS2i_S8itF:
    mov x9, sp
    sub x10, x9, x0, lsl #4
    mov sp, x10
    ldr x0, [sp]
    mov sp, x9
    ret
.subsections_via_symbols
