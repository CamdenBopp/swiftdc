// x21 is the Swift error register only in Swift code. In C it is an
// ordinary callee-saved register. `cx21_size` is the shape a C compiler
// gives
//
//     long cx21_size(long h) {
//         long size = 0;
//         if (cx21_fill(h, &size)) return -1;
//         if (size == 0) { cx21_mark(); return 1; }
//         return size + 2;
//     }
//
// with `size` kept in x21: it is zeroed, and later tested against zero.
// That test is `size == 0`, not a thrown error.
    .text
    .globl _cx21_fill
    .p2align 2
// *out = h * 3; returns h & 1.
_cx21_fill:
    add x8, x0, x0, lsl #1
    str x8, [x1]
    and x0, x0, #1
    ret

    .globl _cx21_mark
    .p2align 2
// Does nothing.
_cx21_mark:
    ret

    .globl _cx21_size
    .p2align 2
_cx21_size:
    sub sp, sp, #48
    stp x22, x21, [sp, #16]
    stp x29, x30, [sp, #32]
    add x29, sp, #32
    mov x21, #0
    str x21, [sp, #8]
    add x1, sp, #8
    bl _cx21_fill
    cbnz x0, Lfail
    ldr x21, [sp, #8]
    cbz x21, Lzero
    add x0, x21, #2
    b Ldone
Lzero:
    bl _cx21_mark
    mov w0, #1
    b Ldone
Lfail:
    mov x0, #-1
Ldone:
    ldp x29, x30, [sp, #32]
    ldp x22, x21, [sp, #16]
    add sp, sp, #48
    ret

// The value is written in one block and tested in a later one:
//
//     void cx21_cross(long h) {
//         cx21_mark();
//         long kept = h;                 // x21
//         if (h) cx21_mark();
//         if (kept) cx21_mark();
//     }
    .globl _cx21_cross
    .p2align 2
_cx21_cross:
    stp x22, x21, [sp, #-32]!
    stp x29, x30, [sp, #16]
    mov x21, #0
    mov x22, x0
    bl _cx21_mark
    mov x21, x22
    cbz x22, Lc1
    bl _cx21_mark
Lc1:
    cbz x21, Lc2
    bl _cx21_mark
Lc2:
    ldp x29, x30, [sp, #16]
    ldp x22, x21, [sp], #32
    ret

// x21 is the second register of a paired load:
//
//     void cx21_pair(long a, long b) {
//         long pair[2] = {a, b};
//         cx21_mark();
//         if (pair[1]) cx21_mark();     // pair[1] in x21
//     }
    .globl _cx21_pair
    .p2align 2
_cx21_pair:
    sub sp, sp, #48
    stp x22, x21, [sp, #16]
    stp x29, x30, [sp, #32]
    mov x21, #0
    stp x0, x1, [sp]
    bl _cx21_mark
    ldp x22, x21, [sp]
    cbz x21, Lp1
    bl _cx21_mark
Lp1:
    ldp x29, x30, [sp, #32]
    ldp x22, x21, [sp, #16]
    add sp, sp, #48
    ret

// The Swift convention, written by hand: x21 is cleared, a function
// pointer is called and may leave an error in x21, and x21 is tested.
// That test is an error check. `cx21_mark` in the catch is proven to
// keep x21. The last test reads a value loaded into x21, and is no
// error check.
    .globl _cx21_caught
    .p2align 2
_cx21_caught:
    sub sp, sp, #48
    stp x22, x21, [sp, #16]
    stp x29, x30, [sp, #32]
    str x0, [sp]
    mov x8, x0
    mov x21, #0
    blr x8
    cbz x21, Lk1
    bl _cx21_mark
Lk1:
    ldr x21, [sp]
    cbz x21, Lk3
    bl _cx21_mark
Lk3:
    ldp x29, x30, [sp, #32]
    ldp x22, x21, [sp, #16]
    add sp, sp, #48
    ret
