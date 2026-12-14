// Two 32-bit words that have an async function pointer record's shape, a
// relative offset to an async function and a size that is a multiple of
// sixteen, need not be one. `M.f(Swift.Int) async -> Swift.Int` here is a
// function with that name, and four pieces of read-only data point at it:
//
//   _ars_table       named by a symbol that is no record's (a C table)
//   Lars_anon        no symbol, stored to memory: nothing says what it is
//   Lars_spawn       no symbol, handed to swift_task_create as its operation
//   …YaFTu           named by the record's own symbol
//
// ars_use stores the first, second and fourth addresses through its
// argument and spawns with the third. Only the last two are records.
    .text
    .globl _$s1M1fyS2iYaF
    .p2align 2
_$s1M1fyS2iYaF:
    ldr x1, [x22, #8]
    br x1

    .globl _ars_use
    .p2align 2
_ars_use:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x29, sp
    mov x19, x0
    adrp x8, _ars_table@PAGE
    add x8, x8, _ars_table@PAGEOFF
    str x8, [x19]
    adrp x8, Lars_anon@PAGE
    add x8, x8, Lars_anon@PAGEOFF
    str x8, [x19, #8]
    adrp x8, _$s1M1fyS2iYaFTu@PAGE
    add x8, x8, _$s1M1fyS2iYaFTu@PAGEOFF
    str x8, [x19, #16]
    mov x0, #0
    mov x1, #0
    mov x2, #0
    adrp x3, Lars_spawn@PAGE
    add x3, x3, Lars_spawn@PAGEOFF
    mov x4, #0
    bl _swift_task_create
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

    .section __TEXT,__const
    .p2align 2
    .globl _ars_table
_ars_table:
    .long _$s1M1fyS2iYaF - _ars_table
    .long 32
Lars_anon:
    .long _$s1M1fyS2iYaF - Lars_anon
    .long 32
Lars_spawn:
    .long _$s1M1fyS2iYaF - Lars_spawn
    .long 32
    .globl _$s1M1fyS2iYaFTu
_$s1M1fyS2iYaFTu:
    .long _$s1M1fyS2iYaF - _$s1M1fyS2iYaFTu
    .long 32
