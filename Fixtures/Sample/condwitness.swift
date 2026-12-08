// Calls through a conditional conformance's tables (sprint #130, G03-c).
// `Wrap<T>: P where T: Q` keeps T's Q table among the conditional
// requirements of the instantiated P table, just before word 0 (word
// -1). A witness of P for Wrap<T> loads it from there to call `q`.

public protocol Q { func q() -> Int }
public protocol R { func r() -> Int }
public protocol P { func p() -> Int }

public struct Wrap<T> {
    public var x: T
    public init(_ x: T) { self.x = x }
}

// TRUE: `x.q()` calls Q requirement 0 through T's Q table, word -1 of
// the conformance's P table.
extension Wrap: P where T: Q {
    public func p() -> Int { x.q() + 31 }
}

public struct Pair<T, U> {
    public var t: T
    public var u: U
}

// TRUE: two conditional requirements: T's Q table at word -1, U's R
// table at word -2 (the order of the conformance's requirements).
extension Pair: P where T: Q, U: R {
    public func p() -> Int { t.q() + u.r() + 32 }
}

public struct One: Q { public init() {}; public func q() -> Int { 1 } }
public struct Two: Q { public init() {}; public func q() -> Int { 2 } }

@inline(never) public func callP<T: P>(_ v: T) -> Int { v.p() }
@inline(never) public func both() -> Int { callP(Wrap(One())) + callP(Wrap(Two())) }

// TRUE: a formal comes first: n in x0, Wrap<A>'s metadata in x1, T's Q
// table in x2; `x.q() + n` calls Q requirement 0.
extension Wrap where T: Q {
    public func plus(_ n: Int) -> Int { x.q() + n }
}

// Control: Boxed's own `T: Q` is fulfilled by its metadata, so only the
// extension's R table is passed. Not modelled: both calls stay unresolved.
public struct Boxed<T: Q> {
    public var x: T
}
extension Boxed where T: R {
    public func both() -> Int { x.q() + x.r() }
}

// Control: a class's method gets Self's metadata from self's isa, not a
// register, so the struct layout does not apply: unresolved.
public final class Holder<T> {
    public var x: T
    public init(_ x: T) { self.x = x }
}
extension Holder where T: Q {
    public func held() -> Int { x.q() + 33 }
}

// Control: seven formals take x0-x6 and Wrap<A>'s metadata x7, so T's Q
// table is on the stack, which is not seeded: unresolved.
extension Wrap where T: Q {
    @inline(never)
    public func seven(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int) -> Int {
        x.q() &+ a &+ b &+ c &+ d &+ e &+ f &+ g
    }
}

public struct Five { public var a, b, c, d, e: Int }

// Control: the same seven formals with a result returned through x8:
// x8 is the result's address, never T's Q table, so its stores are the
// result's fields and q() stays unresolved.
extension Wrap where T: Q {
    @inline(never)
    public func sevenOut(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int) -> Five {
        Five(a: x.q(), b: a &+ b, c: c &+ d, d: e &+ f, e: g)
    }
}
