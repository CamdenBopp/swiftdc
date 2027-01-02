// A suspension that tail-calls the concurrency runtime with its arguments
// already in registers (-Onone, -O, -Osize).
//
// `checked` and `unsafeThrowing`: the continuation is set up in the function's
// own context and the function ends
//     add x0, x22, #0x10 ; b swift_continuation_await
// True behaviour: swift_continuation_await takes one argument, the
// continuation's context, in x0 (swift/include/swift/Runtime/Concurrency.h:
// 1100-1101). A call that lists nothing is false.
//
// `throwingLet`: the async let is finished on both the normal and the error
// path, so at -O the resume function in x2 comes from one of two blocks:
//     add x0, x22, #0x10 ; add x1, x22, #… ; add x3, x22, #… ;
//     b swift_asyncLet_finish
// True behaviour: swift_asyncLet_finish takes the async let, its result
// buffer, the resume function and a temporary context in x0 to x3, and the
// caller's context in x22 (Concurrency.h:506-510). It takes four, never none.
// The `swift_asyncLet_get_throwing` before it takes the same four
// (Concurrency.h:465-470), its resume function known at every level.

public enum SuspendError: Error { case bad }

@inline(never) func sink(_ c: CheckedContinuation<Int, Never>) { c.resume(returning: 41) }
@inline(never) func sinkThrowing(_ c: UnsafeContinuation<Int, Error>) { c.resume(throwing: SuspendError.bad) }
@inline(never) public func leafThrows(_ n: Int) async throws -> Int {
    if n == 9 { throw SuspendError.bad }
    return n &+ 1
}

@inline(never) public func checked() async -> Int {
    await withCheckedContinuation { c in sink(c) }
}

@inline(never) public func unsafeThrowing() async throws -> Int {
    try await withUnsafeThrowingContinuation { c in sinkThrowing(c) }
}

@inline(never) public func throwingLet(_ n: Int) async throws -> Int {
    async let a = leafThrows(n)
    return try await a &+ 3
}
