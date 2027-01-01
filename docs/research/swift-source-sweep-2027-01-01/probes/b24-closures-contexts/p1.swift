// Probe 1: closure context shapes. Written for the b24 review.
public protocol P { func v() -> Int }
public final class C {
    var pad = 1
    var n = 3
    public init() {}
    @inline(never) public func m(_ x: Int) -> Int { x &+ n }
}
public struct S { var a: Int; var b: Int; var c: Int }

@inline(never) public func sink(_ f: @escaping (Int) -> Int) -> Int { f(7) }
@inline(never) public func sinkNE(_ f: (Int) -> Int) -> Int { f(7) }

// two scalar captures: context[0x10], context[0x18]
public func twoCaps(_ a: Int, _ b: Int) -> (Int) -> Int { { $0 &* a &+ b } }
// box capture
public func counter() -> () -> Int { var c = 0; return { c &+= 1; return c } }
// address-only capture: forwarder passes the ADDRESS x20+0x10
public func capExist(_ p: any P) -> (Int) -> Int { { $0 &+ p.v() } }
// generic capture: bindings (metadata, witness table) at 0x10, 0x18
public func capGeneric<T: P>(_ t: T, _ k: Int) -> (Int) -> Int { { $0 &+ t.v() &+ k } }
// method partial application: context is the object
public func methodRef(_ c: C) -> (Int) -> Int { c.m }
// single class capture: context is the object, context[0x18] is C.n
public func capObj(_ c: C) -> (Int) -> Int { { $0 &+ c.n } }
// noescape with an inout capture: stack context holds the address of t
public func noescape(_ a: Int) -> Int { var t = a; return sinkNE { t &+= $0; return t } }
// call through a closure parameter
public func callIt(_ f: (Int, Int) -> Int) -> Int { f(1, 2) }
// closure capturing two closures
public func compose(_ f: @escaping (Int) -> Int, _ g: @escaping (Int) -> Int) -> (Int) -> Int { { f(g($0)) } }
// float capture beside an int formal
public func capD(_ d: Double, _ k: Int) -> (Int, Double) -> Double { { Double($0 &+ k) * d + $1 } }
// struct capture of three words
public func capS(_ s: S) -> (Int) -> Int { { $0 &+ s.a &+ s.b &* s.c } }
// throwing closure with captures
public struct E: Error {}
public func capThrow(_ k: Int) -> (Int) throws -> Int { { if $0 == k { throw E() }; return $0 &- k } }
// caller of a returned closure
public func useTwo(_ x: Int) -> Int { let f = twoCaps(x, 5); return sink(f) }
