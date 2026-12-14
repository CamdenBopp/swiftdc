// Sprint L04-a. A tuple formal is expanded: each element is its own
// lowered argument, in order, in the next register of its bank
// (swift/lib/SIL/IR/SILFunctionType.cpp, the tuple case of the formal
// parameter visitor). `pairThen(_ p: (a: Int, b: Int), _ k: Int)` has
// p.a in x0, p.b in x1 and k in x2.
// Built at -Onone and -O.

@inline(never) public func sink(_ n: Int) -> Int { n &* 7 }
nonisolated(unsafe) public var lastReal = 0.0
@inline(never) public func note(_ d: Double) { lastReal = d }

// p.a is x0, p.b is x1, k is x2. Returns sink(p.a) + p.b + k.
@inline(never) public func pairThen(_ p: (a: Int, b: Int), _ k: Int) -> Int { sink(p.a) &+ p.b &+ k }
// k is x0, p.a is x1, p.b is x2. Returns sink(k) + p.a - p.b.
@inline(never) public func thenPair(_ k: Int, _ p: (a: Int, b: Int)) -> Int { sink(k) &+ p.a &- p.b }
// No labels: the elements are p.0 and p.1. Returns sink(p.1) ^ p.0 ^ k.
@inline(never) public func plainPair(_ p: (Int, Int), _ k: Int) -> Int { sink(p.1) ^ p.0 ^ k }
// The banks fill apart: p.n is x0, p.d is d0, k is x1. Notes p.d, returns sink(p.n) - k.
@inline(never) public func mixedThen(_ p: (n: Int, d: Double), _ k: Int) -> Int { note(p.d); return sink(p.n) &- k }
// Five elements are five registers: no four-word limit applies to
// separate arguments. k is x5. Returns sink(p.e) + p.a + k.
@inline(never) public func fiveThen(_ p: (a: Int, b: Int, c: Int, d: Int, e: Int), _ k: Int) -> Int {
    sink(p.e) &+ p.a &+ k &+ (p.b & p.c & p.d)
}

// Controls.
// An inout tuple is one address, not its elements: no element is named.
// Returns sink(k) after p.a += k.
@inline(never) public func bump(_ p: inout (a: Int, b: Int), _ k: Int) -> Int { p.a &+= k; return sink(k) }
// A String element is two words of its own: not placed here.
@inline(never) public func named(_ p: (s: String, n: Int), _ k: Int) -> Int { sink(p.n) &+ k &+ p.s.utf8.count }
// A nested tuple element: not placed here.
@inline(never) public func nested(_ p: (a: (Int, Int), b: Int), _ k: Int) -> Int { sink(p.a.0) &+ p.a.1 &+ p.b &+ k }
// The tuple does not fit in the registers left after seven Ints.
@inline(never) public func late(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                _ p: (a: Int, b: Int), _ k: Int) -> Int {
    sink(a) &+ b &+ c &+ d &+ e &+ f &+ g &+ p.a &+ p.b &+ k
}
