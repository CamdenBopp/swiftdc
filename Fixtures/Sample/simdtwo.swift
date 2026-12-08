// A SIMD2<Float> is one `<2 x float>` and travels whole in one vector
// register (d0), not as two scalar floats: the formal after it is in the
// next register of its bank, and no lane is the vector.
//
// TRUE:
//   scale(v, k)    = k * 3                 v in d0, k in x0
//   afterD(v, d)   = d * 2.0               v in d0, d in d1
//   lane0(v)       = v[0]                  a lane, never the whole vector
//   callScale(k)   = scale(SIMD2(3, 5), k + 1)
//   callAfterD(d)  = afterD(SIMD2(1, 2), d + 1.0)   d + 1.0 in d1
//   useMade(a)     = Int(makePair(a, 2)[0]), makePair(a, b) = SIMD2(b, a)
//   four(v, k)     = k * 5                 SIMD4<Float>: one q register, k in x0
//   triple, wide, pairD, ints (v, d) = d * 3.0, 4.0, 5.0, 6.0, after a
//                  SIMD3<Float> (`<4 x float>`, padded), SIMD4<Float>,
//                  SIMD2<Double>, SIMD4<Int32>: each one q register, d in d1
//   eight(v, d), threeD(v, d) = d * 7.0, 8.0: SIMD8<Float> and SIMD3<Double>
//                  take two q registers, d in d2: not claimed

@inline(never) public func scale(_ v: SIMD2<Float>, _ k: Int) -> Int { k &* 3 }
@inline(never) public func afterD(_ v: SIMD2<Float>, _ d: Double) -> Double { d * 2.0 }
@inline(never) public func lane0(_ v: SIMD2<Float>) -> Float { v[0] }
@inline(never) public func callScale(_ k: Int) -> Int { scale(SIMD2<Float>(3, 5), k &+ 1) }
@inline(never) public func makePair(_ a: Float, _ b: Float) -> SIMD2<Float> { SIMD2(b, a) }
@inline(never) public func useMade(_ a: Float) -> Float { makePair(a, 2)[0] }
@inline(never) public func four(_ v: SIMD4<Float>, _ k: Int) -> Int { k &* 5 }
@inline(never) public func callAfterD(_ d: Double) -> Double { afterD(SIMD2<Float>(1, 2), d + 1.0) }
@inline(never) public func triple(_ v: SIMD3<Float>, _ d: Double) -> Double { d * 3.0 }
@inline(never) public func wide(_ v: SIMD4<Float>, _ d: Double) -> Double { d * 4.0 }
@inline(never) public func pairD(_ v: SIMD2<Double>, _ d: Double) -> Double { d * 5.0 }
@inline(never) public func ints(_ v: SIMD4<Int32>, _ d: Double) -> Double { d * 6.0 }
@inline(never) public func eight(_ v: SIMD8<Float>, _ d: Double) -> Double { d * 7.0 }
@inline(never) public func threeD(_ v: SIMD3<Double>, _ d: Double) -> Double { d * 8.0 }
