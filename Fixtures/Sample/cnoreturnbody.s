// Hand-written edges of "a function of the image that never returns".
//
// noreturn_spin(x): x != 0 calls noreturn_spin_a, which only branches to
// noreturn_spin_b, which only branches back. Neither has a return, and
// neither reaches a function proved never to return: the cycle proves
// nothing, so the call keeps its fall-through edge.
//
// noreturn_trapped(x): x != 0 calls noreturn_die (puts nothing, calls
// abort) and the next instruction is a trap, the shape swiftc emits after
// a call that returns Never. The block already ends at the trap, so the
// call is not cut.
//
// noreturn_chain(x): x != 0 calls noreturn_chain_a, which ends on a call to
// noreturn_chain_b, which ends on abort. The caller's body comes first in
// the image, so its proof waits on the later one's.
.text
.p2align 2
_noreturn_chain_a:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _noreturn_chain_b
_noreturn_chain_b:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _abort

.globl _noreturn_chain
_noreturn_chain:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w0, 1f
    bl _noreturn_chain_a
1:
    bl _noreturn_g
    ldp x29, x30, [sp], #16
    ret

_noreturn_spin_a:
    b _noreturn_spin_b
_noreturn_spin_b:
    b _noreturn_spin_a

.globl _noreturn_spin
_noreturn_spin:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w0, 1f
    bl _noreturn_spin_a
1:
    bl _noreturn_g
    ldp x29, x30, [sp], #16
    ret

_noreturn_die:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _abort

.globl _noreturn_trapped
_noreturn_trapped:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cbz w0, 1f
    bl _noreturn_die
    brk #1
1:
    bl _noreturn_g
    ldp x29, x30, [sp], #16
    ret
