// What a straight-line loop's registers hold after it. Each lap is
// `s += *p++` while --n, with the sum in x5, so the loop's update reads
// `x1 = (x1 - 1); x5 = (x5 + mem64[x0]); x0 = (x0 + 8)` and x5 holds the
// sum the last lap left when the loop ends.
//
//   le_ret     returns x5 through a move: return x5.
//   le_plus    returns x5 + 1 without changing x5: return (x5 + 1).
//   le_bump    adds one to x5 and returns it. x5 no longer holds the
//              loop's last value, so `x5` names neither: return ?.
//   le_after   moves x5 to x0, then changes x5 before returning: the x0
//              returned is the loop's x5, which the register x5 no longer
//              holds, so nothing is claimed: return ?.
//   le_next    leaves the loop into a second block before returning x5
//              (a branch over a trap): return x5.
//   le_joined  the block after the loop is also entered from before it,
//              where x5 is not the loop's: return ?.
//   le_later   as le_after, but returns from a second block: the move
//              and the change happen before the branch, return ?.
//   le_merge   a later block is entered from the loop's way out and from
//              a block that zeroes x5: return ?.
//   le_scratch returns x9, which each lap loads before it reads it, so the
//              loop carries nothing in it and names nothing: return ?.
    .text
    .macro count
    ldr x1, [x2]
    mov x5, #0
    .endm
    .macro lap
1:  ldr x9, [x0], #8
    add x5, x5, x9
    subs x1, x1, #1
    b.ne 1b
    .endm

    .globl _le_ret
    .p2align 2
_le_ret:
    count
    lap
    mov x0, x5
    ret

    .globl _le_plus
    .p2align 2
_le_plus:
    count
    lap
    add x0, x5, #1
    ret

    .globl _le_bump
    .p2align 2
_le_bump:
    count
    lap
    add x5, x5, #1
    mov x0, x5
    ret

    .globl _le_after
    .p2align 2
_le_after:
    count
    lap
    mov x0, x5
    mov x5, #7
    ret

    .globl _le_next
    .p2align 2
_le_next:
    count
    lap
    cbz x3, 2f
    mov x0, x5
    ret
2:  brk #1

    .globl _le_joined
    .p2align 2
_le_joined:
    count
    cbz x3, 3f
    lap
3:  mov x0, x5
    ret

    .globl _le_later
    .p2align 2
_le_later:
    count
    lap
    mov x0, x5
    add x5, x5, #1
    cbz x3, 2f
    ret
2:  brk #1

    .globl _le_scratch
    .p2align 2
_le_scratch:
    count
    lap
    mov x0, x9
    ret

    .globl _le_merge
    .p2align 2
_le_merge:
    count
    lap
    cbz x3, 3f
    mov x5, #0
3:  mov x0, x5
    ret
