// A pre- and a post-indexed store move their base register. The store
// after each writes through the moved register:
//   _preIndexed:  *(p + 8) = a, then *(p + 8) = b (p advanced by 8 first)
//   _postIndexed: *p = a, then *(p + 8) = b (p advanced by 8 after)
// A render that names the base `x0` at both stores reads as two
// different addresses for the first and the same one for the second.
    .text
    .globl _preIndexed
    .p2align 2
_preIndexed:
    str x1, [x0, #8]!
    str x2, [x0]
    ret

    .globl _postIndexed
    .p2align 2
_postIndexed:
    str x1, [x0], #8
    str x2, [x0]
    ret

// _redefined: the load gives x0 a value of its own after the writeback,
// so the store after it names that value, not a moved one.
    .globl _redefined
    .p2align 2
_redefined:
    str x1, [x0, #8]!
    ldr x0, [x3]
    str x2, [x0]
    ret
