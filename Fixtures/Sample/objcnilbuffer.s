.text
.p2align 2

// The block for a non-nil receiver passes sp in x8 and returns the high
// field written by objc_msgSend. The nil block never calls the messenger.
.macro begin messenger=_objc_msgSend
    sub sp, sp, #64
    stp x29, x30, [sp, #48]
    add x29, sp, #48
    str x2, [sp]
    cbz x0, 1f
    str xzr, [sp]
    mov x8, sp
    bl \messenger
    ldr w0, [sp, #4]
    ldp x29, x30, [sp, #48]
    add sp, sp, #64
    ret
1:
.endm

.macro finish
    ldr w0, [sp, #4]
    ldp x29, x30, [sp, #48]
    add sp, sp, #64
    ret
.endm

// The nil edge writes all 40 bytes. The read is inside the first store.
.globl _f08c_exact
_f08c_exact:
    begin
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    str xzr, [sp, #32]
    finish

// Only the low half changes. Nil returns the upper half of seed.
.globl _f08c_partial
_f08c_partial:
    begin
    str wzr, [sp]
    finish

// The zero is in a different word. Nil returns the upper half of seed.
.globl _f08c_other
_f08c_other:
    begin
    str xzr, [sp, #8]
    finish

// A later byte store replaces part of the zero. Nil returns byte 6 of
// seed (copied from bits 16 through 23 of the high word) in bits 16 through 23.
.globl _f08c_overlap
_f08c_overlap:
    begin
    str xzr, [sp]
    lsr x9, x2, #48
    strb w9, [sp, #6]
    finish

// No zero store exists. Nil returns the upper half of seed.
.globl _f08c_no_zero
_f08c_no_zero:
    begin
    finish

// The local name resembles a legacy messenger. It supplies no nil result.
// This wrapper returns the upper half of seed on nil and dispatches otherwise.
.globl _f08c_suffix
_f08c_suffix:
    begin _objc_msgSend_stret
    finish

_objc_msgSend_stret:
    b _objc_msgSend

// An eight-byte load of the word after an eight-byte zero. The zero says
// nothing about it: the result is whatever the stack held.
.globl _f08c_next
_f08c_next:
    sub sp, sp, #16
    str xzr, [sp]
    ldr x0, [sp, #8]
    add sp, sp, #16
    ret

.subsections_via_symbols
