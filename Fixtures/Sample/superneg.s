// Hand-assembled calls through a resilient class's method lookup function
// (sprint #136, F04-b), linked against libSuperKit. The lookup returns
// what the named class's vtable holds for a descriptor of that class.
// TRUE: `same` calls SuperKit.Base.f, its metadata, lookup and descriptor
// all Base's. `wrongMeta` passes Other's metadata to Base's lookup,
// `wrongDesc` passes Other's descriptor, and `wrongLookup` asks Other's
// lookup about Base's metadata and descriptor: none of those is a proven
// Base.f, and each must stay unresolved.
.text

.globl _$s8SuperNeg4sameSiyF
.p2align 2
_$s8SuperNeg4sameSiyF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x0, #0
  bl _$s8SuperKit4BaseCMa
  adrp x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGE
  ldr x1, [x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGEOFF]
  bl _$s8SuperKit4BaseCMu
  blr x0
  ldp x29, x30, [sp], #16
  ret

.globl _$s8SuperNeg9wrongMetaSiyF
.p2align 2
_$s8SuperNeg9wrongMetaSiyF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x0, #0
  bl _$s8SuperKit5OtherCMa
  adrp x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGE
  ldr x1, [x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGEOFF]
  bl _$s8SuperKit4BaseCMu
  blr x0
  ldp x29, x30, [sp], #16
  ret

.globl _$s8SuperNeg9wrongDescSiyF
.p2align 2
_$s8SuperNeg9wrongDescSiyF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x0, #0
  bl _$s8SuperKit4BaseCMa
  adrp x1, _$s8SuperKit5OtherC1fSiyFTq@GOTPAGE
  ldr x1, [x1, _$s8SuperKit5OtherC1fSiyFTq@GOTPAGEOFF]
  bl _$s8SuperKit4BaseCMu
  blr x0
  ldp x29, x30, [sp], #16
  ret

.globl _$s8SuperNeg11wrongLookupSiyF
.p2align 2
_$s8SuperNeg11wrongLookupSiyF:
  stp x29, x30, [sp, #-16]!
  mov x29, sp
  mov x0, #0
  bl _$s8SuperKit4BaseCMa
  adrp x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGE
  ldr x1, [x1, _$s8SuperKit4BaseC1fSiyFTq@GOTPAGEOFF]
  bl _$s8SuperKit5OtherCMu
  blr x0
  ldp x29, x30, [sp], #16
  ret
