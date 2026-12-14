/// The C functions the SDK declares never to return (`__dead2`, which is
/// `__attribute__((__noreturn__))`): read from the macOS SDK 27.0 headers
/// by preprocessing stdlib.h, unistd.h, assert.h, setjmp.h, err.h,
/// pthread.h and dispatch/dispatch.h and keeping each declaration that
/// carries the attribute. `__stack_chk_fail` has no header: the compiler
/// emits the call itself and libSystem's function aborts.
///
/// A contract of the system's own function. A caller has to prove its
/// callee is that function (`Instruction.Facts.namedABIContract`) before
/// relying on it: a library may export `abort` and return from it.
///
/// Left out on purpose: `objc_exception_throw`, `objc_exception_rethrow`,
/// `__cxa_throw`, `__cxa_rethrow` and `_Unwind_Resume`. They do not come
/// back to the next instruction either, but they continue at a landing
/// pad, and that edge is not modelled yet.
enum SDKCNeverReturns {
    static let names: Set<String> = [
        "_Exit", "__assert_rtn", "__stack_chk_fail", "_exit", "_longjmp", "abort",
        "dispatch_main", "err", "errc", "errx", "exit", "longjmp", "pthread_exit",
        "quick_exit", "siglongjmp", "verr", "verrc", "verrx",
    ]
}
