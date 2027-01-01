// Probe C2: direct calls to a merged (Tm) body, merged forwarders, mixed Swift signatures (own code).
@inline(never) public func sinkI(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ b &* c }
@inline(never) public func sinkD(_ a: Double, _ b: Double, _ c: Int) -> Double { a * b + Double(c) }
@inline(never) public func sinkS(_ s: String, _ c: Int) -> Int { s.utf8.count &+ c }
@inline(never) public func sinkDD(_ a: Double, _ b: Double, _ c: Double) -> Double { a * b + c }
// Double formals then an Int formal; the appended constant is in x1.
@inline(never) func d1(_ p: Double, _ q: Double, _ n: Int) -> Double { sinkD(p, q, 31) + sinkD(q, p, n) + sinkD(p, p, 31) + sinkD(q, q, 31) }
@inline(never) func d2(_ p: Double, _ q: Double, _ n: Int) -> Double { sinkD(p, q, 47) + sinkD(q, p, n) + sinkD(p, p, 47) + sinkD(q, q, 47) }
// x1 and x2 still hold b and c at the call.
public func callD1(_ a: Int, _ b: Int, _ c: Int) -> Double { d1(1.5, 2.5, a) + Double(b &+ c) }
public func callD2(_ a: Int, _ b: Int, _ c: Int, _ e: Int) -> Double { d2(1.5, 2.5, a) * Double(b &* c &- e) }
// appended Double constant: Int formals.
@inline(never) func f1(_ a: Int, _ b: Int) -> Double { sinkDD(Double(a), Double(b), 0.25) + sinkDD(Double(b), Double(a), 0.25) + sinkDD(Double(a), Double(a), 0.25) }
@inline(never) func f2(_ a: Int, _ b: Int) -> Double { sinkDD(Double(a), Double(b), 7.75) + sinkDD(Double(b), Double(a), 7.75) + sinkDD(Double(a), Double(a), 7.75) }
public func callF1(_ a: Int, _ b: Int) -> Double { f1(a, b) + 1 }
public func callF2(_ a: Int, _ b: Int) -> Double { f2(b, a) + 2 }
// (Int, Int) and (String): the same IR parameter list (i64, ptr ~ i64).
@inline(never) public func w1(_ a: Int, _ b: Int) -> Int { sinkI(a, b, 5) &+ sinkI(a, b, 5) &* sinkI(a, b, 5) &- sinkI(a, b, 5) }
@inline(never) public func w2(_ s: String) -> Int { sinkS(s, 6) &+ sinkS(s, 6) &* sinkS(s, 6) &- sinkS(s, 6) }
public func callW2(_ k: Int) -> Int { w2("abcdefghijklmnopqrstuvwxyz") &+ k }
// merged closures: forwarders with a context and an appended constant.
@inline(never) public func mkA(_ k: Int) -> (Int) -> Int { { sinkI($0, k, 71) &+ sinkI(k, $0, 71) &+ sinkI($0, $0, 71) &+ sinkI(k, k, 71) } }
@inline(never) public func mkB(_ k: Int) -> (Int) -> Int { { sinkI($0, k, 72) &+ sinkI(k, $0, 72) &+ sinkI($0, $0, 72) &+ sinkI(k, k, 72) } }
// methods: self in x20, appended after the formal, direct call.
public final class K { public var v: Int = 3; public init() {}
  @inline(never) public final func m1(_ a: Int) -> Int { sinkI(a, v, 100) &+ sinkI(v, a, 100) &+ sinkI(a, a, 100) &+ sinkI(v, v, 100) }
  @inline(never) public final func m2(_ a: Int) -> Int { sinkI(a, v, 200) &+ sinkI(v, a, 200) &+ sinkI(a, a, 200) &+ sinkI(v, v, 200) }
}
public func callK(_ k: K, _ a: Int, _ b: Int) -> Int { k.m2(a) &+ b }
// throwing: swifterror is an IR parameter too; appended after it.
public struct E: Error {}
@inline(never) func th1(_ a: Int) throws -> Int { if a == 9 { throw E() }; return sinkI(a, a, 301) &+ sinkI(a, 1, 301) &+ sinkI(1, a, 301) &+ sinkI(2, a, 301) }
@inline(never) func th2(_ a: Int) throws -> Int { if a == 9 { throw E() }; return sinkI(a, a, 302) &+ sinkI(a, 1, 302) &+ sinkI(1, a, 302) &+ sinkI(2, a, 302) }
public func callTh(_ a: Int, _ b: Int) -> Int { ((try? th2(a)) ?? 0) &+ b }
