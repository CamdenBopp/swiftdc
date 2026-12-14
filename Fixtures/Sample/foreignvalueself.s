// Reading(n: n).scaled(3) with the address of a frame slot kept in x20
// across the call. Reading.scaled takes its formal in x0 and `self`, one
// word, in x1; it neither reads nor changes x20. Returns n * 3.
.section __TEXT,__text,regular,pure_instructions
.p2align 2
.globl _foreign_value_self_parked_address
_foreign_value_self_parked_address:
    sub sp, sp, #48
    stp x20, x19, [sp, #16]
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    add x20, sp, #8
    mov x1, x0
    mov x0, #3
    bl _$s19ForeignValueSelfKit7ReadingV6scaledyS2iF
    str x0, [x20]
    ldr x0, [x20]
    ldp x29, x30, [sp, #32]
    ldp x20, x19, [sp, #16]
    add sp, sp, #48
    ret

// Reading.make(n).doubled with a frame address written to x20 between the
// two calls. make returns the Reading in x0, where doubled takes it as
// `self`; x20 is this body's own. Returns (n + 1) * 2.
.p2align 2
.globl _foreign_value_self_made_then_parked
_foreign_value_self_made_then_parked:
    sub sp, sp, #48
    stp x20, x19, [sp, #16]
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    bl _$s19ForeignValueSelfKit7ReadingV4makeyACSiFZ
    add x20, sp, #8
    bl _$s19ForeignValueSelfKit7ReadingV7doubledSivg
    str x0, [x20]
    ldr x0, [x20]
    ldp x29, x30, [sp, #32]
    ldp x20, x19, [sp, #16]
    add sp, sp, #48
    ret

// kitNote(), then Reading(n: n).scaled(3) with a frame address written to
// x20 after the first call. `self` is moved into x1 for the second.
// Returns n * 3.
.p2align 2
.globl _foreign_value_self_noted_then_parked
_foreign_value_self_noted_then_parked:
    sub sp, sp, #48
    stp x20, x19, [sp, #16]
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    mov x19, x0
    bl _$s19ForeignValueSelfKit7kitNoteyyF
    add x20, sp, #8
    mov x0, #3
    mov x1, x19
    bl _$s19ForeignValueSelfKit7ReadingV6scaledyS2iF
    str x0, [x20]
    ldr x0, [x20]
    ldp x29, x30, [sp, #32]
    ldp x20, x19, [sp, #16]
    add sp, sp, #48
    ret

// As made_then_parked, with x8 left holding a frame address this body used
// for its own store before the first call. make does not take it: it
// returns the Reading in x0. Returns (n + 1) * 2.
.p2align 2
.globl _foreign_value_self_scratch_then_parked
_foreign_value_self_scratch_then_parked:
    sub sp, sp, #64
    stp x20, x19, [sp, #32]
    stp x29, x30, [sp, #48]
    add x29, sp, #48
    add x8, sp, #16
    str x0, [x8]
    bl _$s19ForeignValueSelfKit7ReadingV4makeyACSiFZ
    add x20, sp, #8
    bl _$s19ForeignValueSelfKit7ReadingV7doubledSivg
    str x0, [x20]
    ldr x0, [x20]
    ldp x29, x30, [sp, #48]
    ldp x20, x19, [sp, #32]
    add sp, sp, #64
    ret

// var r = Reading(n: n); r.bump(3); return r.scaled(3). bump is mutating:
// it takes the address of r in x20. scaled is not: it takes r's one word
// in x1, and x20 still holds the address only because nothing replaced it.
// Returns (n + 3) * 3.
.p2align 2
.globl _foreign_value_self_bumped_then_scaled
_foreign_value_self_bumped_then_scaled:
    sub sp, sp, #48
    stp x20, x19, [sp, #16]
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    str x0, [sp, #8]
    add x20, sp, #8
    mov x0, #3
    bl _$s19ForeignValueSelfKit7ReadingV4bumpyySiF
    mov x0, #3
    ldr x1, [sp, #8]
    bl _$s19ForeignValueSelfKit7ReadingV6scaledyS2iF
    ldp x29, x30, [sp, #32]
    ldp x20, x19, [sp, #16]
    add sp, sp, #48
    ret
