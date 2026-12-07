// A branch decided by another function's closure. M.g() calls closure #1
// of M.f() and calls M.h() when it returns true; the call is inlined
// into the condition. Shown as `closure #1 ()`, it read as g's own
// closure; the condition names the owner.
// True: if (closure #1 in M.f())() { M.h() }
    .text
    // closure #1 () -> Swift.Bool in M.f() -> () -> Swift.Bool
    .globl _$s1M1fSbycyFSbycfU_
    .p2align 2
_$s1M1fSbycyFSbycfU_:
    mov w0, #1
    ret

    // M.h() -> ()
    .globl _$s1M1hyyF
    .p2align 2
_$s1M1hyyF:
    ret

    // M.g() -> ()
    .globl _$s1M1gyyF
    .p2align 2
_$s1M1gyyF:
    stp x29, x30, [sp, #-0x10]!
    mov x29, sp
    bl _$s1M1fSbycyFSbycfU_
    tbz w0, #0, 1f
    bl _$s1M1hyyF
1:
    ldp x29, x30, [sp], #0x10
    ret
