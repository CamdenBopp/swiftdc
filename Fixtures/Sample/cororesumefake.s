// Hand-written callers of CoroResume.Cell.value.modify that do not
// complete its activation the way the compiler does. None is a resume.
//
// _stale_frame:    the continuation is called with another buffer.
// _unknown_flag:   the abort flag is the caller's own argument.
// _getter_result:  the register called is a getter's result.
// _signed_resume:  the continuation is called through blraaz.
// _unknown_frame:  the buffer is whatever a call left in x9, both times.
// _wide_flag:      x1 is 2, no abort flag the compiler passes.
// _funclet_result: the register called is the result of a call to a
//                  symbol named as a ramp's `.resume.0` continuation.
.text
.globl _stale_frame, _unknown_flag, _getter_result, _signed_resume, _unknown_frame, _funclet_result
.globl _$s10CoroResume4CellV4fakeSivM.resume.0, _wide_flag
.p2align 2
_stale_frame:
    sub sp, sp, #0x60
    stp x20, x19, [sp, #0x40]
    stp x29, x30, [sp, #0x50]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV5valueSivM
    mov x8, x0
    add x0, sp, #0x20
    mov w1, #0
    blr x8
    ldp x29, x30, [sp, #0x50]
    ldp x20, x19, [sp, #0x40]
    add sp, sp, #0x60
    ret
_unknown_flag:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x20, x0
    mov x19, x1
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV5valueSivM
    mov x8, x0
    add x0, sp, #0x00
    and w1, w19, #1
    blr x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
_getter_result:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x19, x0
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV5valueSivg
    mov x8, x0
    add x0, sp, #0x00
    mov w1, #0
    blr x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
_signed_resume:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV5valueSivM
    mov x8, x0
    add x0, sp, #0x00
    mov w1, #0
    blraaz x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
_unknown_frame:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x20, x0
    bl _$s10CoroResume3logyySiF
    mov x0, x9
    mov x1, #7
    bl _$s10CoroResume4CellV5valueSivM
    mov x8, x0
    mov x0, x9
    mov w1, #0
    blr x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
_funclet_result:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV4fakeSivM.resume.0
    mov x8, x0
    add x0, sp, #0x00
    mov w1, #0
    blr x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
_$s10CoroResume4CellV4fakeSivM.resume.0:
    adr x0, _stale_frame
    ret
_wide_flag:
    sub sp, sp, #0x40
    stp x20, x19, [sp, #0x20]
    stp x29, x30, [sp, #0x30]
    mov x20, x0
    add x0, sp, #0x00
    bl _$s10CoroResume4CellV5valueSivM
    mov x8, x0
    add x0, sp, #0x00
    mov w1, #2
    blr x8
    ldp x29, x30, [sp, #0x30]
    ldp x20, x19, [sp, #0x20]
    add sp, sp, #0x40
    ret
