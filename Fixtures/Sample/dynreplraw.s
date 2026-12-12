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
