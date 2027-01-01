// Probe 1: result buffers, self conventions, fulfilled metadata, single-payload-case enum.
public protocol P { func p() -> Int }
public struct Big { public var a, b, c, d, e: Int }
public final class Box<T> { public var v: T; public init(_ v: T) { self.v = v } }
public enum One { case only(Int) }
public struct G<T> { public var n: Int; public var m: Int }

@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }

// (Int, any P): direct Int in x0, `any P` through a buffer that is an ordinary leading argument (x0); n is x1, p is x2.
@inline(never) public func tupAny(_ n: Int, _ p: any P) -> (Int, any P) { (n &+ 41, p) }
// (any P, any P): two indirect results, no sret: buffers x0, x1; n in x2.
@inline(never) public func tupAny2(_ n: Int, _ p: any P) -> (any P, any P) { _ = sink(n, 5); return (p, p) }
// T.Type is an inexact source: T's metadata is still passed (x2).
@inline(never) public func metaFul<T>(_ t: T.Type, _ n: Int) -> Int { sink(n, MemoryLayout<T>.size) }
// Box<T> is a source: no metadata argument.
@inline(never) public func boxFul<T>(_ b: Box<T>, _ n: Int) -> Int { sink(n, MemoryLayout<T>.size) }
// One is a single-payload-case enum: it is its Int, one register.
@inline(never) public func oneThen(_ o: One, _ k: Int) -> Int { sink(k, 7) }
extension Big {
    // A five-word loadable struct: self by address. Where?
    @inline(never) public func sum(_ k: Int) -> Int { sink(a &+ e, k) }
}
extension G {
    // A loadable generic struct: self direct in x1, x2 after k; T metadata in x3.
    @inline(never) public func mix(_ k: Int) -> Int { sink(n &+ m, k &+ MemoryLayout<T>.size) }
}
@inline(never) public func callers(_ k: Int, _ p: any P, _ b: Box<Int>) -> Int {
    let (x, _) = tupAny(k, p)
    let (y, _) = tupAny2(k, p)
    return x &+ y.p() &+ metaFul(Int.self, k) &+ boxFul(b, k) &+ oneThen(.only(3), k)
        &+ Big(a: 1, b: 2, c: 3, d: 4, e: k).sum(k) &+ G<Int>(n: k, m: 9).mix(k)
}
