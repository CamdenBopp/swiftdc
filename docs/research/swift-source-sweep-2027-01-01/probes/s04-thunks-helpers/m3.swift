// Probe 7: merged forwarders of closures with no formals; zero-register formals; stack-passed appended word (own code).
@inline(never) public func sinkI(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ b &* c }
@inline(never) public func sink9(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int, _ i: Int) -> Int { a &+ b &+ c &+ d &+ e &+ f &+ g &+ h &* i }
// closures of no parameters that differ in one constant: the forwarders merge.
@inline(never) public func mkA(_ k: Int) -> () -> Int { { sinkI(k, k, 71) &+ sinkI(k, 1, 71) &+ sinkI(1, k, 71) &+ sinkI(2, k, 71) } }
@inline(never) public func mkB(_ k: Int) -> () -> Int { { sinkI(k, k, 72) &+ sinkI(k, 1, 72) &+ sinkI(1, k, 72) &+ sinkI(2, k, 72) } }
public struct Empty { public init() {} }
// two zero-register formals before an Int: printed formals 3, general registers 1.
@inline(never) func z1(_ e: Empty, _ m: Int.Type, _ n: Int) -> Int { sinkI(n, n, 41) &+ sinkI(n, 1, 41) &+ sinkI(1, n, 41) &+ sinkI(2, n, 41) }
@inline(never) func z2(_ e: Empty, _ m: Int.Type, _ n: Int) -> Int { sinkI(n, n, 42) &+ sinkI(n, 1, 42) &+ sinkI(1, n, 42) &+ sinkI(2, n, 42) }
public func callZ(_ a: Int, _ b: Int, _ c: Int) -> Int { z2(Empty(), Int.self, a) &+ b &* c }
// eight Int formals: the appended word goes to the stack.
@inline(never) func e1(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int) -> Int { sink9(a, b, c, d, e, f, g, h, 51) &+ sink9(h, g, f, e, d, c, b, a, 51) &+ sink9(a, a, c, d, e, f, g, h, 51) }
@inline(never) func e2(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int) -> Int { sink9(a, b, c, d, e, f, g, h, 52) &+ sink9(h, g, f, e, d, c, b, a, 52) &+ sink9(a, a, c, d, e, f, g, h, 52) }
public func callE(_ a: Int, _ b: Int) -> Int { e2(a, b, 3, 4, 5, 6, 7, 8) &+ 1 }
// generic: appended after the metadata.
public protocol P { func p() -> Int }
@inline(never) func g1<T: P>(_ t: T, _ n: Int) -> Int { sinkI(n, t.p(), 61) &+ sinkI(n, 1, 61) &+ sinkI(1, n, 61) &+ sinkI(2, n, 61) }
@inline(never) func g2<T: P>(_ t: T, _ n: Int) -> Int { sinkI(n, t.p(), 62) &+ sinkI(n, 1, 62) &+ sinkI(1, n, 62) &+ sinkI(2, n, 62) }
public struct Q: P { public var v: Int; public func p() -> Int { v } }
@_optimize(none) public func callG(_ q: Q, _ n: Int) -> Int { g2(q, n) &+ 1 }
