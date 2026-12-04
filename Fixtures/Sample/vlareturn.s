// A stack buffer sized at run time, left in x0 at the return. The shape
// of clang -O2 for `long a[n]; sink(a, n);` where sink is in the image:
// probe with ___chkstk_darwin, `sub x0, x9, x8; mov sp, x0`, call sink,
// which writes only memory and x8, and return. x0 at the `ret` is still
// the buffer's address. True: vr_alloc's x0 at its return is the buffer
// it passed to vr_sink.
    .text
    .globl _vr_sink
    .p2align 2
_vr_sink:
    eor x8, x1, x0
    adrp x9, _vr_word@PAGE
    str x8, [x9, _vr_word@PAGEOFF]
    ret

    .globl _vr_alloc
    .p2align 2
_vr_alloc:
    stp x29, x30, [sp, #-0x10]!
    mov x29, sp
    mov x1, x0
    lsl x8, x0, #3
    mov x9, x8
    adrp x16, ___chkstk_darwin@GOTPAGE
    ldr x16, [x16, ___chkstk_darwin@GOTPAGEOFF]
    blr x16
    mov x9, sp
    add x8, x8, #0xf
    and x8, x8, #0xfffffffffffffff0
    sub x0, x9, x8
    mov sp, x0
    bl _vr_sink
    mov sp, x29
    ldp x29, x30, [sp], #0x10
    ret

    .data
    .p2align 3
_vr_word:
    .quad 0
