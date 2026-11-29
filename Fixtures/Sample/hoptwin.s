// Two bodies shaped like transfers to the concurrency runtime, built twice.
//
// `_hop_owner`: a resume address in x0, an executor in x1 and x2, and a tail
// branch to `swift_task_switch`. `_wait_owner`: a resume address in x2 and a
// tail branch to `swift_task_future_wait`.
//
// libHopReal.dylib binds both names to libswift_Concurrency. True behaviour:
// the runtime resumes `_hop_resume` and `_wait_resume` in this context, so
// each owner suspends there.
//
// libHopTwin.dylib (-DTWIN) defines both names in the image. True behaviour:
// each twin returns to its caller, with 99 or 98 in x0, and never runs the
// address it was handed. Neither owner suspends and neither resume body is
// entered from it.
//
// libHopForeign.dylib imports both names from libHopProvider.dylib
// (-DPROVIDER: the twins alone), not from the runtime. True behaviour: as
// libHopTwin, the callee being another image's.
    .text
#ifndef PROVIDER
    .p2align 2
    .globl _hop_owner
_hop_owner:
    mov x19, #7
    str x19, [x22, #0x10]
    adrp x0, _hop_resume@PAGE
    add x0, x0, _hop_resume@PAGEOFF
    mov x1, #0
    mov x2, #0
    b _swift_task_switch

    .p2align 2
    .globl _hop_resume
_hop_resume:
    ldr x0, [x22, #0x10]
    add x0, x0, #35
    ldr x8, [x22, #8]
    ldr x22, [x22]
    br x8

    .p2align 2
    .globl _wait_owner
_wait_owner:
    mov x19, #11
    str x19, [x22, #0x18]
    ldr x1, [x22, #0x20]
    adrp x2, _wait_resume@PAGE
    add x2, x2, _wait_resume@PAGEOFF
    mov x3, #0
    b _swift_task_future_wait

    .p2align 2
    .globl _wait_resume
_wait_resume:
    ldr x0, [x22, #0x18]
    add x0, x0, #53
    ldr x8, [x22, #8]
    ldr x22, [x22]
    br x8

#endif

#if defined(TWIN) || defined(PROVIDER)
    .p2align 2
    .globl _swift_task_switch
_swift_task_switch:
    mov x0, #99
    ret

    .p2align 2
    .globl _swift_task_future_wait
_swift_task_future_wait:
    mov x0, #98
    ret
#endif
