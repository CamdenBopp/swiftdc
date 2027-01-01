// Probe 1: printed-name shapes. Each function's true behaviour is in its comment.
infix operator |>: AdditionPrecedence
infix operator =>: AdditionPrecedence
infix operator +<: AdditionPrecedence
infix operator <+>: AdditionPrecedence

public struct V { public var a: Int; public var b: Int }

// returns lhs.a - rhs.b
@inline(never) public func |> (lhs: V, rhs: V) -> Int { lhs.a &- rhs.b }
// returns lhs.b - rhs.a
@inline(never) public func => (lhs: V, rhs: V) -> Int { lhs.b &- rhs.a }
// returns lhs.a - rhs.a
@inline(never) public func +< (lhs: V, rhs: V) -> Int { lhs.a &- rhs.a }
// returns lhs.b - rhs.b
@inline(never) public func <+> (lhs: V, rhs: V) -> Int { lhs.b &- rhs.b }

extension V {
    // returns l.a - r.b
    @inline(never) public static func &>> (l: V, r: V) -> Int { l.a &- r.b }
}

// raw identifiers (SE-0451)
// returns y - x
@inline(never) public func `sub (a, b) -> c`(_ x: Int, _ y: Int) -> Int { y &- x }
// returns x - y
@inline(never) public func `x in y`(_ x: Int, _ y: Int) -> Int { x &- y }
// returns y
@inline(never) public func `get : Int`(_ x: Int, _ y: Int) -> Int { y }
// label with raw identifier; returns b - a
@inline(never) public func rawLabel(`a, b`: Int, `c) -> (d`: Int) -> Int { `c) -> (d` &- `a, b` }

// default argument generator: takes nothing, returns 41 + seed()
@inline(never) public func seed() -> Int { Int(CommandLine.argc) }
@inline(never) public func withDefault(x: Int = seed() &+ 41, y: Double, z: Int) -> Bool { x > z }

// labeled tuple parameter: returns p.y - q
@inline(never) public func tup(p: (x: Int, y: Int), q: Int) -> Int { p.y &- q }
// function returning a throwing closure
@inline(never) public func mk(_ k: Int) -> (Int) throws -> Int { { $0 &+ k } }
// labels named like printer keywords; returns of - `in`
@inline(never) public func kw(in a: Int, of b: Int, where c: Int) -> Int { b &- a }
// variadic then int; returns n
@inline(never) public func va(_ xs: Int..., n: Int) -> Int { n &+ xs.count }
// autoclosure: returns k - f()
@inline(never) public func ac(_ f: @autoclosure () -> Int, k: Int) -> Int { k &- f() }
// inout + sending + __owned
@inline(never) public func own(_ a: __owned V, _ b: inout Int, _ c: sending V) -> Int { b &+= a.a; return c.b }
public enum E: Error { case a, b }
// typed throws with tuple param
@inline(never) public func tt(_ p: (Int, Int), _ k: Int) throws(E) -> Int { if k == 0 { throw .b }; return p.1 &- k }

public struct G<T> {
    public var t: T
    public var n: Int
    // subscript with labels; returns n + at - by
    public subscript(at i: Int, by j: Int) -> Int {
        @inline(never) get { n &+ i &- j }
        @inline(never) set { n = newValue &- i &+ j }
    }
    // generic subscript
    public subscript<U: BinaryInteger>(g u: U, k: Int) -> Int {
        @inline(never) get { n &+ k }
    }
    @inline(never) public static subscript(s i: Int, t j: Int) -> Int { j &- i }
}
extension G where T == (Int) -> Int {
    // returns t(k) + n
    @inline(never) public func call(_ k: Int, _ j: Int) -> Int { t(j) &+ n }
}
extension Array where Element == (a: Int, b: Int) {
    @inline(never) public func pick(_ i: Int, _ j: Int) -> Int { self[j].b &+ i }
}
public final class C {
    var v = 0
    // returns b - a
    @inline(never) public func m(_ a: Int, _ b: Int) -> Int { b &- a &+ v }
    public init() {}
}
// curry thunk user
@inline(never) public func curry(_ c: C) -> (Int, Int) -> Int { c.m }
// local function with generic + capture
@inline(never) public func outer(_ a: Int, _ b: Int) -> Int {
    @inline(never) func loc<T: BinaryInteger>(_ t: T, _ u: Int) -> Int { u &+ b &+ Int(t) }
    return loc(UInt8(truncatingIfNeeded: a), a)
}
