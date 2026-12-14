// Hand-written methods of CoroDesc.Node (x20 is self) that go through a
// vtable slot the way a coro record dispatch does, without being one.
// Node's slots, from its descriptor: value.yielding_mutate at 0x98 (a
// coro record), poke() at 0xa0 (code), later() at 0xa8 (an async
// record). None of these calls is named.
//
// Node.plainSlot():  the record idiom on poke()'s slot, which holds code.
// Node.asyncSlot():  the record idiom on later()'s slot, an async record.
// Node.otherBase():  the record's word added to self, not to the record.
// Node.wordAlone():  the record's word called without the add.
// Node.wordAtEight(): the word at +8 of the record, not its first.
// Node.wordAsValue(): the word plus self passed to log(_:); no value.
// Node.frameWord():   an ordinary `ldrsw` of a stack slot holding 7,
//                     passed to log(_:). No record is involved.
.text
.globl _$s8CoroDesc4NodeC9plainSlotyyF, _$s8CoroDesc4NodeC9asyncSlotyyF
.globl _$s8CoroDesc4NodeC9otherBaseyyF, _$s8CoroDesc4NodeC9wordAloneyyF
.globl _$s8CoroDesc4NodeC11wordAtEightyyF, _$s8CoroDesc4NodeC11wordAsValueyyF
.globl _$s8CoroDesc4NodeC9frameWordyyF
.p2align 2
_$s8CoroDesc4NodeC9plainSlotyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0xa0]
    ldrsw x8, [x12]
    add x8, x8, x12
    blr x8
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC9asyncSlotyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0xa8]
    ldrsw x8, [x12]
    add x8, x8, x12
    blr x8
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC9otherBaseyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0x98]
    ldrsw x8, [x12]
    add x8, x8, x20
    blr x8
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC9wordAloneyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0x98]
    ldrsw x8, [x12]
    blr x8
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC11wordAtEightyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0x98]
    ldrsw x8, [x12, #8]
    add x8, x8, x12
    blr x8
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC11wordAsValueyyF:
    stp x29, x30, [sp, #-0x10]!
    ldr x8, [x20]
    ldr x12, [x8, #0x98]
    ldrsw x8, [x12]
    add x0, x8, x20
    bl _$s8CoroDesc3logyySiF
    ldp x29, x30, [sp], #0x10
    ret
_$s8CoroDesc4NodeC9frameWordyyF:
    sub sp, sp, #0x20
    stp x29, x30, [sp, #0x10]
    mov w8, #7
    str w8, [sp]
    ldrsw x0, [sp]
    bl _$s8CoroDesc3logyySiF
    ldp x29, x30, [sp, #0x10]
    add sp, sp, #0x20
    ret
