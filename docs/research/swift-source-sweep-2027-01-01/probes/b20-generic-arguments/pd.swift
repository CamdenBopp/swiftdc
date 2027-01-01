import Foundation
// Probe D: known receivers with a leading result buffer, an Actor-bound
// extension of a generic struct, closures that capture a class instance.
public protocol Q { func q() -> Int }
public struct S: Q { public var v: Int; public init(v: Int) { self.v = v }
  public func q() -> Int { v &* 3 } }
@inline(never) public func sink(_ k: Int) { if k == 12345 { print(k) } }
// resilient Foundation structs are address-only to this module
@inline(never) public func urlInt(_ u: URL, _ k: Int) -> (URL, Int) { sink(k); return (u, k &+ 1) }
@inline(never) public func dateDate(_ k: Int, _ j: Int) -> (Date, Date) { sink(j); return (Date(timeIntervalSince1970: 1), Date(timeIntervalSince1970: 2)) }
@inline(never) public func callFoundation(_ u: URL, _ k: Int) -> Int { urlInt(u, k &+ 60).1 &+ Int(dateDate(k &+ 61, 62).0.timeIntervalSince1970) }
// class-bound protocol: self is the object in x20
public protocol CP: AnyObject { func p(_ k: Int) -> Int }
extension CP {
  @inline(never) public func extAnyInt(_ k: Int) -> (Any, Int) { sink(k); return (k, p(k)) }
  @inline(never) public func extInt(_ k: Int) -> Int { p(k) &+ 1 }
}
public final class F: CP { public var n = 7; public init() {}
  public func p(_ k: Int) -> Int { n &+ k }
  @inline(never) public func anyInt(_ k: Int) -> (Any, Int) { sink(k); return (n, k &+ 2) }
}
@inline(never) public func callCP<T: CP>(_ t: T, _ k: Int) -> Int { t.extAnyInt(k &+ 70).1 &+ t.extInt(k &+ 71) }
@inline(never) public func callF(_ f: F, _ k: Int) -> Int { f.anyInt(k &+ 72).1 &+ f.extAnyInt(k &+ 73).1 }
// an Actor-bound extension of a generic struct: T is a reference, Self is loadable
public struct HA<T> { public var t: T; public var n: Int
  public init(t: T, n: Int) { self.t = t; self.n = n }
  @inline(never) public func plain(_ k: Int) -> Int { n &+ k }
}
extension HA where T: Actor {
  @inline(never) public func same(_ o: AnyObject, _ k: Int) -> Bool { (t as AnyObject) === o && k == n }
  @inline(never) public func plus(_ k: Int) -> Int { n &+ k }
}
extension HA where T: Sendable {
  @inline(never) public func sendPlus(_ k: Int) -> Int { n &+ k &+ MemoryLayout<T>.size }
}
extension HA where T: Q {
  @inline(never) public func cq(_ k: Int) -> Int { t.q() &+ k }
  @inline(never) public func cq2(_ k: Int, _ j: Int) -> Int { t.q() &+ k &+ j }
}
public actor Act { public init() {} }
@inline(never) public func callHA(_ a: Act, _ k: Int) -> Int {
  let h = HA(t: a, n: k)
  return (h.same(a, k &+ 80) ? 1 : 0) &+ h.plus(k &+ 81) &+ h.sendPlus(k &+ 82) &+ h.plain(k &+ 83)
}
@inline(never) public func untracked<T: Q>(_ h: HA<T>, _ k: Int) -> Int { h.cq(h.n &+ k) &+ h.cq2(h.n &+ k, h.n) }
// closures
open class PBox<T: Q> { public var t: T; public init(_ t: T) { self.t = t } }
@inline(never) public func mkClosureBox<T: Q>(_ b: PBox<T>, _ k: Int) -> (Int) -> Int { { x in b.t.q() &+ k &+ x } }
@inline(never) public func mkClosure<T: Q>(_ t: T, _ k: Int) -> (Int) -> Int { { x in t.q() &+ k &+ x } }
@inline(never) public func mkClosurePair<T: Q>(_ t: T, _ k: Int) -> (Int) -> (T, Int) { { x in (t, t.q() &+ k &+ x) } }
@inline(never) public func top(_ k: Int) -> Int {
  callFoundation(URL(fileURLWithPath: "/"), k) &+ callCP(F(), k) &+ callF(F(), k) &+ callHA(Act(), k)
    &+ untracked(HA(t: S(v: k), n: 1), k) &+ mkClosureBox(PBox(S(v: k)), k)(1) &+ mkClosure(S(v: k), k)(2) &+ mkClosurePair(S(v: k), k)(3).1
}
