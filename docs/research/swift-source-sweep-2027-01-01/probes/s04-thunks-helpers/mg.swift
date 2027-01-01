// Probe C: LLVM function merging (Tm): where appended parameters land (own code).
@inline(never) public func sinkI(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ b &* c }
@inline(never) public func sinkD(_ a: Double, _ b: Double, _ c: Int) -> Double { a * b + Double(c) }
@inline(never) public func sinkDD(_ a: Double, _ b: Double, _ c: Double) -> Double { a * b + c }
public var g1 = 0, g2 = 0, g3 = 0, g4 = 0
public final class A { public var x: Int = 1; public var pad: Int = 0 }
public final class B { public var y: Int = 2; public var q: Int = 0 }

// M1: Int formals, differing Int constant in call operands.
public func i1(_ a: Int, _ b: Int) -> Int { sinkI(a, b, 11) &+ sinkI(b, a, 11) &+ sinkI(a, a, 11) &+ sinkI(b, b, 11) }
public func i2(_ a: Int, _ b: Int) -> Int { sinkI(a, b, 22) &+ sinkI(b, a, 22) &+ sinkI(a, a, 22) &+ sinkI(b, b, 22) }
// M6: Double formals then an Int formal; appended Int constant goes to x1, not x3.
public func d1(_ p: Double, _ q: Double, _ n: Int) -> Double { sinkD(p, q, 31) + sinkD(q, p, n) + sinkD(p, p, 31) + sinkD(q, q, 31) }
public func d2(_ p: Double, _ q: Double, _ n: Int) -> Double { sinkD(p, q, 47) + sinkD(q, p, n) + sinkD(p, p, 47) + sinkD(q, q, 47) }
// caller with live x1, x2 at the call
public func callD(_ a: Int, _ b: Int, _ c: Int) -> Double { d1(1.5, 2.5, a) + Double(b &+ c) }
public func callD2(_ a: Int, _ b: Int, _ c: Int) -> Double { d2(1.5, 2.5, a) + Double(b &+ c) }
public func callI(_ a: Int, _ b: Int, _ c: Int) -> Int { i2(a, b) &+ c }
// M3: appended Double constant (Int formals).
public func f1(_ a: Int, _ b: Int) -> Double { sinkDD(Double(a), Double(b), 0.25) + sinkDD(Double(b), Double(a), 0.25) + sinkDD(Double(a), Double(a), 0.25) }
public func f2(_ a: Int, _ b: Int) -> Double { sinkDD(Double(a), Double(b), 7.75) + sinkDD(Double(b), Double(a), 7.75) + sinkDD(Double(a), Double(a), 7.75) }
public func callF(_ a: Int, _ b: Int) -> Double { f2(a, b) + 1 }
// M5: originals of different Swift types with one IR type; field names differ.
public func ca(_ o: A, _ n: Int) -> Int { sinkI(o.x, n, 5) &+ sinkI(n, o.x, 5) &+ sinkI(o.x, o.x, 5) &+ sinkI(n, n, 5) }
public func cb(_ o: B, _ n: Int) -> Int { sinkI(o.y, n, 6) &+ sinkI(n, o.y, 6) &+ sinkI(o.y, o.y, 6) &+ sinkI(n, n, 6) }
// M2: differing global (store operand).
public func s1(_ a: Int, _ b: Int) -> Int { g1 = sinkI(a, b, 1); g1 = sinkI(b, a, 1) &+ g1; g1 = sinkI(a, a, 1) &+ g1; return sinkI(b, b, 1) }
public func s2(_ a: Int, _ b: Int) -> Int { g2 = sinkI(a, b, 1); g2 = sinkI(b, a, 1) &+ g2; g2 = sinkI(a, a, 1) &+ g2; return sinkI(b, b, 1) }
// M4: methods (self in x20) with a differing constant.
public final class K { public var v: Int = 3; public init() {}
  public func m1(_ a: Int) -> Int { sinkI(a, v, 100) &+ sinkI(v, a, 100) &+ sinkI(a, a, 100) &+ sinkI(v, v, 100) }
  public func m2(_ a: Int) -> Int { sinkI(a, v, 200) &+ sinkI(v, a, 200) &+ sinkI(a, a, 200) &+ sinkI(v, v, 200) }
}
public func callK(_ k: K, _ a: Int, _ b: Int) -> Int { k.m2(a) &+ b }
// M7: (String) and (Int, Int): same IR parameter types.
@inline(never) public func sinkS(_ s: String, _ c: Int) -> Int { s.utf8.count &+ c }
@inline(never) public func sinkP(_ a: Int, _ b: UnsafeRawPointer, _ c: Int) -> Int { a &+ c }
public func t1(_ a: Int, _ b: UnsafeRawPointer) -> Int { sinkP(a, b, 3) &+ sinkP(a, b, 3) &* sinkP(a, b, 3) &- sinkP(a, b, 3) }
public func t2(_ a: Int, _ b: UnsafeRawPointer) -> Int { sinkP(a, b, 4) &+ sinkP(a, b, 4) &* sinkP(a, b, 4) &- sinkP(a, b, 4) }
