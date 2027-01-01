// Probe C: indirect results ahead of the formals, and what follows them.
public protocol Q { func q() -> Int }
public struct S: Q { public var v: Int; public init(v: Int) { self.v = v }
  public func q() -> Int { v &* 3 } }
// an OptionSet: the compiler emits SetAlgebra witness thunks for it
public struct Opts: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
  public static let a = Opts(rawValue: 1); public static let b = Opts(rawValue: 2) }
@inline(never) public func sink(_ k: Int) { if k == 12345 { print(k) } }
// not generic: one address-only element beside a direct one, and two
@inline(never) public func anyInt(_ k: Int, _ j: Int) -> (Any, Int) { sink(k); return (k, j &+ 1) }
@inline(never) public func anyAny(_ k: Int, _ j: Int) -> (Any, Any) { sink(j); return (k, j) }
@inline(never) public func intAny(_ k: Int, _ j: Int) -> (Int, Any) { sink(k); return (j &+ 2, k) }
public final class N { public var n = 7; public init() {}
  @inline(never) public func anyInt(_ k: Int, _ j: Int) -> (Any, Int) { sink(k); return (n, j &+ k) }
  @inline(never) public func anyAny(_ k: Int, _ j: Int) -> (Any, Any) { sink(j); return (n, k) }
}
public struct V2 { public var a: Int; public var b: Int; public init(a: Int, b: Int) { self.a = a; self.b = b }
  @inline(never) public func anyInt(_ k: Int, _ j: Int) -> (Any, Int) { sink(k); return (a, j &+ b) }
}
open class Box<T> { public var t: T; public var n: Int; public init(_ t: T, _ n: Int) { self.t = t; self.n = n }
  @inline(never) public func tInt(_ k: Int) -> (T, Int) { sink(k); return (t, n &+ k) }
  @inline(never) public func tT(_ k: Int) -> (T, T) { sink(k); return (t, t) }
  @inline(never) public func own<U: Q>(_ u: U, _ k: Int) -> (U, Int) { sink(k); return (u, u.q() &+ k) }
}
public struct H<T> { public var t: T; public var n: Int
  public init(t: T, n: Int) { self.t = t; self.n = n }
  @inline(never) public func tInt(_ k: Int) -> (T, Int) { sink(k); return (t, n &+ k) }
  @inline(never) public func tT(_ k: Int) -> (T, T) { sink(k); return (t, t) }
  public var both: (T, Int) { (t, n) }
}
public protocol P { func p(_ k: Int) -> Int; func pairInt(_ k: Int) -> (Self, Int) }
extension P {
  @inline(never) public func ext(_ k: Int) -> Int { p(k) &+ 1 }
  @inline(never) public func extPairInt(_ k: Int) -> (Self, Int) { sink(k); return (self, p(k)) }
}
extension S: P { @inline(never) public func p(_ k: Int) -> Int { v &+ k }
  @inline(never) public func pairInt(_ k: Int) -> (S, Int) { (self, 9) } }
extension H where T: Q { @inline(never) public func cq(_ k: Int) -> Int { t.q() &+ k } }
// callers where the values are tracked
@inline(never) public func callFree(_ k: Int) -> Int {
  let a = anyInt(k &+ 10, 11); let b = anyAny(k &+ 12, 13); let c = intAny(k &+ 14, 15)
  return a.1 &+ c.0 &+ ((b.0 as? Int) ?? 0)
}
@inline(never) public func callN(_ o: N, _ k: Int) -> Int { o.anyInt(k &+ 20, 21).1 &+ ((o.anyAny(k &+ 22, 23).0 as? Int) ?? 0) }
@inline(never) public func callV2(_ v: V2, _ k: Int) -> Int { v.anyInt(k &+ 24, 25).1 }
@inline(never) public func callBox<T>(_ o: Box<T>, _ k: Int) -> Int { o.tInt(k &+ 30).1 &+ o.own(S(v: 1), k &+ 31).1 }
@inline(never) public func callH<T: Q>(_ h: H<T>, _ k: Int) -> Int { h.tInt(k &+ 40).1 &+ h.both.1 &+ h.cq(k &+ 41) }
@inline(never) public func callExt<T: P>(_ t: T, _ k: Int) -> Int { t.extPairInt(k &+ 50).1 &+ t.pairInt(k &+ 51).1 &+ t.ext(k &+ 52) }
// an unseeded caller: nothing tracked at the call
@inline(never) public func callUntracked<T: P>(_ h: H<T>, _ k: Int) -> Int { h.t.ext(h.n &+ k) }
@inline(never) public func callOpts(_ o: inout Opts) -> Bool { o.insert(.a).inserted }
@inline(never) public func top(_ k: Int) -> Int {
  var o = Opts.b
  return callFree(k) &+ callN(N(), k) &+ callV2(V2(a: 1, b: 2), k) &+ callBox(Box(S(v: k), 3), k)
    &+ callH(H(t: S(v: k), n: 4), k) &+ callExt(S(v: k), k) &+ callUntracked(H(t: S(v: k), n: 5), k) &+ (callOpts(&o) ? 1 : 0)
}
