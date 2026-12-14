// A function value comes back as two words: its code in x0 and its
// context in x1. A caller that invokes it moves the context to x20 and
// branches through the code (`mov x20, x1; blr x8`, unoptimized). The two
// words are one value only when they come from the same call.
//
// True behaviour:
//   once(k, a)       == a + k                 make(k)(a)
//   twice(k, a, b)   == (a + k) + (b + k)     one closure, called twice
//   mixed(k, a)      == (a + k) + (a * k)     two closures, each its own
//   handOn(k, a)     == a + k                 apply(make(k), a)
//   onceC(a)         == a + 1                 a C function pointer: one
//                                             word, no context
// Optimized, the compiler knows `make`'s closure and reads `k` back out of
// the context, so no call through the result is left.
// thickresult.s adds bodies no compiler emits for this source.

@inline(never) public func make(_ k: Int) -> (Int) -> Int { { $0 &+ k } }
@inline(never) public func other(_ k: Int) -> (Int) -> Int { { $0 &* k } }
@inline(never) public func makeC() -> @convention(c) (Int) -> Int { { $0 &+ 1 } }
public struct Words { public var a: Int; public var b: Int }
@inline(never) public func words(_ k: Int) -> Words { Words(a: k, b: k &+ 1) }
@inline(never) public func apply(_ f: (Int) -> Int, _ a: Int) -> Int { f(a) }

@inline(never) public func once(_ k: Int, _ a: Int) -> Int { make(k)(a) }
@inline(never) public func twice(_ k: Int, _ a: Int, _ b: Int) -> Int {
    let f = make(k)
    return f(a) &+ f(b)
}
@inline(never) public func mixed(_ k: Int, _ a: Int) -> Int {
    let f = make(k)
    let g = other(k)
    return f(a) &+ g(a)
}
@inline(never) public func handOn(_ k: Int, _ a: Int) -> Int { apply(make(k), a) }
@inline(never) public func onceC(_ a: Int) -> Int { makeC()(a) }
