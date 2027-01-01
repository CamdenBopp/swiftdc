// Probe 5: generic specialization of an existential-to-generic clone with formals after the existential.
import Foundation
public protocol Shape { func area(_ k: Int) -> Int }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int }
public final class Ob: Obj { public var w: Int = 3; public init() {}; public func poke(_ k: Int) -> Int { w &+ k } }
public struct Pt: Shape { var a: Int, b: Int; public func area(_ k: Int) -> Int { a &* k &+ b } }
public var g1 = 0
public var g2 = 0
@inline(never) public func sink(_ v: Int) { g1 &+= v }
@inline(never) public func sink2(_ v: Int) { g2 &+= v }

// true lowering of the <Ob> clone: x0 = k, x1 = the Ob, x2 = j, x3 = m
@inline(never) public func takeLate4(_ k: Int, _ o: any Obj, _ j: Int, _ m: Int) -> Int { sink(m); sink2(j); return o.poke(k) }
@inline(never) public func callLate4(_ o: Ob, _ k: Int, _ j: Int, _ m: Int) -> Int { takeLate4(k, o, j, m) }
// true lowering of the <Pt> clone: x0 = s.a, x1 = s.b, x2 = k, x3 = j
@inline(never) public func takeOpaque4(_ s: any Shape, _ k: Int, _ j: Int) -> Int { sink(k); sink2(j); return s.area(1) }
@inline(never) public func callOpaque4(_ a: Int, _ k: Int, _ j: Int) -> Int { takeOpaque4(Pt(a: a, b: 2), k, j) }

// ObjC protocol existentials and Any?
@inline(never) public func takeCopying(_ c: any NSCopying, _ k: Int) -> Int { k &+ 1 }
@inline(never) public func takeOptAny(_ a: Any?, _ k: Int) -> Int { k &+ 2 }
@inline(never) public func takeObjProto(_ c: any NSObjectProtocol, _ k: Int) -> Int { c.hash &+ k }
@inline(never) public func takeHashable(_ h: AnyHashable, _ k: Int) -> Int { k &+ 3 }
@inline(never) public func takeErrSendable(_ e: any Error & Sendable, _ k: Int) -> Int { k &+ 4 }
@inline(never) public func takeStd(_ c: any CustomStringConvertible, _ k: Int) -> Int { c.description.count &+ k }
