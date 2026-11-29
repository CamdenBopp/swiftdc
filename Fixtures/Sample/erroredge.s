// A rethrow has no hook: the caller tests x21 after a throwing call and
// leaves with it as it is. A synchronous function that returns with x21
// nonzero has thrown, so an exit every path reaches by the nonzero edge of
// a full-width `cbnz x21`, with x21 unwritten since, is a throw.
// Hand-written: each function is `ErrorEdge.<name>(Int) throws -> Int`
// and calls risky, which throws for a negative n (x21 = n) and returns
// n * 2 otherwise.
//
// - own: the error path has its own epilogue. Throws risky's error;
//   otherwise returns risky(n) + 1.
// - cleanup: the error path calls free(0), which preserves x21, then
//   joins the shared epilogue. The same behaviour as own.
// - shared: the error edge of the test goes straight to the shared
//   epilogue, as swiftc lays it out. True behaviour as own, but the test
//   block has two ways out, so no throw can be printed at its end.
// - written: the error path sets x21 from x19. What it then holds is not
//   the tested error.
// - zeroed: the error path clears x21 and returns: the error is swallowed,
//   and the result is whatever x0 was.
// - narrow: the test is of w21. The high half is not proven nonzero or
//   zero either way.
// - called: the error path calls through x8, which may write x21.
// - late: as cleanup, but the shared epilogue itself sets x21 from x20
//   before returning: no path's x21 is the tested error there.
// - after: as cleanup, but the shared epilogue calls through x8 first.
// - both: two error paths and no other into a block that calls through
//   x8 before returning. Every path is an error edge, and the call may
//   still have written x21.
// - waited: own's body under an async name. An async function's error is
//   not in x21, so the edge proves nothing.
.text
.p2align 2
.globl _$s9ErrorEdge5riskyyS2iKF
_$s9ErrorEdge5riskyyS2iKF:
    tbnz x0, #63, 1f
    lsl x0, x0, #1
    ret
1:  mov x21, x0
    ret

.globl _$s9ErrorEdge3ownyS2iKF
_$s9ErrorEdge3ownyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge7cleanupyS2iKF
_$s9ErrorEdge7cleanupyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
2:  ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    bl _free
    b 2b

.globl _$s9ErrorEdge6sharedyS2iKF
_$s9ErrorEdge6sharedyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge7writtenyS2iKF
_$s9ErrorEdge7writtenyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov x21, x19
    ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge6zeroedyS2iKF
_$s9ErrorEdge6zeroedyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov x21, #0
    ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge6narrowyS2iKF
_$s9ErrorEdge6narrowyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz w21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge6calledyS2iKF
_$s9ErrorEdge6calledyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  blr x8
    ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge4lateyS2iKF
_$s9ErrorEdge4lateyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
2:  mov x21, x20
    ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    bl _free
    b 2b

.globl _$s9ErrorEdge5afteryS2iKF
_$s9ErrorEdge5afteryS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
2:  blr x8
    ldp x29, x30, [sp], #16
    ret
1:  mov x0, #0
    bl _free
    b 2b

.globl _$s9ErrorEdge4bothyS2iKF
_$s9ErrorEdge4bothyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x19, x0
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  tbnz x19, #0, 3f
    mov x0, #0
    bl _free
    b 2f
3:  mov x0, #1
    b 2f
2:  blr x8
    ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge6waitedyS2iYaKF
_$s9ErrorEdge6waitedyS2iYaKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret
