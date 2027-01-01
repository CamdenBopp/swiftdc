import Other
// Probe: how often an imported generic type's accessor loses its key argument,
// and the final-class fast cast (GenCast.cpp emitFastClassCastIfPossible).
public var keep: Any.Type = Int.self
@inline(never) public func sink(_ t: Any.Type) { keep = t }
public class Base { public init() {} }
public final class Leaf: Base { public var n = 7 }
public enum Oops: Error { case a }
public class Thrower { public var n: Int
    public init(_ x: Int) throws { if x < 0 { throw Oops.a }; n = x } }

// Each is true as written.
@inline(never) public func f1<A, B>(_ a: Any, _: A.Type, _: B.Type) -> Bool { a is BoxS<B> }
@inline(never) public func f2<A>(_ a: Any, _ c: Bool, _: A.Type) -> Bool { a is BoxS<A> }
public struct W<T> { public var n = 0
    public init() {}
    @inline(never) public func f4(_ a: Any) -> Bool { a is BoxS<T> }
    @inline(never) public func f4c(_ o: AnyObject) -> BoxC<T>? { o as? BoxC<T> }
    @inline(never) public func f4m() { sink(BoxS<T>.self) }
}
@inline(never) public func f5<S: Sequence>(_ a: Any, _: S.Type) -> Bool { a is BoxS<S.Element> }
@inline(never) public func f6<A, B>(_ o: AnyObject, _: A.Type, _: B.Type) -> BoxC<B>? { o as? BoxC<B> }
@inline(never) public func f7<A, B>(_: A.Type, _: B.Type) { sink(BoxS<B>.self) }
@inline(never) public func f8<A, B>(_ a: Any, _: A.Type, _: B.Type) -> BoxS<B> { a as! BoxS<B> }
@inline(never) public func f9<A, B>(_ t: Any.Type, _: A.Type, _: B.Type) -> Bool { t is BoxC<B>.Type }

@inline(never) public func finalForce(_ b: Base) -> Leaf { b as! Leaf }
@inline(never) public func finalIs(_ b: Base) -> Bool { b is Leaf }
@inline(never) public func finalOpt(_ b: Base?) -> Int { (b as? Leaf)?.n ?? -1 }
@inline(never) public func mkThrower(_ x: Int) throws -> Thrower { try Thrower(x) }
