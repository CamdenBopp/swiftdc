// Sprint G02-c. A tuple result with one generic element and one direct
// element returns the generic one through a buffer passed ahead of the
// formals, in x0, and the direct one in x0 (swift/lib/IRGen/GenCall.cpp:
// an indirect result beside a direct one is no sret):
//
//     split<A>(A, Int) -> (A, Int)   is   i64 (ptr %0, ptr %x, i64 %n, ptr %T)
//
// so x is x1, n is x2 and T's metadata x3. Built at -Onone and -O.

public protocol Marked { var mark: Int { get } }
extension Int: Marked { public var mark: Int { self &+ 1 } }

// Copies x into result.0; returns n + 3 beside it.
@inline(never) public func split<T>(_ x: T, _ n: Int) -> (T, Int) { (x, n &+ 3) }
// Copies x into result.0; returns 5n beside it.
@inline(never) public func count<T>(_ x: T, _ n: Int) -> (T, Int) { (x, n &* 5) }
// The direct element first: returns n - 7, and copies x into result.1.
@inline(never) public func flip<T>(_ n: Int, _ x: T) -> (Int, T) { (n &- 7, x) }
// Two formals after the buffer and a UInt beside it: returns m ^ n.
@inline(never) public func wide<T>(_ x: T, _ m: UInt, _ n: UInt) -> (T, UInt) { (x, m ^ n) }

// Controls: none of these is placed.
// Two buffers, x0 and x1 (sprint G02-d).
@inline(never) public func both<T, U>(_ t: T, _ u: U) -> (T, U) { (t, u) }
// The direct element is in d0.
@inline(never) public func real<T>(_ x: T, _ d: Double) -> (T, Double) { (x, d * 2) }
// Two direct elements beside the buffer.
@inline(never) public func triple<T>(_ x: T, _ n: Int) -> (T, Int, Int) { (x, n &+ 11, n &- 11) }
// A String is two direct words.
@inline(never) public func named<T>(_ x: T, _ s: String) -> (T, String) { (x, s) }
// No generic element: both words come back in x0 and x1.
@inline(never) public func plain(_ a: Int, _ b: Int) -> (Int, Int) { (b &+ 13, a &- 13) }

// A caller: its arguments are still not placed (the buffer is the
// callee's x0), so each reads `?`.
@inline(never) public func useSplit(_ k: Int) -> Int { split(k, k &+ 1).1 &+ 9 }
