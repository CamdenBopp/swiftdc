// A hand-assembled control for copyresult.swift. The symbol demangles to
// `CopyOther.one<A>(A) -> CopyOther.One<A>` and the body is the one swiftc
// gives `duplicate<A>(A) -> A` at -Onone: one initializeWithCopy through
// A's witness table with the result pointer as destination. swiftc itself
// copies into a local first for `One<A>`, so this shape is written by hand.
//
// TRUE: the result buffer holds a copy of an A. Nothing here proves that an
// A is the whole of a One<A>, so the return stays declined.
.text
.globl _$s9CopyOther3oneyAA3OneVyxGxlF
.p2align 2
_$s9CopyOther3oneyAA3OneVyxGxlF:
  sub sp, sp, #0x30
  stp x29, x30, [sp, #0x20]
  add x29, sp, #0x20
  str x8, [sp]
  mov x2, x0
  ldr x0, [sp]
  str x2, [sp, #0x8]
  mov x2, x1
  ldr x1, [sp, #0x8]
  ldur x8, [x2, #-0x8]
  ldr x8, [x8, #0x10]
  blr x8
  ldp x29, x30, [sp, #0x20]
  add sp, sp, #0x30
  ret
