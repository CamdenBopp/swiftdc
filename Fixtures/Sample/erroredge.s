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
//   epilogue, as swiftc lays it out. True behaviour as own. The test
//   block has two ways out, so the throw belongs to the edge, not to the
//   block's end.
// - looped: risky is called in a loop, and its error edge leaves the loop
//   for the epilogue the normal exit shares. True behaviour: the sum of
//   risky(n), risky(n - 1), ... risky(1), or risky's first error.
// - parked: after the test, x21 (zero on this path) is parked in x20
//   around a call and put back: `mov x20, x21; bl free; mov x21, x20`,
//   as swiftc does around a call that takes an error argument. True
//   behaviour: throws risky's error; otherwise free(0), risky(n) + 1.
// - parkedNarrow: the same with `mov w20, w21`, which is not the whole
//   register. parkedLost: x20 is written between. parkedScratch: the copy
//   is in x9, which a call does not keep.
// - compared: own's test spelled `cmp x21, #0; b.ne`. The same behaviour.
// - comparedNarrow: `cmp w21, #0`. comparedOther: `cmp x21, #1`.
// - comparedStale: another flag setter (`cmp x0, #3`) comes after the
//   compare, so the branch reads its flags, not the error's.
// - sharedLate: the same, but the shared epilogue sets x21 from x20 before
//   returning: the edge proves nothing about what is returned.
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

.globl _$s9ErrorEdge10sharedLateyS2iKF
_$s9ErrorEdge10sharedLateyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    add x0, x0, #1
1:  mov x21, x20
    ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge6loopedyS2iKF
_$s9ErrorEdge6loopedyS2iKF:
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    mov x19, x0
    mov x20, #0
1:  cbz x19, 2f
    mov x0, x19
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 3f
    add x20, x20, x0
    sub x19, x19, #1
    b 1b
2:  mov x0, x20
3:  ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret

.globl _$s9ErrorEdge6parkedyS2iKF
_$s9ErrorEdge6parkedyS2iKF:
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    mov x19, x0
    mov x20, x21
    mov x0, #0
    bl _free
    mov x21, x20
    add x0, x19, #1
1:  ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret

.globl _$s9ErrorEdge12parkedNarrowyS2iKF
_$s9ErrorEdge12parkedNarrowyS2iKF:
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    mov x19, x0
    mov w20, w21
    mov x0, #0
    bl _free
    mov w21, w20
    add x0, x19, #1
1:  ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret

.globl _$s9ErrorEdge10parkedLostyS2iKF
_$s9ErrorEdge10parkedLostyS2iKF:
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    mov x19, x0
    mov x20, x21
    mov x0, #0
    bl _free
    add x20, x19, #1
    mov x21, x20
    add x0, x19, #1
1:  ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret

.globl _$s9ErrorEdge13parkedScratchyS2iKF
_$s9ErrorEdge13parkedScratchyS2iKF:
    stp x20, x19, [sp, #-32]!
    stp x29, x30, [sp, #16]
    add x29, sp, #16
    bl _$s9ErrorEdge5riskyyS2iKF
    cbnz x21, 1f
    mov x19, x0
    mov x9, x21
    mov x0, #0
    bl _free
    mov x21, x9
    add x0, x19, #1
1:  ldp x29, x30, [sp, #16]
    ldp x20, x19, [sp], #32
    ret

.globl _$s9ErrorEdge8comparedyS2iKF
_$s9ErrorEdge8comparedyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cmp x21, #0
    b.ne 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge14comparedNarrowyS2iKF
_$s9ErrorEdge14comparedNarrowyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cmp w21, #0
    b.ne 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge13comparedOtheryS2iKF
_$s9ErrorEdge13comparedOtheryS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cmp x21, #1
    b.ne 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret

.globl _$s9ErrorEdge13comparedStaleyS2iKF
_$s9ErrorEdge13comparedStaleyS2iKF:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _$s9ErrorEdge5riskyyS2iKF
    cmp x21, #0
    cmp x0, #3
    b.ne 1f
    add x0, x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  ldp x29, x30, [sp], #16
    ret
