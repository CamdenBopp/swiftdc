// Sprint G01-b: a generic function calling a requirement through the
// witness table it was passed, in an image built without library
// evolution, which keeps no `method descriptor` symbols.
//
// After its formals a generic function takes each type parameter's
// metadata, then one witness table per conformance requirement, in the
// signature's order. A witness is entered with `self` in x20 and, after
// its own formals, Self's metadata and Self's table.

public protocol P {
    func n() -> Int
    func scaled(_ k: Int) -> Int
    var size: Int { get }
}

public struct A: P {
    public var v: Int
    public init(_ v: Int) { self.v = v }
    public func n() -> Int { v &* 3 }
    public func scaled(_ k: Int) -> Int { v &* k }
    public var size: Int { v &+ 8 }
}

/// u.n(): requirement 0 of P, on B.
@inline(never) public func first<T, U: P>(_ t: T, _ u: U, _ z: Float) -> Int { u.n() }
/// u.scaled(k): requirement 1, one formal before Self's metadata.
@inline(never) public func second<U: P>(_ u: U, _ k: Int) -> Int { u.scaled(k) }
/// u.size: requirement 2, a getter, which takes nothing more.
@inline(never) public func third<U: P>(_ u: U) -> Int { u.size }
/// t.n() - u.n(): two tables, T's then U's.
@inline(never) public func both<T: P, U: P>(_ t: T, _ u: U) -> Int { t.n() &- u.n() }
/// A marker protocol before P: Sendable has no table, so P's is not
/// where a table per requirement would put it. u.n() + 1.
@inline(never) public func marked<T: Sendable, U: Sendable & P>(_ t: T, _ u: U) -> Int { u.n() &+ 1 }
/// A same-type requirement: one metadata for both. t.n() + u.n().
@inline(never) public func same<T: P, U>(_ t: T, _ u: U) -> Int where U == T { t.n() &+ u.n() }
