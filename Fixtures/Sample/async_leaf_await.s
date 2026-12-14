// Authored async ABI chains: which awaited leaf children let the caller's
// resume funclet keep a context slot its entry stored before suspending.
//
// Each entry stores 7 to its slot 16, allocates a child context, fills its
// header and tail-calls the child. Each child is a leaf: one funclet, no
// calls, returning through its ResumeParent word.
//
// `handed` passes the address of its slot 16 to `pointerWrite` in x0, and
// the child stores 11 through it. Natively the resume funclet observes 11,
// so a child that writes through any pointer other than its own context
// and its own stack is not a leaf.
// `stacked` awaits `stackWrite`, which spills x30 to its own stack and
// stores 11 to its own slot 16. Natively the resume observes the entry's 7,
// and the caller's slot is proved 7.
// `zeroed` hands the same address to `zeroWrite`, which zeroes its cache
// line with `dc zva`. Rendered only: the instruction writes memory through
// a register operand, so the child is not a leaf and nothing is proved.
.text
.p2align 2
.globl _$s14AsyncLeafAwait6handedSiyYaF
_$s14AsyncLeafAwait6handedSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait6handedSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait6handedSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x0,[x22]
 add x0,x0,#16
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait12pointerWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait6handedSiyYaFTQ0_
_$s14AsyncLeafAwait6handedSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1
// The awaited child stores through the pointer it was handed.
.p2align 2
.globl _$s14AsyncLeafAwait12pointerWriteSiyYaF
_$s14AsyncLeafAwait12pointerWriteSiyYaF:
 mov x10,#11
 str x10,[x0]
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait7stackedSiyYaF
_$s14AsyncLeafAwait7stackedSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait7stackedSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait7stackedSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait7stackedSiyYaFTQ0_
_$s14AsyncLeafAwait7stackedSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1
// The awaited child writes its own stack and its own context only.
.p2align 2
.globl _$s14AsyncLeafAwait10stackWriteSiyYaF
_$s14AsyncLeafAwait10stackWriteSiyYaF:
 str x30,[sp,#-16]!
 mov x10,#11
 str x10,[x22,#16]
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait6zeroedSiyYaF
_$s14AsyncLeafAwait6zeroedSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait6zeroedSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait6zeroedSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x0,[x22]
 add x0,x0,#16
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait9zeroWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait6zeroedSiyYaFTQ0_
_$s14AsyncLeafAwait6zeroedSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1
// The awaited child zeroes the cache line at the pointer it was handed.
.p2align 2
.globl _$s14AsyncLeafAwait9zeroWriteSiyYaF
_$s14AsyncLeafAwait9zeroWriteSiyYaF:
 dc zva,x0
 ldr x1,[x22,#8]
 br x1

// Stores through the fresh child context before its header is filled in,
// each awaiting `stackWrite`. Rendered only.
// `inside` stores 11 to the child's own slot 16: the caller's slot is
// proved 7. `below` stores 11 16 bytes before the block. The task
// allocator hands out blocks like a stack, so that word may be the
// caller's own context: nothing is proved. `spill` stores the caller's
// context pointer to the child's slot 16, past the header the analysis
// reads: nothing is proved.
.p2align 2
.globl _$s14AsyncLeafAwait6insideSiyYaF
_$s14AsyncLeafAwait6insideSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 mov x9,#11
 str x9,[x0,#16]
 adrp x8,_$s14AsyncLeafAwait6insideSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait6insideSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait6insideSiyYaFTQ0_
_$s14AsyncLeafAwait6insideSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait5belowSiyYaF
_$s14AsyncLeafAwait5belowSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 mov x9,#11
 stur x9,[x0,#-16]
 adrp x8,_$s14AsyncLeafAwait5belowSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait5belowSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait5belowSiyYaFTQ0_
_$s14AsyncLeafAwait5belowSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait5spillSiyYaF
_$s14AsyncLeafAwait5spillSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 str x22,[x0,#16]
 adrp x8,_$s14AsyncLeafAwait5spillSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait5spillSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait5spillSiyYaFTQ0_
_$s14AsyncLeafAwait5spillSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

// A resume funclet that writes its own context through x10 (loaded from
// the child's Parent word) while x22 still holds the child's context.
// Each awaits `stackWrite`. Rendered only.
// `within` has an async function pointer record giving a 32-byte context
// and writes slot 24, inside it: the child's block is another allocation,
// and the caller's slot 16 is proved 7. `past` has the same record and
// writes slot 32, past it, where the child's block may lie: nothing is
// proved. `unrecorded` writes slot 24 with no record to bound its
// context: nothing is proved.
.p2align 2
.globl _$s14AsyncLeafAwait6withinSiyYaF
_$s14AsyncLeafAwait6withinSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait6withinSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait6withinSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait6withinSiyYaFTQ0_
_$s14AsyncLeafAwait6withinSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x10,[x22]
 mov x9,#5
 str x9,[x10,#24]
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait4pastSiyYaF
_$s14AsyncLeafAwait4pastSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait4pastSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait4pastSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait4pastSiyYaFTQ0_
_$s14AsyncLeafAwait4pastSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x10,[x22]
 mov x9,#5
 str x9,[x10,#32]
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait10unrecordedSiyYaF
_$s14AsyncLeafAwait10unrecordedSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_
_$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x10,[x22]
 mov x9,#5
 str x9,[x10,#24]
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.section __TEXT,__const
.p2align 2
.globl _$s14AsyncLeafAwait6withinSiyYaFTu
_$s14AsyncLeafAwait6withinSiyYaFTu:
 .long _$s14AsyncLeafAwait6withinSiyYaF-.
 .long 32
.globl _$s14AsyncLeafAwait4pastSiyYaFTu
_$s14AsyncLeafAwait4pastSiyYaFTu:
 .long _$s14AsyncLeafAwait4pastSiyYaF-.
 .long 32
.text

// More bounds on the context a record declares, each rendered only.
// `ahead` (record: 32 bytes) writes 16 bytes before its context: nothing
// is proved. `twice` has two records that give 32 and 48 bytes, so no
// size: nothing is proved.
.p2align 2
.globl _$s14AsyncLeafAwait5aheadSiyYaF
_$s14AsyncLeafAwait5aheadSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait5aheadSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait5aheadSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait5aheadSiyYaFTQ0_
_$s14AsyncLeafAwait5aheadSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x10,[x22]
 mov x9,#5
 stur x9,[x10,#-16]
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.p2align 2
.globl _$s14AsyncLeafAwait5twiceSiyYaF
_$s14AsyncLeafAwait5twiceSiyYaF:
 str x30,[sp,#-16]!
 mov x8,#7
 str x8,[x22,#16]
 mov x0,#32
 bl _swift_task_alloc
 adrp x8,_$s14AsyncLeafAwait5twiceSiyYaFTQ0_@PAGE
 add x8,x8,_$s14AsyncLeafAwait5twiceSiyYaFTQ0_@PAGEOFF
 bl _async_leaf_await_header
 ldr x30,[sp],#16
 b _$s14AsyncLeafAwait10stackWriteSiyYaF
.p2align 2
.globl _$s14AsyncLeafAwait5twiceSiyYaFTQ0_
_$s14AsyncLeafAwait5twiceSiyYaFTQ0_:
 str x30,[sp,#-16]!
 ldr x10,[x22]
 mov x9,#5
 str x9,[x10,#24]
 ldr x22,[x22]
 ldr x0,[x22,#16]
 bl _$s14AsyncLeafAwait7observeyS2iF
 ldr x30,[sp],#16
 ldr x1,[x22,#8]
 br x1

.section __TEXT,__const
.p2align 2
.globl _$s14AsyncLeafAwait5aheadSiyYaFTu
_$s14AsyncLeafAwait5aheadSiyYaFTu:
 .long _$s14AsyncLeafAwait5aheadSiyYaF-.
 .long 32
.globl _$s14AsyncLeafAwait5twiceSiyYaFTu
_$s14AsyncLeafAwait5twiceSiyYaFTu:
 .long _$s14AsyncLeafAwait5twiceSiyYaF-.
 .long 32
// A second record for `twice` under another record name.
.globl _$s14AsyncLeafAwait6twice2SiyYaFTu
_$s14AsyncLeafAwait6twice2SiyYaFTu:
 .long _$s14AsyncLeafAwait5twiceSiyYaF-.
 .long 48
.text

// The value each resume funclet read from slot 16, passed through.
.p2align 2
.globl _$s14AsyncLeafAwait7observeyS2iF
_$s14AsyncLeafAwait7observeyS2iF:
 ret

// Parent and ResumeParent of a new context, then the context into x22.
.p2align 2
.globl _async_leaf_await_header
_async_leaf_await_header:
 stp x22,x8,[x0]
 mov x22,x0
 ret
// One child context at a time, from static storage.
.p2align 2
.globl _swift_task_alloc
_swift_task_alloc:
 adrp x9,_async_leaf_await_arena@PAGE
 add x0,x9,_async_leaf_await_arena@PAGEOFF
 ret

// C ABI adapters: x0 is the caller's context (at least 24 bytes). They
// install a ResumeParent that returns to them and enter the chain.
.p2align 2
.globl _async_leaf_await_run_handed
_async_leaf_await_run_handed:
 stp x22,x30,[sp,#-16]!
 mov x22,x0
 adr x8,_async_leaf_await_callback
 str x8,[x22,#8]
 bl _$s14AsyncLeafAwait6handedSiyYaF
 ldp x22,x30,[sp],#16
 ret
.p2align 2
.globl _async_leaf_await_run_stacked
_async_leaf_await_run_stacked:
 stp x22,x30,[sp,#-16]!
 mov x22,x0
 adr x8,_async_leaf_await_callback
 str x8,[x22,#8]
 bl _$s14AsyncLeafAwait7stackedSiyYaF
 nop
 ldp x22,x30,[sp],#16
 ret
_async_leaf_await_callback:
 ret

.section __TEXT,__swift_as_entry,regular,no_dead_strip
.p2align 2
.long _$s14AsyncLeafAwait6handedSiyYaF-.
.long _$s14AsyncLeafAwait12pointerWriteSiyYaF-.
.long _$s14AsyncLeafAwait7stackedSiyYaF-.
.long _$s14AsyncLeafAwait10stackWriteSiyYaF-.
.long _$s14AsyncLeafAwait6zeroedSiyYaF-.
.long _$s14AsyncLeafAwait9zeroWriteSiyYaF-.
.long _$s14AsyncLeafAwait6insideSiyYaF-.
.long _$s14AsyncLeafAwait5belowSiyYaF-.
.long _$s14AsyncLeafAwait5spillSiyYaF-.
.long _$s14AsyncLeafAwait6withinSiyYaF-.
.long _$s14AsyncLeafAwait4pastSiyYaF-.
.long _$s14AsyncLeafAwait10unrecordedSiyYaF-.
.long _$s14AsyncLeafAwait5aheadSiyYaF-.
.long _$s14AsyncLeafAwait5twiceSiyYaF-.
.section __TEXT,__swift_as_ret,regular,no_dead_strip
.p2align 2
.long _$s14AsyncLeafAwait6handedSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait7stackedSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait6zeroedSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait6insideSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait5belowSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait5spillSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait6withinSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait4pastSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait10unrecordedSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait5aheadSiyYaFTQ0_-.
.long _$s14AsyncLeafAwait5twiceSiyYaFTQ0_-.

.section __DATA,__bss
.p2align 4
_async_leaf_await_arena:
 .space 64
