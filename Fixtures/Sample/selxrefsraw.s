// See selxrefs.m. The shapes that are not sends.
.section __TEXT,__objc_methname,cstring_literals
L_ping: .asciz "ping:"
L_unused: .asciz "unusedSel"
.section __DATA,__objc_selrefs,literal_pointers,no_dead_strip
.p2align 3
L_ping_ref: .quad L_ping
L_unused_ref: .quad L_unused
.text
.p2align 2
// The selector in x1, and a call through a pointer nothing names: x2 is
// the caller's. No proof this is a send.
.globl _unknownDispatcher
_unknownDispatcher:
    stp x29, x30, [sp, #-16]!
    adrp x1, L_ping_ref@PAGE
    ldr x1, [x1, L_ping_ref@PAGEOFF]
    blr x2
    ldp x29, x30, [sp], #16
    ret
// The selref's address, formed and returned: no load of the selector.
.globl _addressOfSelref
_addressOfSelref:
    adrp x0, L_ping_ref@PAGE
    add x0, x0, L_ping_ref@PAGEOFF
    ret
