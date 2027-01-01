// Probe 3: mixed integer/float aggregates as formals and results, empty types, Optional shapes.
public struct Empty {}
public struct HoldsEmpty { public var e: Empty; public var n: Int }          // one i64
public struct IF { public var i: Int32; public var f: Float; public var j: Int32; public var g: Float } // i32, float, i32, float
public struct F5 { public var a, b, c, d, e: Float }                         // five floats: indirect
public struct Bytes9 { public var a, b, c, d, e, f, g, h, i: UInt8 }         // i64, i8
public struct RefFlag { public var o: AnyObject; public var b: Bool }        // ptr, i8
public struct OptPair { public var a: Int32?; public var b: Int32 }          // i64 (payload+tag), i32
public struct Quad { public var a: Int; public var x: Double; public var b: Int; public var y: Double } // x0,d0,x1,d1
public struct Wrap { public var q: Quad }                                    // same four
public enum Pay { case i(Int), d(Double), none }                             // i64, i8
public final class K { public var n = 0; public init() {} }

@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }
@inline(never) public func fsink(_ a: Double, _ b: Int) -> Int { Int(a) &+ b }

@inline(never) public func afterEmpty(_ e: Empty, _ k: Int, _ v: (), _ m: Int) -> Int { sink(k, m) }
@inline(never) public func afterHolds(_ h: HoldsEmpty, _ k: Int) -> Int { sink(h.n, k) }
@inline(never) public func afterIF(_ s: IF, _ k: Int, _ x: Float) -> Int { sink(Int(s.j) &+ k, Int(x + s.g)) }
@inline(never) public func afterF5(_ s: F5, _ k: Int, _ x: Float) -> Int { sink(k, Int(x + s.e)) }
@inline(never) public func afterBytes(_ s: Bytes9, _ k: Int) -> Int { sink(Int(s.i), k) }
@inline(never) public func afterRef(_ s: RefFlag, _ k: Int) -> Int { sink(s.b ? 1 : 2, k) }
@inline(never) public func afterOpt(_ s: OptPair, _ k: Int) -> Int { sink(Int(s.b), k) }
@inline(never) public func afterQuad(_ s: Quad, _ k: Int, _ z: Double) -> Int { fsink(s.y + z, s.b &+ k) }
@inline(never) public func afterWrap(_ s: Wrap, _ k: Int, _ z: Double) -> Int { fsink(s.q.y + z, s.q.b &+ k) }
@inline(never) public func afterPay(_ p: Pay, _ k: Int) -> Int { if case .i(let v) = p { return sink(v, k) }; return k }
@inline(never) public func afterOptBool(_ b: Bool?, _ k: Int) -> Int { sink(b == nil ? 4 : 6, k) }
@inline(never) public func afterOptClosure(_ f: ((Int) -> Int)?, _ k: Int) -> Int { sink(f?(k) ?? 9, k) }
@inline(never) public func afterMeta(_ t: Quad.Type, _ c: K.Type, _ k: Int) -> Int { sink(k, 13) }
@inline(never) public func afterOptK(_ o: K?, _ u: Unmanaged<K>, _ k: Int) -> Int { sink(o?.n ?? 3, k) }
@inline(never) public func afterRange(_ r: Range<Int>, _ k: Int) -> Int { sink(r.upperBound, k) }
@inline(never) public func ownedThen(_ a: __owned [Int], _ b: inout Quad, _ k: Int) -> Int { b.b = k; return sink(a.count, k) }

// Results.
@inline(never) public func makeQuad(_ k: Int, _ z: Double) -> Quad { Quad(a: k, x: z, b: k &+ 1, y: z + 1) }
@inline(never) public func makeIF(_ k: Int32, _ z: Float) -> IF { IF(i: k, f: z, j: k &+ 1, g: z + 1) }
@inline(never) public func makeTuple(_ k: Int, _ z: Double) -> (Int, Double, Bool, Float) { (k, z, k > 0, Float(z)) }
@inline(never) public func makePay(_ k: Int) -> Pay { k > 0 ? .i(k) : .none }
@inline(never) public func makeBytes(_ k: UInt8) -> Bytes9 { Bytes9(a: k, b: 1, c: 2, d: 3, e: 4, f: 5, g: 6, h: 7, i: k &+ 1) }
@inline(never) public func makeOptInt(_ k: Int) -> Int? { k > 0 ? k : nil }
@inline(never) public func makeRange(_ k: Int) -> Range<Int> { k ..< k &+ 5 }

@inline(never) public func users(_ k: Int, _ z: Double, _ o: AnyObject) -> Int {
    let q = makeQuad(k, z)
    let f = makeIF(Int32(truncatingIfNeeded: k), Float(z))
    let t = makeTuple(k, z)
    var qq = q
    return afterEmpty(Empty(), k, (), 21)
        &+ afterHolds(HoldsEmpty(e: Empty(), n: k), 22)
        &+ afterIF(f, 23, 1.5) &+ afterF5(F5(a: 1, b: 2, c: 3, d: 4, e: 5), 24, 2.5)
        &+ afterBytes(makeBytes(UInt8(truncatingIfNeeded: k)), 25) &+ afterRef(RefFlag(o: o, b: true), 26)
        &+ afterOpt(OptPair(a: nil, b: 7), 27) &+ afterQuad(q, 28, 3.5) &+ afterWrap(Wrap(q: q), 29, 4.5)
        &+ afterPay(makePay(k), 30) &+ afterOptBool(nil, 31) &+ afterOptClosure(nil, 32)
        &+ afterMeta(Quad.self, K.self, 33) &+ afterOptK(nil, Unmanaged.passUnretained(K()), 34)
        &+ afterRange(makeRange(k), 35) &+ ownedThen([1, 2], &qq, 36)
        &+ (t.2 ? t.0 : Int(t.1)) &+ (makeOptInt(k) ?? 37)
}
