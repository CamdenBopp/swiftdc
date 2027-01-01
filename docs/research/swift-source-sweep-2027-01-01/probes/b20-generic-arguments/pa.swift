import Foundation
// Probe A: free generic functions. What IRGen passes after the formals.
public protocol Q { func q() -> Int }
public protocol R { func r() -> Int }
@objc public protocol O { func o() -> Int }
public struct S: Q, R, Sendable { public var v: Int; public init(v: Int) { self.v = v }
  public func q() -> Int { v &* 3 }
  public func r() -> Int { v &* 5 } }
public final class K: NSObject, O, Q { public func o() -> Int { 11 }; public func q() -> Int { 13 } }
open class Box<T> { public var t: T; public init(_ t: T) { self.t = t } }
open class PBox<T: Q> { public var t: T; public init(_ t: T) { self.t = t } }
public final class Sub: Box<S> {}
public struct V<let N: Int> { public var x: Int; public init(x: Int) { self.x = x } }

// value generic: N is passed as an integer in the metadata run
@inline(never) public func vgFirst<let N: Int, T: Q>(_ v: V<N>, _ t: T, _ k: Int) -> Int { t.q() &+ N &+ k &+ v.x }
@inline(never) public func vgLast<T: Q, let N: Int>(_ v: V<N>, _ t: T, _ k: Int) -> Int { t.q() &+ N &+ k &+ v.x }
@inline(never) public func vgOnly<let N: Int>(_ v: V<N>, _ k: Int) -> Int { N &+ k &+ v.x }
// marker protocol: no table
@inline(never) public func mk<A: Sendable & Q>(_ a: A, _ k: Int) -> Int { a.q() &+ k }
@inline(never) public func mk2<A: Sendable, B: Q>(_ a: A, _ b: B, _ k: Int) -> Int { b.q() &+ k }
// objc protocol: no table
@inline(never) public func ob<A: O & Q>(_ a: A, _ k: Int) -> Int { a.q() &+ a.o() &+ k }
// table fulfilled from a class formal
@inline(never) public func fc<A: Q, B: Q>(_ b: PBox<A>, _ c: B, _ k: Int) -> Int { b.t.q() &+ c.q() &+ k }
// generic superclass bound: B from a, A still passed
@inline(never) public func sb<A: Box<B>, B: Q>(_ a: A, _ k: Int) -> Int { a.t.q() &+ k }
@inline(never) public func sb2<A: Box<B>, B: Q, C: R>(_ a: A, _ c: C, _ k: Int) -> Int { a.t.q() &+ c.r() &+ k }
// generic tuple results
@inline(never) public func tr<A: Q>(_ a: A, _ k: Int) -> (A, A) { (a, a) }
@inline(never) public func tr2<A: Q>(_ a: A, _ k: Int) -> (A, Int) { (a, k &+ a.q()) }
// typed throw of a generic error
@inline(never) public func tt<A: Q, E: Error>(_ a: A, _ e: E, _ k: Int) throws(E) -> Int { if k == 0 { throw e }; return a.q() &+ k }
// two tables on one parameter, and a second parameter
@inline(never) public func two<A: Q & R, B: R>(_ a: A, _ b: B, _ k: Int) -> Int { a.q() &+ a.r() &+ b.r() &+ k }
// metatype formals
@inline(never) public func mt<A: Q>(_ t: A.Type, _ b: Box<A>.Type, _ k: Int) -> Int { k &+ MemoryLayout<A>.size }
@inline(never) public func mt2<A: Q, B: R>(_ t: V<3>.Type, _ b: B, _ a: A, _ k: Int) -> Int { k &+ a.q() &+ b.r() }

public struct E1: Error { public init() {} }
@inline(never) public func callers(_ k: Int) -> Int {
  var n = vgFirst(V<7>(x: k), S(v: k), 21)
  n &+= vgLast(V<9>(x: k), S(v: k), 22)
  n &+= vgOnly(V<5>(x: k), 23)
  n &+= mk(S(v: k), 24)
  n &+= mk2(S(v: k), S(v: 2), 25)
  n &+= ob(K(), 26)
  n &+= fc(PBox(S(v: k)), S(v: 3), 27)
  n &+= sb(Sub(S(v: k)), 28)
  n &+= sb2(Sub(S(v: k)), S(v: 4), 29)
  n &+= tr(S(v: k), 30).1.v
  n &+= tr2(S(v: k), 31).1
  n &+= (try? tt(S(v: k), E1(), 32)) ?? 0
  n &+= two(S(v: k), S(v: 5), 33)
  n &+= mt(S.self, Box<S>.self, 34)
  n &+= mt2(V<3>.self, S(v: 1), S(v: 2), 35)
  return n
}
