// A store through a register an `mrs` just wrote. The tracer does not
// model system registers, so the value is unknown and the store printed
// the raw register name, which a condition above had bound to another
// value: `if (x0 == 0) { mem64[x0 + 0x18] = 0 }` read as a store through
// null. True behaviour: each store writes TPIDRRO_EL0 (the thread
// pointer) plus its offset. tlsmark is the shape of the iOS 12
// `swift_getOrigOfReplaceable50` shim (a GOT slot tested, then x8
// redefined); tlsarg is a leaf; tlscall goes through the full
// enrichment because it makes a call.
.text
.globl _tlsmark
.p2align 2
_tlsmark:
  adrp x8, _slot@PAGE
  ldr x8, [x8, _slot@PAGEOFF]
  cbz x8, 1f
  ret
1:
  mrs x8, TPIDRRO_EL0
  ldr x9, [x8, #0x330]
  orr x9, x9, #1
  str x9, [x8, #0x330]
  ret

.globl _tlsarg
.p2align 2
_tlsarg:
  cbnz x0, 1f
  mrs x0, TPIDRRO_EL0
  str xzr, [x0, #0x18]
1:
  ret

.globl _tlscall
.p2align 2
_tlscall:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  bl _tlsarg
  cbnz x0, 1f
  mrs x0, TPIDRRO_EL0
  str xzr, [x0, #0x20]
1:
  ldp x29, x30, [sp], #16
  ret

.data
.globl _slot
.p2align 3
_slot:
  .quad 0
