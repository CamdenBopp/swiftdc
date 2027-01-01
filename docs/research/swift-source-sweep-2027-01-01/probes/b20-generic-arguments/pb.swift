// Probe B: methods. Where Self metadata, the type's parameters and tables go.
public protocol Q { func q() -> Int }
public protocol P {
  func p(_ k: Int) -> Int
  func pair(_ k: Int) -> (Self, Self)          // two indirect results: x0, x1 before k
  func gen<U: Q>(_ u: U, _ k: Int) -> Int      // U metadata, U: Q before Self metadata, Self table
}
extension P {
  @inline(never) public func ext(_ k: Int) -> Int { p(k) &+ 1 }
  @inline(never) public func extPair(_ k: Int) -> (Self, Self) { (self, self) }
  @inline(never) public func extPairInt(_ k: Int) -> (Self, Int) { (self, p(k)) }
  @inline(never) public func extGen<U: Q>(_ u: U, _ k: Int) -> Int { u.q() &+ p(k) }
  @inline(never) public static func extStatic(_ k: Int) -> Int { k &+ MemoryLayout<Self>.size }
}
extension P where Self: AnyObject {
  @inline(never) public func extObj(_ k: Int) -> Int { p(k) &+ 3 }
}
public struct S: P, Q { public var v: Int; public init(v: Int) { self.v = v }
  public func q() -> Int { v &* 3 }
  @inline(never) public func p(_ k: Int) -> Int { v &+ k }
  @inline(never) public func pair(_ k: Int) -> (S, S) { (S(v: v &+ k), S(v: k)) }
  @inline(never) public func gen<U: Q>(_ u: U, _ k: Int) -> Int { u.q() &+ k &+ v }
}
public final class C: P { public var v = 4; public init() {}
  public func p(_ k: Int) -> Int { v &+ k }
  public func pair(_ k: Int) -> (C, C) { (self, self) }
  public func gen<U: Q>(_ u: U, _ k: Int) -> Int { u.q() &+ k }
}
public struct H<T> { public var t: T; public var n: Int
  public init(t: T, n: Int) { self.t = t; self.n = n }
  @inline(never) public func pair(_ k: Int) -> (T, T) { (t, t) }
  @inline(never) public func pairInt(_ k: Int) -> (T, Int) { (t, n &+ k) }
  @inline(never) public func one(_ k: Int) -> T { t }
  @inline(never) public func plain(_ k: Int) -> Int { n &+ k &+ MemoryLayout<T>.size }
  @inline(never) public mutating func mut(_ k: Int) { n &+= k &+ MemoryLayout<T>.size }
  @inline(never) public func own<U: Q>(_ u: U, _ k: Int) -> Int { u.q() &+ n &+ k }
  @inline(never) public static func stat(_ k: Int) -> Int { k &+ MemoryLayout<T>.size }
}
extension H: Q where T: Q { @inline(never) public func q() -> Int { t.q() &+ n } }
extension H where T: Q {
  @inline(never) public func cq(_ k: Int) -> Int { t.q() &+ k }
  @inline(never) public func cpair(_ k: Int) -> (T, T) { (t, t) }
}
public struct L<T> { public var n: Int; public init(n: Int) { self.n = n }
  @inline(never) public func size(_ k: Int) -> Int { n &+ k &+ MemoryLayout<T>.size }
  @inline(never) public mutating func msize(_ k: Int) -> Int { n &+= k; return MemoryLayout<T>.size }
}
extension L where T: Q {
  @inline(never) public func lq(_ t: T, _ k: Int) -> Int { n &+ k &+ t.q() }
}
@inline(never) public func useExt<T: P>(_ t: T, _ k: Int) -> Int {
  var n = t.ext(k &+ 40)
  n &+= t.extPair(k &+ 41).0.p(1)
  n &+= t.extPairInt(k &+ 42).1
  n &+= t.extGen(S(v: 1), k &+ 43)
  n &+= T.extStatic(k &+ 44)
  n &+= t.pair(k &+ 45).1.p(2)
  n &+= t.gen(S(v: 2), k &+ 46)
  return n
}
@inline(never) public func useExtAny(_ t: any P, _ k: Int) -> Int { t.ext(k &+ 50) &+ t.extPairInt(k &+ 51).1 &+ t.gen(S(v: 3), k &+ 52) }
@inline(never) public func useObj<T: P & AnyObject>(_ t: T, _ k: Int) -> Int { t.extObj(k &+ 53) }
@inline(never) public func useH<T: Q>(_ h: H<T>, _ k: Int) -> Int {
  var n = h.pair(k &+ 60).0.q()
  n &+= h.pairInt(k &+ 61).1
  n &+= h.one(k &+ 62).q()
  n &+= h.plain(k &+ 63)
  n &+= h.own(S(v: 4), k &+ 64)
  n &+= H<T>.stat(k &+ 65)
  n &+= h.cq(k &+ 66)
  n &+= h.cpair(k &+ 67).1.q()
  n &+= h.q()
  var g = h; g.mut(k &+ 68); n &+= g.n
  return n
}
@inline(never) public func useL<T: Q>(_ l: L<T>, _ t: T, _ k: Int) -> Int {
  var m = l
  return l.size(k &+ 70) &+ m.msize(k &+ 71) &+ l.lq(t, k &+ 72)
}
@inline(never) public func top(_ k: Int) -> Int {
  useExt(S(v: k), k) &+ useExtAny(S(v: k), k) &+ useObj(C(), k) &+ useH(H(t: S(v: k), n: k), k) &+ useL(L<S>(n: k), S(v: k), k)
}
