// A Float16 result is one FP register (h0), as a Float's is s0 and a
// Double's d0, and a caller that widens it for a C function converts that
// register: `fcvt d0, h0` optimized, `Double.init` unoptimized. A pair of
// halves or floats comes back in v0 and v1, and v0 alone is its first
// field, not the call's result.
//
// True behaviour:
//   forwardHalf(h)   == log(Double(h + 1))
//   forwardSingle(f) == log(Double(f + 1))
//   forwardNarrow(h) == logf(Float(h + 1))
//   firstOfPair(h)   == log(Double(h + 1))    the pair's `a`, in v0
//   secondOfPair(h)  == log(Double(h + 2))    the pair's `b`, in v1
//   firstOfFloats(f) == log(Double(f + 1))
import Darwin

public struct HalfPair { public var a: Float16; public var b: Float16 }
public struct FloatPair { public var a: Float; public var b: Float }

@inline(never) public func half(_ h: Float16) -> Float16 { h + 1 }
@inline(never) public func single(_ f: Float) -> Float { f + 1 }
@inline(never) public func halfPair(_ h: Float16) -> HalfPair { HalfPair(a: h + 1, b: h + 2) }
@inline(never) public func floatPair(_ f: Float) -> FloatPair { FloatPair(a: f + 1, b: f + 2) }

@inline(never) public func forwardHalf(_ h: Float16) -> Double { log(Double(half(h))) }
@inline(never) public func forwardSingle(_ f: Float) -> Double { log(Double(single(f))) }
@inline(never) public func forwardNarrow(_ h: Float16) -> Float { logf(Float(half(h))) }
@inline(never) public func firstOfPair(_ h: Float16) -> Double { log(Double(halfPair(h).a)) }
@inline(never) public func secondOfPair(_ h: Float16) -> Double { log(Double(halfPair(h).b)) }
@inline(never) public func firstOfFloats(_ f: Float) -> Double { log(Double(floatPair(f).a)) }
