// A leaf function with no call, no branch and no store, whose result is
// eighty operations deep:
//
//     long lr_mix(long a, long b, long c) {
//         for 40 times: a = (a + b) ^ c;      // unrolled
//         return a;
//     }
//
// The tracer gives up on a value that deep, so nothing is known at the
// `ret`. The function still wrote x0 on the only path to it.
//
// lr_none writes no result register: `*p = 0` and nothing else.
    .text
    .globl _lr_mix
    .p2align 2
_lr_mix:
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    add x0, x0, x1
    eor x0, x0, x2
    ret

    .globl _lr_none
    .p2align 2
_lr_none:
    str xzr, [x0]
    ret
