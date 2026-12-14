// One register bank full, the other still filling. The general and the
// floating-point registers are assigned independently
// (swift/docs/ABI/CallingConventionSummary.rst), so a scalar that goes to
// the stack because its own bank is full does not move a later scalar of
// the other bank: after nine Ints a Double is still in v0.
// Built at -Onone, -O and -Osize.

@inline(never) public func note(_ n: Int) { print(n) }
public struct Pair { public var k: Int; public var d: Double }

// x is in v0: returns x + 0.5.
@inline(never) public func nineIntsThenDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                              _ i: Int, _ x: Double) -> Double { note(1); return x + 0.5 }
// k is in x0: returns k + 3.
@inline(never) public func nineDoublesThenInt(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double,
                                              _ g: Double, _ h: Double, _ i: Double, _ k: Int) -> Int { note(2); note(2); return k &+ 3 }
// Two Ints on the stack, x in v0 and y in v1: returns x - y.
@inline(never) public func tenIntsThenTwoDoubles(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                                 _ i: Int, _ j: Int, _ x: Double, _ y: Double) -> Double {
    note(3); note(3); note(3); return x - y
}
// A stack Int between the two Doubles moves neither: returns x * y.
@inline(never) public func doubleIntDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                           _ i: Int, _ x: Double, _ j: Int, _ y: Double) -> Double {
    for n in 0 ..< 4 { note(n) }; return x * y
}
// The register formals of the full bank are where they were: h + x.
@inline(never) public func lastRegisterAndOther(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                                _ i: Int, _ x: Double) -> Double {
    for n in 0 ..< 5 { note(n) }; return Double(h) + x
}
// The scalar on the stack is not placed: returns i, which nothing names.
@inline(never) public func ninth(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                 _ i: Int, _ x: Double) -> Int { for n in 0 ..< 6 { note(n) }; return i }
// A composite after the spill: how it splits across a full bank is not
// read. Declined: p.d is not named.
@inline(never) public func nineIntsThenPair(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                            _ i: Int, _ p: Pair) -> Double { for n in 0 ..< 7 { note(n) }; return p.d + 1 }
// A Double after a composite after the spill: declined with it.
@inline(never) public func nineIntsPairDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                              _ i: Int, _ p: Pair, _ x: Double) -> Double {
    for n in 0 ..< 8 { note(n) }; return x + 2
}
// A composite of the other bank after the spill, two Doubles that would
// fit v0 and v1. Declined all the same: only a scalar is placed past a
// spill.
public struct Vec { public var x: Double; public var y: Double }
@inline(never) public func nineIntsThenVec(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                           _ i: Int, _ v: Vec) -> Double { for n in 0 ..< 10 { note(n) }; return v.x - v.y }
// Nothing spills: x is in v0 as it always was. Returns x + 0.25.
@inline(never) public func eightIntsThenDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                               _ x: Double) -> Double { for n in 0 ..< 9 { note(n) }; return x + 0.25 }

// The same shapes with no call in them, so sprintnative.c can run them
// and the render be held to what came back.
// k * 7 + 11, with k in x0 behind nine Doubles.
@inline(never) public func leafDoublesThenInt(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double,
                                              _ g: Double, _ h: Double, _ i: Double, _ k: Int) -> Int { k &* 7 &+ 11 }
// p * 3 - q, with p in x0 and q in x1.
@inline(never) public func leafTwoInts(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ e: Double, _ f: Double,
                                       _ g: Double, _ h: Double, _ i: Double, _ p: Int, _ q: Int) -> Int { p &* 3 &- q }
// x * 4, with x in v0 behind nine Ints.
@inline(never) public func leafIntsThenDouble(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                              _ i: Int, _ x: Double) -> Double { x * 4 }
