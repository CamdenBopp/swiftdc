// Generic contexts: what each descriptor's header, parameters and
// requirements encode, and how members receive their metadata.

public protocol Shape { func area() -> Int }
public protocol Named { var name: Int { get } }
open class Animal { public init() {} }

// Two plain key parameters, no requirement.
public struct Pair<A, B> {
    var a: A
    var b: B
    var n: Int
    @inline(never) public func first() -> A { a }
    @inline(never) public func second() -> B { b }
}

// Nested generic: Inner's descriptor lists T (inherited) then U.
public struct Outer<T> {
    public struct Inner<U> {
        var t: T
        var u: U
        @inline(never) public func getU() -> U { u }
        @inline(never) public func getT() -> T { t }
    }
}

// Same-type requirement: E has no key argument; metadata holds S, S: Sequence.
public final class Same<S: Sequence, E> where S.Element == E {
    var s: S
    var e: E?
    public init(s: S) { self.s = s }
    @inline(never) public func put(_ x: E) { e = x }
    @inline(never) public func seq() -> S { s }
}

// Key conformances in canonical order (Named before Shape), plus a member-type one.
public final class Multi<T: Shape & Named, U: Sequence> where U.Element: Shape {
    var t: T
    var u: U
    public init(t: T, u: U) { self.t = t; self.u = u }
    @inline(never) public func area() -> Int { t.area() }
    @inline(never) public func name() -> Int { t.name }
    @inline(never) public func total() -> Int { var r = 0; for x in u { r &+= x.area() }; return r }
}

// Layout and base-class requirements: no key argument for either.
public final class Refs<T: AnyObject, U: Animal, V: Shape> {
    var t: T
    var u: U
    var v: V
    public init(t: T, u: U, v: V) { self.t = t; self.u = u; self.v = v }
    @inline(never) public func area() -> Int { v.area() }
}

// Inverted protocol requirement.
public struct NC<T: ~Copyable>: ~Copyable {
    var t: T
    public init(_ t: consuming T) { self.t = t }
    @inline(never) public consuming func take() -> T { t }
}

// Parameter pack.
public struct Pk<each T> {
    var v: (repeat each T)
    public init(_ v: repeat each T) { self.v = (repeat each v) }
    @inline(never) public func get() -> (repeat each T) { v }
}

// Value generic parameter.
public struct Vec<let N: Int, T> {
    var first: T
    public init(_ t: T) { first = t }
    @inline(never) public func count() -> Int { N }
    @inline(never) public func head() -> T { first }
}

// Private generic type: its parent is an anonymous context.
private struct Hidden<T> {
    var t: T
    @inline(never) func g() -> T { t }
}
public func useHidden(_ x: Int) -> Int { Hidden(t: x).g() }

// Local type in a function: anonymous context parent.
public func maker() -> Any {
    struct Local { var q = 5; @inline(never) func f() -> Int { q } }
    return Local().f()
}

// Fragile subclass reading an inherited field directly.
open class Base { var a: Int = 1; var c: Int = 5; public init() {} }
public final class Leaf: Base {
    var b: Int = 2
    @inline(never) public func sum() -> Int { a &+ b &+ c }
}

// Constrained extension nesting a generic type.
extension Outer where T: Shape {
    public final class Deep<W> {
        var w: W
        var t: T
        public init(w: W, t: T) { self.w = w; self.t = t }
        @inline(never) public func area() -> Int { t.area() }
        @inline(never) public func getW() -> W { w }
    }
}
