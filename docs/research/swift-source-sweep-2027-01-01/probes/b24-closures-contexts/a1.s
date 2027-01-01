// Hand-assembled (not swiftc output): the body a post-increment counter
// closure `{ let old = c; c &+= 1; return old }` would have once inlined
// into its forwarder. Symbol borrowed from probe 1's counter forwarder.
.text
.globl _$s2P17counterSiycyFSiycfU_TA
.p2align 2
_$s2P17counterSiycyFSiycfU_TA:
    ldr x0, [x20, #0x10]
    add x8, x0, #1
    str x8, [x20, #0x10]
    ret
