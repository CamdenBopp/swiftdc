// A call to a runtime entry point declared never to return, with another
// branch's block laid out after it. The compiler puts no trap after a
// no-return call (LLVM's NoTrapAfterNoreturn on Mach-O), so the bytes that
// follow are not the call's continuation. Hand-written: swiftc ends each of
// its own no-return calls (`fatalError`, a failing `try!`) with `brk #1`.
//
// Every function takes x in x0 and has the same shape:
//
//     if x == 5 { goto tail }
//     if x != 0 { <the call> }     // nothing follows a call that never returns
//     else { mark(1); return }
//   tail:
//     mark(2); return
//
// True behaviour of `_terminal_direct(3)`: swift_errorInMain aborts, and
// mark(2) never runs. Of `_terminal_returning(3)`: swift_deallocObject
// returns, and mark(2) runs.
//
// The file is assembled twice: libTerminalCall binds the runtime names to
// libswiftCore, libTerminalCallShadow to terminalcallkit.c, whose functions
// of the same names return.
.text
.p2align 2

.globl _terminal_mark
_terminal_mark:
    adrp x8, _terminal_seen@PAGE
    str x0, [x8, _terminal_seen@PAGEOFF]
    ret

// bl to the no-return entry: no edge to `tail`.
.globl _terminal_direct
_terminal_direct:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #5
    b.eq 2f
    cbnz x0, 1f
    mov x0, #1
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret
1:  bl _swift_errorInMain
2:  mov x0, #2
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret

// The same through the pointer the import's slot holds.
.globl _terminal_through_slot
_terminal_through_slot:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #5
    b.eq 2f
    cbnz x0, 1f
    mov x0, #1
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret
1:  adrp x8, _swift_deletedMethodError@GOTPAGE
    ldr x8, [x8, _swift_deletedMethodError@GOTPAGEOFF]
    blr x8
2:  mov x0, #2
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret

// The block after the call sets the result: 7 is not what the aborting
// path returns.
.globl _terminal_value
_terminal_value:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #5
    b.eq 2f
    cbnz x0, 1f
    mov x0, #1
    ldp x29, x30, [sp], #16
    ret
1:  bl _swift_errorInMain
2:  mov x0, #7
    ldp x29, x30, [sp], #16
    ret

// A runtime entry that returns nothing and does return: the edge stays.
.globl _terminal_returning
_terminal_returning:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #5
    b.eq 2f
    cbnz x0, 1f
    mov x0, #1
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret
1:  mov x1, #16
    mov x2, #7
    bl _swift_deallocObject
2:  mov x0, #2
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret

// A call through a register nothing names: the edge stays.
.globl _terminal_unknown
_terminal_unknown:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp x0, #5
    b.eq 2f
    cbnz x0, 1f
    mov x0, #1
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret
1:  blr x1
2:  mov x0, #2
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret

// Straight-line code after the call, which no branch reaches: mark(2) is
// not something this function does.
.globl _terminal_straight
_terminal_straight:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _swift_errorInMain
    mov x0, #2
    bl _terminal_mark
    ldp x29, x30, [sp], #16
    ret

// The compiler's own shape, a trap after the call: one block, ending at
// the trap as before.
.globl _terminal_trapped
_terminal_trapped:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _swift_errorInMain
    brk #1

.data
.p2align 3
_terminal_seen:
    .quad 0
