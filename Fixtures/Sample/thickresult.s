// Authored bodies for thickresult.swift: each takes (k in x0, a in x1) and
// calls through a register, as `once` does. None releases the context it
// is handed; they are read, never run.
//
//   _thick_result_paired:    make(k)'s code with make(k)'s context. The
//                            call is make(k)(a).
//   _thick_result_crossed:   make(k)'s code with other(k)'s context. Not
//                            either function value.
//   _thick_result_code_only: make(k)'s code with a zero context. Not a
//                            function value at all.
//   _thick_result_words:     the two words of words(k), a struct of two
//                            Ints, used as code and context. Two words
//                            from one call, and no function.
//   _thick_result_buffered:  as paired, with x8 pointing into the frame at
//                            make's call, as for an indirect result. A
//                            function value is never returned that way;
//                            the pairing is left unclaimed.
    .text
    .p2align 2
    .globl _thick_result_paired
_thick_result_paired:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x1
    bl _$s11ThickResult4makeyS2icSiF
    mov x8, x0
    mov x20, x1
    mov x0, x19
    blr x8
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    ret

    .globl _thick_result_crossed
_thick_result_crossed:
    stp x22, x21, [sp, #-0x30]!
    stp x20, x19, [sp, #0x10]
    stp x29, x30, [sp, #0x20]
    add x29, sp, #0x20
    mov x19, x1
    mov x21, x0
    bl _$s11ThickResult4makeyS2icSiF
    mov x22, x0
    mov x0, x21
    bl _$s11ThickResult5otheryS2icSiF
    mov x20, x1
    mov x0, x19
    blr x22
    ldp x29, x30, [sp, #0x20]
    ldp x20, x19, [sp, #0x10]
    ldp x22, x21, [sp], #0x30
    ret

    .globl _thick_result_code_only
_thick_result_code_only:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x1
    bl _$s11ThickResult4makeyS2icSiF
    mov x8, x0
    mov x20, xzr
    mov x0, x19
    blr x8
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    ret

    .globl _thick_result_words
_thick_result_words:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x1
    bl _$s11ThickResult5wordsyAA5WordsVSiF
    mov x8, x0
    mov x20, x1
    mov x0, x19
    blr x8
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    ret

    .globl _thick_result_buffered
_thick_result_buffered:
    sub sp, sp, #0x30
    stp x20, x19, [sp, #0x10]
    stp x29, x30, [sp, #0x20]
    add x29, sp, #0x20
    mov x19, x1
    mov x8, sp
    bl _$s11ThickResult4makeyS2icSiF
    mov x8, x0
    mov x20, x1
    mov x0, x19
    blr x8
    ldp x29, x30, [sp, #0x20]
    ldp x20, x19, [sp, #0x10]
    add sp, sp, #0x30
    ret
