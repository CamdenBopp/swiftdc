// Linked into libDynReplSame beside dynreplsame.swift. throughAnotherFunction
// has the shape of a replacement's thunk, but the function it hands
// sameReplaced's link entry to is getenv, an import whose result is
// unknown: the jump is to whatever that returns, not to any implementation.
// True behaviour: nothing calls it.
.text
.globl _throughAnotherFunction
.p2align 2
_throughAnotherFunction:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x0
    adrp x0, _$s11DynReplSame12sameReplacedyS2iFTX@PAGE
    add x0, x0, _$s11DynReplSame12sameReplacedyS2iFTX@PAGEOFF
    bl _getenv
    mov x1, x0
    mov x0, x19
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    br x1

// Two bodies with the shape of a dynamic function's entry. mismatchedEntry
// asks the real lookup about twice's link entry and same's code, which no
// compiler emits: the result is no replacement of either. askAnother hands
// same's own pair to strcmp, an import whose result is unknown.
// True behaviour: nothing calls them.
.globl _mismatchedEntry
.p2align 2
_mismatchedEntry:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x0
    adrp x0, _$s11DynReplSame5twiceyS2iFTX@PAGE
    add x0, x0, _$s11DynReplSame5twiceyS2iFTX@PAGEOFF
    adrp x1, _$s11DynReplSame4sameyS2iF@PAGE
    add x1, x1, _$s11DynReplSame4sameyS2iF@PAGEOFF
    bl _swift_getFunctionReplacement
    mov x1, x0
    mov x0, x19
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    br x1
.globl _askAnother
.p2align 2
_askAnother:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x0
    adrp x0, _$s11DynReplSame4sameyS2iFTX@PAGE
    add x0, x0, _$s11DynReplSame4sameyS2iFTX@PAGEOFF
    adrp x1, _$s11DynReplSame4sameyS2iF@PAGE
    add x1, x1, _$s11DynReplSame4sameyS2iF@PAGEOFF
    bl _strcmp
    mov x1, x0
    mov x0, x19
    ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    br x1

// same's entry sequence as a caller has it inlined, with the replacement's
// result consumed by a branch. True behaviour: 1 with no replacement,
// else abort if the replacement returns 0, else 7.
.globl _branchOnReplacement
.p2align 2
_branchOnReplacement:
    stp x20, x19, [sp, #-0x20]!
    stp x29, x30, [sp, #0x10]
    add x29, sp, #0x10
    mov x19, x0
    adrp x0, _$s11DynReplSame4sameyS2iFTX@PAGE
    add x0, x0, _$s11DynReplSame4sameyS2iFTX@PAGEOFF
    adrp x1, _$s11DynReplSame4sameyS2iF@PAGE
    add x1, x1, _$s11DynReplSame4sameyS2iF@PAGEOFF
    bl _swift_getFunctionReplacement
    cbz x0, 1f
    mov x8, x0
    mov x0, x19
    blr x8
    cbz x0, 2f
    mov x0, #7
    b 3f
2:  bl _abort
1:  mov x0, #1
3:  ldp x29, x30, [sp, #0x10]
    ldp x20, x19, [sp], #0x20
    ret
