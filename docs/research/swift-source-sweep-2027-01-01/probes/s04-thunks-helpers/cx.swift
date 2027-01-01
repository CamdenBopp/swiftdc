// Probe 5: what a forwarder's x20 is (box, single object, generic bindings), existential helpers (own code).
public final class Box { public var v: Int = 3; public var w: Int = 4; public init() {} }
public protocol P { func p() -> Int; mutating func grow(_ n: Int) }
public struct S1: P { public var a: Int; public func p() -> Int { a }; public mutating func grow(_ n: Int) { a &+= n } }
@inline(never) public func sinkI(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ b &* c }
// single Swift-refcounted capture: no box, x20 is the Box itself.
@inline(never) public func capBox(_ b: Box) -> (Int) -> Int { { sinkI($0, b.v, b.w) } }
// two captures: a real box, captures at 0x10 and 0x18.
@inline(never) public func capTwo(_ b: Box, _ k: Int) -> (Int) -> Int { { sinkI($0, b.v, k) } }
// concrete formals inside a generic function: the context starts with the bindings.
@inline(never) public func capGenK<T: P>(_ t: T, _ k: Int) -> (Int) -> Int { { sinkI($0, k, t.p()) } }
// narrow and float captures.
@inline(never) public func capNarrow(_ f: Bool, _ d: Double, _ i: Int32) -> (Int) -> Int { { sinkI($0, f ? 1 : 2, Int(i) &+ Int(d)) } }
// existential helpers.
@inline(never) public func growAny(_ s: inout any P, _ n: Int) { s.grow(n) }
@inline(never) public func readAny(_ s: any P) -> Int { s.p() }
@inline(never) public func copyAny(_ s: any P) -> any P { var t = s; t.grow(1); return t }
