// A typed error beside a result too large for registers. The error
// cannot share the result's registers, so the caller passes a buffer for
// it in the general register after the formals, and a throw stores the
// error's tag through it before returning with x21 set
// (swift/lib/IRGen/GenCall.cpp, the opaque pointer parameter after the
// error result). `one(_ k: Int) throws(Fault) -> Big` receives it in x1.
// Built at -Onone, -O and -Osize, with three authored bodies in
// typederrorbuffer.s.

public struct Big { public var a: UInt64, b: UInt64, c: UInt64, d: UInt64, e: UInt64 }
public enum Fault: Error { case low, mid, high }

@inline(never) public func note(_ n: Int) { print(n) }

// One throw: stores 2 through the buffer. throw .high.
@inline(never) public func one(_ k: Int) throws(Fault) -> Big {
    if k < 0 { throw .high }
    return Big(a: 1, b: 2, c: 3, d: 4, e: UInt64(truncatingIfNeeded: k))
}
// The buffer is behind two formals, in x2. throw .mid.
@inline(never) public func behindTwo(_ k: Int, _ j: Int) throws(Fault) -> Big {
    if k < j { throw .mid }
    return Big(a: 5, b: 6, c: 7, d: 8, e: UInt64(truncatingIfNeeded: k &+ j))
}
// No formal at all: the buffer is x0. throw .low.
nonisolated(unsafe) public var armed = false
@inline(never) public func none() throws(Fault) -> Big {
    if armed { throw .low }
    return Big(a: 9, b: 9, c: 9, d: 9, e: 9)
}
// Two throws: optimized, both store one register through the buffer in a
// shared block, and the value there is one tag or the other. Declined
// where that is so.
@inline(never) public func two(_ k: Int) throws(Fault) -> Big {
    if k < 0 { throw .high }
    if k == 0 { throw .mid }
    return Big(a: 1, b: 2, c: 3, d: 4, e: UInt64(truncatingIfNeeded: k))
}
// A float formal takes no general register: k is x0 and the buffer x1.
// throw .high.
@inline(never) public func afterFloat(_ x: Double, _ k: Int) throws(Fault) -> Big {
    if k < 0 { throw .high }
    return Big(a: 1, b: 2, c: 3, d: 4, e: UInt64(x))
}
// A result that fits registers: the error is in x0, as before. throw .mid.
@inline(never) public func small(_ k: Int) throws(Fault) -> UInt64 {
    if k < 0 { throw .mid }
    note(k)
    return UInt64(truncatingIfNeeded: k) &* 3
}

// Authored in typederrorbuffer.s, each throwing .high when k is 0:
// - storeThenCall(_:): a call runs between the store and the return.
// - storeThenStore(_:_:): another store, through the pointer formal,
//   follows the one through the buffer.
// - wordStore(_:): the store through the buffer is four bytes wide.
// - offsetStore(_:): the store is one byte past the buffer's start.
// - indexStore(_:): the store is at an index register from the buffer.
// Each is declined: the tag at the return is not proven.
