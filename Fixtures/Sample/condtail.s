// A conditional branch to another function: a tail call on the path it
// is taken on (condtail.s, hand-written; a linker's branch folding and
// hand-written runtime code make this shape, a compiler rarely does).
//
// `_ct_pick`: `cmp x0, #10; b.gt _ct_high; b _ct_low` is
//     x > 10 ? ct_high(…) : ct_low(…)
// Dropping the conditional branch read as an unconditional `ct_low(…)`.
// `_ct_zero`: `cbz x0, _ct_high; b _ct_low` is x == 0 ? ct_high : ct_low.
// `CondTail.pick(Swift.Int) -> Swift.Int`: the same body under a Swift
// signature, whose result is whatever the callee returns.
// `_ct_again`: `subs x0, x0, #1; b.ne _ct_again; ret` branches to its own
// entry, a named target inside the function: a loop, not a call out.
// `_ct_into`: `b.gt` into the middle of `_ct_low`, a target with no name.
// `_ct_local`: the control. Its conditional branch stays inside the
// function, an ordinary `if`.
	.text
	.p2align 2
	.globl _ct_high
_ct_high:
	add	x0, x0, #1
	ret
	.globl _ct_low
_ct_low:
	sub	x0, x0, #1
2:
	ret
	.globl _ct_pick
_ct_pick:
	cmp	x0, #10
	b.gt	_ct_high
	b	_ct_low
	.globl _ct_zero
_ct_zero:
	cbz	x0, _ct_high
	b	_ct_low
	.globl _$s8CondTail4pickyS2iF
_$s8CondTail4pickyS2iF:
	cmp	x0, #10
	b.gt	_ct_high
	b	_ct_low
	.globl _ct_again
_ct_again:
	subs	x0, x0, #1
	b.ne	_ct_again
	ret
	.globl _ct_into
_ct_into:
	cmp	x0, #10
	b.gt	2b
	b	_ct_low
	.globl _ct_local
_ct_local:
	cmp	x0, #10
	b.gt	1f
	mov	x0, #7
	ret
1:
	mov	x0, #9
	ret
