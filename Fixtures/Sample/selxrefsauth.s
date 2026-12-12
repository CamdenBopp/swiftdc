// arm64e only. See selxrefs.m. An arm64e selector stub is
//   adrp x1; ldr x1, [x1, #selref]
//   adrp x17; add x17, x17, #slot; ldr x16, [x17]; braa x16, x17
// with the slot bound to objc_msgSend. These three open the same way and
// are no send: the slot is puts', the discriminator register is not the
// slot's address, and the jump's operands are swapped. A call to any of
// them is a call to an unnamed stub. The linker emits none of these.
.section __TEXT,__objc_methname,cstring_literals
L_ping_a: .asciz "ping:"
.section __DATA,__objc_selrefs,literal_pointers,no_dead_strip
.p2align 3
L_ping_a_ref: .quad L_ping_a
// The slots the stubs load: one bound to puts, one to objc_msgSend.
.section __DATA,__data
.p2align 3
L_puts_slot: .quad _puts
L_messenger_slot: .quad _objc_msgSend

.section __TEXT,__objc_stubs,regular,pure_instructions
.p2align 5
L_puts_slot_stub:
    adrp x1, L_ping_a_ref@PAGE
    ldr x1, [x1, L_ping_a_ref@PAGEOFF]
    adrp x17, L_puts_slot@PAGE
    add x17, x17, L_puts_slot@PAGEOFF
    ldr x16, [x17]
    braa x16, x17
.p2align 5
L_other_discriminator_stub:
    adrp x1, L_ping_a_ref@PAGE
    ldr x1, [x1, L_ping_a_ref@PAGEOFF]
    adrp x16, L_messenger_slot@PAGE
    ldr x16, [x16, L_messenger_slot@PAGEOFF]
    adrp x17, L_ping_a_ref@PAGE
    braa x16, x17
.p2align 5
L_swapped_stub:
    adrp x1, L_ping_a_ref@PAGE
    ldr x1, [x1, L_ping_a_ref@PAGEOFF]
    adrp x17, L_messenger_slot@PAGE
    add x17, x17, L_messenger_slot@PAGEOFF
    ldr x16, [x17]
    braa x17, x16

.text
.p2align 2
.globl _callsPutsSlotStub
_callsPutsSlotStub:
    stp x29, x30, [sp, #-16]!
    bl L_puts_slot_stub
    ldp x29, x30, [sp], #16
    ret
.globl _callsOtherDiscriminatorStub
_callsOtherDiscriminatorStub:
    stp x29, x30, [sp, #-16]!
    bl L_other_discriminator_stub
    ldp x29, x30, [sp], #16
    ret
.globl _callsSwappedStub
_callsSwappedStub:
    stp x29, x30, [sp, #-16]!
    bl L_swapped_stub
    ldp x29, x30, [sp], #16
    ret
