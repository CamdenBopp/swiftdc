// Probe 4: generic, existential and metadata runtime entry points.
public protocol P { func v() -> Int }
public protocol Q<T> { associatedtype T; func q() -> T }
public struct Big: P { var a = 1, b = 2, c = 3, d = 4; public func v() -> Int { a } }
public struct S: Q { public func q() -> Int { 1 } }
public enum MP<A, B> { case a(A), b(B), none }
public class Base { public var k: Int; public init?(k: Int) { if k < 0 { return nil }; self.k = k } }
public final class Gen<T> { public var t: T; public init(t: T) { self.t = t } }

@inline(never) public func box(_ a: Int, _ b: Int) -> any P { Big() }
@inline(never) public func unboxV(_ p: any P) -> Int { p.v() }
@inline(never) public func castP(_ a: Any) -> (any P)? { a as? any P }
@inline(never) public func castInt(_ a: Any, _ pad: Int) -> Int { a as! Int }
@inline(never) public func metaCast(_ t: Any.Type) -> Base.Type? { t as? Base.Type }
@inline(never) public func dynType(_ a: Any) -> Any.Type { type(of: a) }
@inline(never) public func existMeta(_ a: Int, _ b: Int) -> Any.Type { (any P).self }
@inline(never) public func extExistMeta(_ a: Int, _ b: Int) -> Any.Type { (any Q<Int>).self }
@inline(never) public func tupleMeta<T, U>(_ t: T.Type, _ u: U.Type) -> Any.Type { (T, U).self }
@inline(never) public func fnMeta<T>(_ t: T.Type) -> Any.Type { ((T) -> T).self }
@inline(never) public func mpTag<A, B>(_ e: MP<A, B>) -> Int { switch e { case .a: return 1; case .b: return 2; case .none: return 3 } }
@inline(never) public func mpMake<A, B>(_ b: B, _ a: A.Type) -> MP<A, B> { .b(b) }
@inline(never) public func genMake<T>(_ t: T) -> Gen<T> { Gen(t: t) }
@inline(never) public func copyArr<T>(_ a: [T]) -> [T] { var b = a; b.reserveCapacity(a.count + 1); return b }
@inline(never) public func capBox<T>(_ t: T) -> () -> T { { t } }
@inline(never) public func noEscape(_ a: Int, _ f: () -> Int) -> Int { withoutActuallyEscaping(f) { g in g() + a } }
@inline(never) public func conforms<T>(_ t: T) -> Bool { t is any P }
@inline(never) public func inoutBox(_ x: Int) -> Int { var y = x; let f = { y += 1 }; f(); f(); return y }
@inline(never) public func optAny(_ a: AnyObject?) -> String { String(describing: a) }
