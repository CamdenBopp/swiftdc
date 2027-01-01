// Probe 5: more closure literals at an opaque abstraction pattern, where a
// register the natural layout gives to a formal holds something else.
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gapply<T, U>(_ x: T, _ f: (T) -> U) -> U { f(x) }
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gpair<T, U>(_ x: T, _ y: U, _ f: (T, U) -> Int) -> Int { f(x, y) }
public var last: Any = 0
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gsink<T>(_ x: T) -> Int { last = x; return 1 }
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }

// (Double, Int): x0 = &a, x1 = &b. Natural: d0 = a, x0 = b. Passes a, adds b.
public func oMixed(_ d: Double, _ i: Int) -> Int { gpair(d, i) { a, b in gsink(a) &+ b } }
// (String, Int): x0 = &a, x1 = &b. Natural: x0, x1 = a, x2 = b. Passes b.
public func oStrPass(_ s: String, _ i: Int) -> Int { gpair(s, i) { a, b in gsink(b) } }
// ((Int, Int)) and a capture: x0 = &p, x1 = k. Natural: x0, x1 = p, x2 = k.
public func oTuple(_ i: Int, _ j: Int, _ k: Int) -> Int { gapply((i, j)) { p in consume(k, p.0) } }
// (String) and a capture: x0 = &s, x1 = k. Natural: x0, x1 = s, x2 = k.
public func oStrCap(_ s: String, _ k: Int) -> Int { gapply(s) { _ in consume(k, 5) } }
// (String) and two captures: x0 = &s, x1 = k, x2 = j.
public func oStrCap2(_ s: String, _ k: Int, _ j: Int) -> Int { gapply(s) { _ in consume(k, j) } }
// the natural pattern for contrast: x0, x1 = s, x2 = k
@inline(never) public func takeStr(_ f: (String) -> Int) -> Int { f("abcdefghijklmnopqrstuvwxyz") }
public func nStrCap(_ k: Int) -> Int { takeStr { _ in consume(k, 5) } }
