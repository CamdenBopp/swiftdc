// Sprint L03-b: a struct whose whole value is one field that is itself a
// one-field struct.
//
// IRGen lowers a struct by adding each represented field at its own offset
// (GenStruct), so `Outer { var i: Inner }` with `Inner { var n: UInt64 }`
// travels as n's one register. The formal after it keeps its own.

public struct Inner { public var n: UInt64 }
public struct Outer { public var i: Inner }
public struct Deep { public var o: Outer }
public struct Real { public var d: Double }
public struct Wrap { public var r: Real }
public struct Two { public var a: UInt32; public var b: UInt32 }
public struct Holder { public var t: Two }
public final class Box { public var v = 0 }
public struct Ref { public var b: Box }
public struct RefWrap { public var r: Ref }
public struct Mixed { public var i: Inner; public var r: Real }

/// o.i.n minus k.
@inline(never) public func read(_ o: Outer, _ k: UInt64) -> UInt64 { o.i.n &- k }
/// w.r.d minus k, in d0 and d1.
@inline(never) public func readReal(_ w: Wrap, _ k: Double) -> Double { w.r.d - k }
/// Three levels down: d.o.i.n times k.
@inline(never) public func readDeep(_ d: Deep, _ k: UInt64) -> UInt64 { d.o.i.n &* k }
/// Two fields share the register: a is its low half. a plus k.
@inline(never) public func readTwo(_ h: Holder, _ k: UInt64) -> UInt64 { UInt64(h.t.a) &+ k }
/// The wrapped word is a reference: the object's v (memory) plus k.
@inline(never) public func readRef(_ r: RefWrap, _ k: Int) -> Int { r.r.b.v &+ k }
/// The reference itself, as an address, plus k.
@inline(never) public func addressOf(_ r: RefWrap, _ k: Int) -> Int { unsafeBitCast(r.r.b, to: Int.self) &+ k }
/// An integer wrapper and a float wrapper side by side: n plus k, the
/// float unread.
@inline(never) public func readMixed(_ m: Mixed, _ k: UInt64) -> UInt64 { m.i.n &+ k }

extension Outer {
    /// As a receiver: the same word, minus k.
    @inline(never) public func less(_ k: UInt64) -> UInt64 { i.n &- k }
}
