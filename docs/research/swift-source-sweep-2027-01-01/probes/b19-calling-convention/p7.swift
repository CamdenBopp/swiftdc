// Probe 7: results in more than two registers, read after the call while the caller's own
// formals were in the same registers before it; methods with an address-only tuple element.
public protocol P { func p() -> Int }
public struct T3 { public var a, b, c: Int }
public struct D3 { public var x, y, z: Double }
public final class C {
    public var n = 0
    public init() {}
    // self in x20; the `any P` buffer is x0, k is x1, p is x2.
    @inline(never) public func pair(_ k: Int, _ p: any P) -> (Int, any P) { (k &+ n, p) }
}
public struct S {
    public var m: Int
    // buffer x0, k x1, p x2, self.m x3.
    @inline(never) public func pair(_ k: Int, _ p: any P) -> (Int, any P) { (k &+ m, p) }
}
@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }
@inline(never) public func three(_ k: Int) -> (Int, Int, Int) { (k &+ 1, k &+ 2, k &* 5) }
@inline(never) public func four(_ k: Int) -> (Int, Int, Int, Int) { (k &+ 1, k &+ 2, k &* 5, k &* 7) }
@inline(never) public func twoD(_ k: Double) -> (Double, Double) { (k + 1, k * 3) }
@inline(never) public func mixed(_ k: Int, _ z: Double) -> (Int, Double, Int, Double) { (k &+ 1, z + 1, k &* 5, z * 3) }
@inline(never) public func makeT3(_ k: Int) -> T3 { T3(a: k &+ 1, b: k &+ 2, c: k &* 5) }
@inline(never) public func makeD3(_ k: Double) -> D3 { D3(x: k + 1, y: k + 2, z: k * 5) }

// Each reads a result word from the register that held one of its own formals before the call.
@inline(never) public func useThree(_ a: Int, _ b: Int, _ c: Int) -> Int { let t = three(a); return sink(t.2, c) &+ t.1 &+ b }
@inline(never) public func useFour(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> Int { let t = four(a); return sink(t.3, d) &+ sink(t.2, c) }
@inline(never) public func useTwoD(_ a: Double, _ b: Double) -> Double { let t = twoD(a); return t.1 * 2 + b }
@inline(never) public func useMixed(_ a: Int, _ b: Int, _ z: Double, _ w: Double) -> Double { let t = mixed(a, z); return Double(sink(t.2, b)) + t.3 + w }
@inline(never) public func useT3(_ a: Int, _ b: Int, _ c: Int) -> Int { let t = makeT3(a); return sink(t.c, c) &+ t.b &+ b }
@inline(never) public func useD3(_ a: Double, _ b: Double, _ c: Double) -> Double { let t = makeD3(a); return t.z * 2 + t.y + b + c }
@inline(never) public func usePairs(_ c: C, _ s: S, _ k: Int, _ p: any P) -> Int { c.pair(k, p).0 &+ s.pair(k &+ 9, p).0 }
