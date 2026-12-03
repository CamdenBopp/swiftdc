// x22 is the async context only in an async function. This is the shape
// of an async frame update in a synchronous C function, where x22 is a
// pointer the function was handed:
//
//     void x22_total(long *p) { p[8] += p[2]; }
//
// with p kept in x22. The store writes through an argument, not through
// an async frame.
    .text
    .globl _x22_total
    .p2align 2
_x22_total:
    stp x22, x21, [sp, #-32]!
    stp x29, x30, [sp, #16]
    mov x22, x0
    ldr x8, [x22, #0x40]
    ldr x9, [x22, #0x10]
    adds x8, x8, x9
    str x8, [x22, #0x40]
    ldp x29, x30, [sp, #16]
    ldp x22, x21, [sp], #32
    ret
