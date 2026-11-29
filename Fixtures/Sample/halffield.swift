// A struct formal passed directly, by the registers its scalars lower to.
// A Float16 field is one float register of its own (IRGen's `half`), the
// same as a Float or Double field; only those two were placed.
//
// Sentinels in `drive` are distinct, so a swapped or merged register reads
// a different number.

public struct Half { public var h: Float16 }
public struct HalfPair { public var a: Float16; public var b: Float16 }
/// i32, half: a and c share one integer register, which is neither field.
public struct Packed { public var a: Int16; public var c: Int16; public var h: Float16 }

/// v.h is h0. True behaviour: returns v.h.
@inline(never) public func read(_ v: Half) -> Float16 { v.h }
/// v.h is h0 and k h1. True behaviour: v.h - k.
@inline(never) public func readLess(_ v: Half, _ k: Float16) -> Float16 { v.h - k }
/// k is h0 and v.h h1: the struct follows the formal before it.
/// True behaviour: k - v.h.
@inline(never) public func lessRead(_ k: Float16, _ v: Half) -> Float16 { k - v.h }
/// a is h0, b h1 and k h2. True behaviour: v.a - v.b * k.
@inline(never) public func spread(_ v: HalfPair, _ k: Float16) -> Float16 { v.a - v.b * k }
/// The merged register names nothing and still takes x0: x is x1, h is h0.
/// True behaviour: Float16(x) + v.h.
@inline(never) public func packedHalf(_ v: Packed, _ x: Int) -> Float16 { Float16(x) + v.h }
/// True behaviour: Int(v.a) + x. v.a is the low half of w0.
@inline(never) public func packedLow(_ v: Packed, _ x: Int) -> Int { Int(v.a) &+ x }

@inline(never) public func drive(_ k: Float16, _ x: Int) -> Float16 {
    read(Half(h: 2.5)) + readLess(Half(h: 3.5), k) + lessRead(k, Half(h: 4.5))
        + spread(HalfPair(a: 5.5, b: 6.5), k)
        + packedHalf(Packed(a: 0x111, c: 0x222, h: 7.5), x)
        + Float16(packedLow(Packed(a: 0x333, c: 0x444, h: 8.5), x))
}
