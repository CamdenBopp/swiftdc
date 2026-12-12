// Hand-written callers of CoroFinish.Cell.value.yielding_mutate that do
// not complete its activation the way the compiler does. None is named.
//
// _other_frame:        the continuation gets another frame.
// _no_allocator:       x23 is never set.
// _changed_allocator:  x23 names another address at the continuation.
// _legacy_no_flag:     a legacy `_modify` ramp, completed with no flag.
// _yielding_with_flag: a yielding ramp with no allocator, its
//                      continuation called the legacy way with x1 = 0.
.text
.globl _other_frame, _no_allocator, _changed_allocator, _legacy_no_flag, _yielding_with_flag
.p2align 2
_other_frame:
    sub sp, sp, #0x80
    stp x24, x23, [sp, #0x50]
    stp x20, x19, [sp, #0x60]
    stp x29, x30, [sp, #0x70]
    mov x20, x0
    adrp x23, _pool_a@PAGE
    add x23, x23, _pool_a@PAGEOFF
    add x0, sp, #0x00
    bl _$s10CoroFinish4CellV5valueSivx
    mov x8, x0
    add x0, sp, #0x20
    blr x8
    ldp x29, x30, [sp, #0x70]
    ldp x20, x19, [sp, #0x60]
    ldp x24, x23, [sp, #0x50]
    add sp, sp, #0x80
    ret
_no_allocator:
    sub sp, sp, #0x80
    stp x20, x19, [sp, #0x60]
    stp x29, x30, [sp, #0x70]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroFinish4CellV5valueSivx
    mov x8, x0
    add x0, sp, #0x00
    blr x8
    ldp x29, x30, [sp, #0x70]
    ldp x20, x19, [sp, #0x60]
    add sp, sp, #0x80
    ret
_changed_allocator:
    sub sp, sp, #0x80
    stp x24, x23, [sp, #0x50]
    stp x20, x19, [sp, #0x60]
    stp x29, x30, [sp, #0x70]
    mov x20, x0
    adrp x23, _pool_a@PAGE
    add x23, x23, _pool_a@PAGEOFF
    add x0, sp, #0x00
    bl _$s10CoroFinish4CellV5valueSivx
    mov x8, x0
    adrp x23, _pool_b@PAGE
    add x23, x23, _pool_b@PAGEOFF
    add x0, sp, #0x00
    blr x8
    ldp x29, x30, [sp, #0x70]
    ldp x20, x19, [sp, #0x60]
    ldp x24, x23, [sp, #0x50]
    add sp, sp, #0x80
    ret
_legacy_no_flag:
    sub sp, sp, #0x80
    stp x24, x23, [sp, #0x50]
    stp x20, x19, [sp, #0x60]
    stp x29, x30, [sp, #0x70]
    mov x20, x0
    adrp x23, _pool_a@PAGE
    add x23, x23, _pool_a@PAGEOFF
    add x0, sp, #0x00
    bl _$s10CoroFinish4CellV5valueSivM
    mov x8, x0
    add x0, sp, #0x00
    blr x8
    ldp x29, x30, [sp, #0x70]
    ldp x20, x19, [sp, #0x60]
    ldp x24, x23, [sp, #0x50]
    add sp, sp, #0x80
    ret
_yielding_with_flag:
    sub sp, sp, #0x80
    stp x20, x19, [sp, #0x60]
    stp x29, x30, [sp, #0x70]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroFinish4CellV5valueSivx
    mov x8, x0
    add x0, sp, #0x00
    mov w1, #0
    blr x8
    ldp x29, x30, [sp, #0x70]
    ldp x20, x19, [sp, #0x60]
    add sp, sp, #0x80
    ret
.data
.p2align 3
_pool_a: .quad 0, 0
_pool_b: .quad 0, 0
