// A struct result whose whole value is one scalar field comes back in that
// field's register: `D { var d: Double }` in v0, `U { var u: UInt64 }` in
// x0 (GenCall.cpp, the native result schema enumerates one component).
// The register is the field of the result, so `make(x).d * 2` reads
// `make(arg0).d * 2.0` and never `make(arg0) * 2.0`.
// Built at -Onone, -O and -Osize, and at -O without reflection metadata,
// where no layout is known and every projection is declined.

public struct D { public var d: Double }
public struct U { public var u: UInt64 }
public struct F { public var f: Float }
// A wrapper of a one-field struct: the path is i.u.
public struct Wrap { public var i: U }
// Not one register, or not one field of it.
public struct Two { public var a: UInt64; public var b: UInt64 }
public struct Mixed { public var a: UInt64; public var d: Double }
public struct Big { public var a: UInt64, b: UInt64, c: UInt64, d: UInt64, e: UInt64 }
// One field narrower than its register: the upper half is not the field.
public struct Narrow { public var n: UInt32 }
// A generic layout is its substitution's.
public struct Gen<T> { public var v: T }

@inline(never) public func make(_ x: Double) -> D { D(d: x + 0.5) }
@inline(never) public func makeU(_ x: UInt64) -> U { U(u: x &+ 5) }
@inline(never) public func makeF(_ x: Float) -> F { F(f: x + 0.25) }
@inline(never) public func makeWrap(_ x: UInt64) -> Wrap { Wrap(i: U(u: x &+ 9)) }
@inline(never) public func makeTwo(_ x: UInt64) -> Two { Two(a: x &+ 1, b: x &+ 2) }
@inline(never) public func makeMixed(_ x: UInt64) -> Mixed { Mixed(a: x &+ 1, d: 1.5) }
@inline(never) public func makeBig(_ x: UInt64) -> Big { Big(a: x, b: x &+ 1, c: x &+ 2, d: x &+ 3, e: x &+ 4) }
@inline(never) public func makeNarrow(_ x: UInt32) -> Narrow { Narrow(n: x &+ 7) }
@inline(never) public func makeGen(_ x: UInt64) -> Gen<UInt64> { Gen(v: x &+ 3) }

// make(x).d * 2
@inline(never) public func use(_ x: Double) -> Double { make(x).d * 2 }
// makeU(x).u * 3
@inline(never) public func useU(_ x: UInt64) -> UInt64 { makeU(x).u &* 3 }
// makeF(x).f + 1
@inline(never) public func useF(_ x: Float) -> Float { makeF(x).f + 1 }
// makeWrap(x).i.u ^ 6
@inline(never) public func useWrap(_ x: UInt64) -> UInt64 { makeWrap(x).i.u ^ 6 }
// Two results, each its own call's: make(x).d - make(y).d.
@inline(never) public func both(_ x: Double, _ y: Double) -> Double { make(x).d - make(y).d }
// The float result leaves nothing of it in x0: k * 3 after the call.
@inline(never) public func gpAfterFloat(_ k: UInt64, _ x: Double) -> UInt64 { sink(make(x).d); return k &* 3 }
@inline(never) public func sink(_ d: Double) { if d.isNaN { fatalError() } }

// The field tested, not the call: 3 when makeU(x).u >= 5, else 4.
@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func check(_ x: UInt64) -> Int { if makeU(x).u >= 5 { note(1); return 3 }; return 4 }

// Nested past what a render follows: the innermost operand is unknown,
// and so is its field.
@inline(never) public func deep(_ x: Double) -> Double {
    ((((((((make(x).d + 1) * 3) + 5) * 7) + 9) * 11) + 13) * 15) + 17
}

// Declined: one word of two, the integer of a mixed pair, a word of an
// indirect result, a narrow field and a generic one.
@inline(never) public func useTwo(_ x: UInt64) -> UInt64 { makeTwo(x).a &+ 2 }
@inline(never) public func useMixed(_ x: UInt64) -> UInt64 { makeMixed(x).a &+ 2 }
@inline(never) public func useBig(_ x: UInt64) -> UInt64 { makeBig(x).c &+ 2 }
@inline(never) public func useNarrow(_ x: UInt32) -> UInt32 { makeNarrow(x).n &+ 2 }
@inline(never) public func useGen(_ x: UInt64) -> UInt64 { makeGen(x).v &+ 2 }

// A scalar result is the whole call, as it was: plain(x) * 2.
@inline(never) public func plain(_ x: UInt64) -> UInt64 { x &+ 11 }
@inline(never) public func usePlain(_ x: UInt64) -> UInt64 { plain(x) &* 2 }
