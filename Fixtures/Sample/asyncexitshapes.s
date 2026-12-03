// Hand-written shapes of an async throwing function's shared exit. Each
// calls M.fail() with x21 zeroed and leaves through one `br` to the word
// its context holds at +8. The error an async function returns is in x20.
//
//   M.plain   the rethrow path moves x21 to x20, the other zeroes x20:
//             `try fail(); return 7`.
//   M.work    the same, but the shared block stores before the branch.
//             A throw printed ahead of that store would read as skipping
//             it, so the exit stays unresolved.
//   M.loose   the path that does not rethrow loads x20 from memory. It is
//             not shown to hold no error, so the exit stays unresolved.
//   M.early   x20 is set from x21 first, and the branch compares x21 with
//             one. One path zeroes x20 and the other keeps the error, but
//             that path is not entered by a test of the error against nil.
//   M.typed   a typed throw: the error is not in x20.
// M.fail() is an import: its body is not here to prove it throws nothing.
    .text
    .macro prologue
    stp x29, x30, [sp, #-32]!
    str x21, [sp, #16]
    mov x29, sp
    mov x21, #0
    bl _$s1M4failyyKF
    ldr x1, [x22, #8]
    .endm
    .macro epilogue
    ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    br x1
    .endm

    .globl _$s1M5plainyS2iYaKF
    .p2align 2
_$s1M5plainyS2iYaKF:
    prologue
    cbz x21, 1f
    mov x20, x21
    b 2f
1:  mov x0, #7
    mov x20, #0
2:  epilogue

    .globl _$s1M4workyS2iYaKF
    .p2align 2
_$s1M4workyS2iYaKF:
    prologue
    cbz x21, 1f
    mov x20, x21
    b 2f
1:  mov x0, #7
    mov x20, #0
2:  str x0, [x22, #0x20]
    epilogue

    .globl _$s1M5looseyS2iYaKF
    .p2align 2
_$s1M5looseyS2iYaKF:
    prologue
    cbz x21, 1f
    mov x20, x21
    b 2f
1:  mov x0, #7
    ldr x20, [x22, #0x28]
2:  epilogue

    .globl _$s1M5earlyyS2iYaKF
    .p2align 2
_$s1M5earlyyS2iYaKF:
    prologue
    mov x20, x21
    cmp x21, #1
    b.eq 1f
    mov x0, #7
    mov x20, #0
    b 2f
1:  mov x0, #8
2:  epilogue

    .globl _$s1M5typedyS2iYaAA1EOYKF
    .p2align 2
_$s1M5typedyS2iYaAA1EOYKF:
    prologue
    cbz x21, 1f
    mov x20, x21
    b 2f
1:  mov x0, #7
    mov x20, #0
2:  epilogue

// Each function's async function pointer record, as the compiler emits
// one: the function's offset from the record and its context size.
    .section __TEXT,__const
    .p2align 2
    .globl _$s1M5plainyS2iYaKFTu
_$s1M5plainyS2iYaKFTu:
    .long _$s1M5plainyS2iYaKF - _$s1M5plainyS2iYaKFTu
    .long 48
    .globl _$s1M4workyS2iYaKFTu
_$s1M4workyS2iYaKFTu:
    .long _$s1M4workyS2iYaKF - _$s1M4workyS2iYaKFTu
    .long 48
    .globl _$s1M5looseyS2iYaKFTu
_$s1M5looseyS2iYaKFTu:
    .long _$s1M5looseyS2iYaKF - _$s1M5looseyS2iYaKFTu
    .long 48
    .globl _$s1M5earlyyS2iYaKFTu
_$s1M5earlyyS2iYaKFTu:
    .long _$s1M5earlyyS2iYaKF - _$s1M5earlyyS2iYaKFTu
    .long 48
    .globl _$s1M5typedyS2iYaAA1EOYKFTu
_$s1M5typedyS2iYaAA1EOYKFTu:
    .long _$s1M5typedyS2iYaAA1EOYKF - _$s1M5typedyS2iYaAA1EOYKFTu
    .long 48

// The section the compiler lists async entries in: each word is an entry's
// offset from the word.
    .section __TEXT,__swift_as_entry
    .p2align 2
Lentry0:
    .long _$s1M5plainyS2iYaKF - Lentry0
Lentry1:
    .long _$s1M4workyS2iYaKF - Lentry1
Lentry2:
    .long _$s1M5looseyS2iYaKF - Lentry2
Lentry3:
    .long _$s1M5earlyyS2iYaKF - Lentry3
Lentry4:
    .long _$s1M5typedyS2iYaAA1EOYKF - Lentry4
