// Hand-assembled probes of initializeWithCopy's returned pointer (sprint
// #134, G04-b). The copy witness returns its destination, so after
// `initializeWithCopy(&result, arg0, A)` x0 is the result pointer.
//
// CopyEscape.handOn<A>(A) -> A: copies into the result, then passes the
// witness's returned x0 to CopyEscape.sink(UnsafeRawPointer), which may
// write the result. TRUE: the result is a copy of arg0 only if sink leaves
// it alone, which nothing proves: the return is declined.
//
// CopyEscape.keep<A>(A) -> A: the same copy, then sink(nil): the result
// pointer never escapes. TRUE: the result is a copy of arg0.
.text
.globl _$s10CopyEscape4sinkyySVF
.p2align 2
_$s10CopyEscape4sinkyySVF:
  ret

.globl _$s10CopyEscape6handOnyxxlF
.p2align 2
_$s10CopyEscape6handOnyxxlF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x2, x1
  mov x1, x0
  mov x0, x8
  ldur x9, [x2, #-8]
  ldr x9, [x9, #0x10]
  blr x9
  bl _$s10CopyEscape4sinkyySVF
  ldp x29, x30, [sp], #16
  ret

.globl _$s10CopyEscape4keepyxxlF
.p2align 2
_$s10CopyEscape4keepyxxlF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x2, x1
  mov x1, x0
  mov x0, x8
  ldur x9, [x2, #-8]
  ldr x9, [x9, #0x10]
  blr x9
  mov x0, #0
  bl _$s10CopyEscape4sinkyySVF
  ldp x29, x30, [sp], #16
  ret
