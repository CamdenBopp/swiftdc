// Probe A: partial-apply forwarders and reabstraction thunks (own code).
public struct Big { public var a: Int, b: Int, c: Int, d: Int, e: Int }
public final class Box { public var v: Int = 3
  @inline(never) public func add(_ x: Int) -> Int { v &+ x }
  @inline(never) public func addS(_ s: String, _ x: Int) -> Int { v &+ x &+ s.utf8.count }
}
public struct Pair { public var a: Int, b: Int
  @inline(never) public func sum(_ x: Int) -> Int { a &+ b &+ x }
}
@inline(never) public func sink(_ f: (Int) -> Int) -> Int { f(1) }
@inline(never) public func sinkEsc(_ f: @escaping (Int) -> Int) -> Int { f(2) }
@inline(never) public func sinkStr(_ f: @escaping (String, Int) -> Int) -> Int { f("abcdefghijklmnopqrstuvwxyz", 2) }
@inline(never) public func sinkBig(_ f: @escaping (Int) -> Big) -> Big { f(2) }
@inline(never) public func sinkThrow(_ f: @escaping (Int) throws -> Int) -> Int { (try? f(2)) ?? 0 }
@inline(never) public func sinkGen<T>(_ f: @escaping (T) -> T, _ x: T) -> T { f(x) }
@inline(never) public func sinkAny(_ f: @escaping (Any) -> Any) -> Any { f(5) }
@inline(never) public func sinkDbl(_ f: @escaping (Double, Int) -> Int) -> Int { f(1.5, 2) }
public struct E: Error {}
// capture one Int, one formal
public func capInt(_ k: Int) -> Int { sinkEsc { $0 &+ k } }
// capture two, String formal (two words)
public func capStr(_ k: Int, _ j: Int) -> Int { sinkStr { s, x in s.utf8.count &+ x &+ k &* j } }
// sret result
public func capBig(_ k: Int) -> Big { sinkBig { Big(a: $0, b: k, c: k, d: k, e: k) } }
// throwing
public func capThrow(_ k: Int) -> Int { sinkThrow { if $0 == k { throw E() }; return $0 &+ k } }
// generic capture: context carries metadata
public func capGen<T>(_ t: T) -> T { sinkGen({ _ in t }, t) }
// method partial application
public func capMethod(_ b: Box) -> Int { sinkEsc(b.add) }
public func capMethodS(_ b: Box) -> Int { sinkStr(b.addS) }
public func capStructMethod(_ p: Pair) -> Int { sinkEsc(p.sum) }
// reabstraction: (Int)->Int as (T)->T, and as (Any)->Any
public func reab(_ k: Int) -> Int { sinkGen({ $0 &+ k }, 4) }
public func reabAny(_ k: Int) -> Any { sinkAny { ($0 as! Int) &+ k } }
// double formal then int
public func capDbl(_ k: Int) -> Int { sinkDbl { d, x in Int(d) &+ x &+ k } }
// local func with capture
public func localFn(_ k: Int) -> Int { func inner(_ x: Int) -> Int { x &* k }; return sinkEsc(inner) }
// closure stored and called directly after being returned
public func makeAdder(_ k: Int, _ j: Int) -> (Int) -> Int { { $0 &+ k &+ j } }
public func useAdder() -> Int { makeAdder(3, 4)(5) }
