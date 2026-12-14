// A tuple stored as one struct field.
//
// Lowering exercised: IRGen lays a tuple field out as its elements, each
// at its own aligned offset inside the struct (GenTuple.cpp 276-282,
// GenStruct.cpp 1036-1042), so a struct passed or returned directly
// explodes into the tuple's scalars exactly as if they were fields:
//   T { pair: (Int, Double) }          i64 x0, double d0
//   H { pair: (Int32, Int32) }         ONE i64 in x0 (two i32 of one chunk merge)
//   M { head: Int8; pair: (Int8, Int64) }  i8 w0, i8 w1 (pair starts at 8), i64 x2
// This is storage layout, not the SIL tuple-formal expansion of L04-a.
//
// Built at -Onone, -O and -Osize.
// Every body uses its own constant so identical code folding merges none.

@inline(never) public func sink(_ n: Int) -> Int { n &* 3 }
@inline(never) public func note(_ d: Double) { noted = d }
public var noted = 0.0
public final class Ref { public var v = 0 }

public struct T { public var pair: (Int, Double) }
public struct L { public var pair: (a: Int, b: Int); public var tail: Int }
public struct H { public var pair: (Int32, Int32) }
public struct N { public var head: Int; public var nest: (Int, (Int, Int)) }
public struct M { public var head: Int8; public var pair: (Int8, Int64) }   // pair is aligned to 8
public struct P { public var pair: (Int64, Int8); public var tail: Int8 }   // tail packs at 9, after the tuple's SIZE
public struct Q { public var nest: ((Int64, Int8), Int8); public var k: Int } // inner tuple size 9, next element at 9
public struct F { public var pair: (Float, Float); public var k: Int32 }
public struct O { public var pair: (Int, Int?) }                             // Optional element: payload + tag
public struct R { public var pair: (Ref, Int) }                              // class reference element
public struct S { public var pair: (Int, String) }                           // String element
public struct U { public var pair: (Int, ()); public var k: Int }            // empty element
public struct W { public var pair: (Int, (Int) -> Int) }                     // closure element: two words
public struct G<X> { public var pair: (Int, X) }                             // generic element: indirect
public struct Big { public var pair: (Int, Int, Int); public var q: (Int, Int) } // five words: indirect
public struct Plain { public var a: Int; public var b: Double }              // control: no tuple

// TRUE: returns t.pair.0 &+ k &+ 101.   x0 = t.pair.0, d0 = t.pair.1, x1 = k.
@inline(never) public func first(_ t: T, _ k: Int) -> Int { t.pair.0 &+ k &+ 101 }
// TRUE: note(t.pair.1); returns k &* 7.
@inline(never) public func second(_ t: T, _ k: Int) -> Int { note(t.pair.1); return k &* 7 }
// TRUE: sink(l.pair.a) &+ l.pair.b &- l.tail &+ k.   x0, x1, x2, k = x3.
@inline(never) public func labelled(_ l: L, _ k: Int) -> Int { sink(l.pair.a) &+ l.pair.b &- l.tail &+ k }
// TRUE: returns k &* 5.   h = x0 (both halves), k = x1.
@inline(never) public func halves(_ h: H, _ k: Int) -> Int { k &* 5 }
// TRUE: returns Int(h.pair.1) &+ k &+ 103.   pair.1 is bits 32..63 of x0.
@inline(never) public func upperHalf(_ h: H, _ k: Int) -> Int { Int(h.pair.1) &+ k &+ 103 }
// TRUE: returns n.nest.1.1 &+ k &+ 105.   n = x0..x3, k = x4.
@inline(never) public func nested(_ n: N, _ k: Int) -> Int { n.nest.1.1 &+ k &+ 105 }
// TRUE: returns Int(m.pair.1) &+ k &+ 107.   w0 head, w1 pair.0, x2 pair.1, k = x3.
@inline(never) public func padded(_ m: M, _ k: Int) -> Int { Int(m.pair.1) &+ k &+ 107 }
// TRUE: returns p.pair.0 &+ k &+ 109.   x0 pair.0, x1 = pair.1 | tail << 8, k = x2.
@inline(never) public func packed(_ p: P, _ k: Int) -> Int { Int(p.pair.0) &+ k &+ 109 }
// TRUE: returns q.k &+ k &+ 111.   x0, x1 (two i8 merged), x2 = q.k, k = x3.
@inline(never) public func packedNest(_ q: Q, _ k: Int) -> Int { q.k &+ k &+ 111 }
// TRUE: returns Int(f.k) &+ k &+ 113.   s0, s1, w0 = f.k, k = x1.
@inline(never) public func floats(_ f: F, _ k: Int) -> Int { Int(f.k) &+ k &+ 113 }
// TRUE: returns o.pair.0 &+ k &+ 115.   x0, x1 payload, w2 tag, k = x3.
@inline(never) public func optional(_ o: O, _ k: Int) -> Int { o.pair.0 &+ k &+ 115 }
// TRUE: returns r.pair.1 &+ k &+ 117.   x0 ref, x1, k = x2.
@inline(never) public func reference(_ r: R, _ k: Int) -> Int { r.pair.1 &+ k &+ 117 }
// TRUE: returns s.pair.0 &+ k &+ 119.   x0, x1:x2 String, k = x3.
@inline(never) public func stringy(_ s: S, _ k: Int) -> Int { s.pair.0 &+ k &+ 119 }
// TRUE: returns u.k &+ k &+ 121.   x0 pair.0, x1 = u.k, k = x2.
@inline(never) public func empty(_ u: U, _ k: Int) -> Int { u.k &+ k &+ 121 }
// TRUE: returns w.pair.0 &+ k &+ 123.   x0, x1:x2 closure, k = x3.
@inline(never) public func closure(_ w: W, _ k: Int) -> Int { w.pair.0 &+ k &+ 123 }
// TRUE: returns k &* 11.   g by address in x0, k = x1, metadata x2.
@inline(never) public func generic<X>(_ g: G<X>, _ k: Int) -> Int { k &* 11 }
// TRUE: returns b.q.1 &+ k &+ 125.   b by address in x0 (five words), k = x1.
@inline(never) public func big(_ b: Big, _ k: Int) -> Int { b.q.1 &+ k &+ 125 }
// TRUE: returns T(pair: (k &+ 1, d)): x0 = k + 1, d0 = d.
@inline(never) public func make(_ k: Int, _ d: Double) -> T { T(pair: (k &+ 1, d)) }
// Control without a tuple.  TRUE: returns p.a &+ k &+ 127.
@inline(never) public func plain(_ p: Plain, _ k: Int) -> Int { p.a &+ k &+ 127 }
// Receivers.  TRUE: self.pair.0 &+ k &+ 129 (k = x0, self = x1, d0).
extension T { @inline(never) public func method(_ k: Int) -> Int { pair.0 &+ k &+ 129 } }
// TRUE: self.pair.b &+ self.tail &+ j &+ 131 (j = x0, self = x1, x2, x3).
extension L { @inline(never) public func method(_ j: Int) -> Int { pair.b &+ tail &+ j &+ 131 } }
// Negative: inout transport.  TRUE: t.pair.0 &+= k; t is one address in x0, k = x1.
@inline(never) public func viaInout(_ t: inout T, _ k: Int) { t.pair.0 &+= k &+ 133 }
// A caller, to show the call-site layout.  TRUE: first(T(pair: (k, 2.5)), 9) &+ 135.
@inline(never) public func caller(_ k: Int) -> Int { first(T(pair: (k, 2.5)), 9) &+ 135 }
