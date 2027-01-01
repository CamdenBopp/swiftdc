// Probe E: requirement order with a marker protocol when the module sorts
// after Swift, a multi-word value self behind the formals, fulfilment from a
// class formal, and a struct method whose formal is a class of its parameter.
public protocol Q { func q() -> Int }
public protocol R { func r() -> Int }
public struct S: Q, R, Sendable { public var v: Int; public init(v: Int) { self.v = v }
  public func q() -> Int { v &* 3 }
  public func r() -> Int { v &* 5 } }
open class Box<T> { public var t: T; public init(_ t: T) { self.t = t } }
// Sendable sorts before Zz.Q here: the Q table is the first table passed
@inline(never) public func mk<A: Sendable & Q>(_ a: A, _ k: Int) -> Int { a.q() &+ k }
@inline(never) public func mk3<A: Sendable & Q, B: R>(_ a: A, _ b: B, _ k: Int) -> Int { a.q() &+ b.r() &+ k }
// class formal supplies A; B and its table follow the formals
@inline(never) public func keep<A, B: Q>(_ b: Box<A>, _ c: B, _ k: Int) -> Int { c.q() &+ k &+ MemoryLayout<A>.size }
@inline(never) public func keepOpt<A, B: Q>(_ b: Box<A>?, _ c: B, _ k: Int) -> Int { c.q() &+ k &+ MemoryLayout<A>.size }
extension String {
  @inline(never) public func tagged<T: Q>(_ t: T, _ k: Int) -> Int { t.q() &+ k &+ utf8.count }
}
public struct H<T> { public var t: T; public var n: Int
  public init(t: T, n: Int) { self.t = t; self.n = n }
  @inline(never) public func withBox(_ b: Box<T>, _ k: Int) -> Int { n &+ k &+ MemoryLayout<T>.size }
}
extension H where T: Sendable, T: Q {
  @inline(never) public func sq(_ k: Int) -> Int { t.q() &+ k }
}
public struct G: Q { public var a: Int; public var b: Int; public init(a: Int, b: Int) { self.a = a; self.b = b }
  public func q() -> Int { a &+ b }
  @inline(never) public func gen<U: Q>(_ u: U, _ k: Int) -> Int { u.q() &+ k &+ a &- b }
}
@inline(never) public func callers<T: Q & Sendable>(_ t: T, _ s: String, _ k: Int) -> Int {
  var n = mk(t, k &+ 90)
  n &+= mk3(t, S(v: 1), k &+ 91)
  n &+= keep(Box(t), S(v: 2), k &+ 92)
  n &+= keepOpt(Box(t), S(v: 3), k &+ 93)
  n &+= s.tagged(S(v: 4), k &+ 94)
  n &+= H(t: t, n: k).withBox(Box(t), k &+ 95)
  n &+= H(t: t, n: k).sq(k &+ 96)
  n &+= G(a: k, b: 1).gen(t, k &+ 97)
  return n
}
@inline(never) public func top(_ k: Int) -> Int { callers(S(v: k), "abc", k) }
