import Other
// Probe: casts and metatypes whose target is another image's type.
// Truth of every function is in its body; no lowering trick intended.
public var keep: Any.Type = Int.self
@inline(never) public func sink(_ t: Any.Type) { keep = t }

public class Holder<T> {
    public var v: AnyObject
    public var a: Any
    public init(v: AnyObject, a: Any) { self.v = v; self.a = a }
    // T comes from self's metadata: the accessor's key argument is a load.
    @inline(never) public func asBox() -> BoxC<T>? { v as? BoxC<T> }
    @inline(never) public func isBox() -> Bool { v is BoxC<T> }
    @inline(never) public func asBoxS() -> BoxS<T>? { a as? BoxS<T> }
    @inline(never) public func forceBox() -> BoxC<T> { v as! BoxC<T> }
    @inline(never) public func metaBox(_ t: AnyObject.Type) -> BoxC<T>.Type? { t as? BoxC<T>.Type }
}
@inline(never) public func direct<T>(_ o: AnyObject, _: T.Type) -> BoxC<T>? { o as? BoxC<T> }
@inline(never) public func nested<T>(_ o: AnyObject, _: T.Type) -> BoxC<BoxC<T>>? { o as? BoxC<BoxC<T>> }
@inline(never) public func plain(_ o: AnyObject) -> PlainC? { o as? PlainC }
@inline(never) public func concrete(_ o: AnyObject) -> BoxC<Int>? { o as? BoxC<Int> }
@inline(never) public func pairCast<T>(_ a: Any, _: T.Type) -> Bool { a is Pair<T, Int> }
@inline(never) public func plainS(_ a: Any) -> PlainS? { a as? PlainS }
@inline(never) public func metaOf<T>(_: T.Type) { sink(BoxS<T>.self) }
@inline(never) public func metaPlain() { sink(PlainS.self) }

// In-image generic accessors with a live use.
public struct G1<A> { var a: A }
public struct G3<A, B, C> { var a: A; var b: B; var c: C }
public struct G4<A, B, C, D> { var a: A; var b: B; var c: C; var d: D }
public struct GH<K: Hashable, V> { var k: K; var v: V }
public struct GH2<K: Hashable, V: Equatable> { var k: K; var v: V }
@inline(never) public func m1<T>(_: T.Type) { sink(G1<T>.self) }
@inline(never) public func m3<T>(_: T.Type) { sink(G3<T, Int, String>.self) }
@inline(never) public func m4<T>(_: T.Type) { sink(G4<T, Int, String, Bool>.self) }
@inline(never) public func mh<T: Hashable>(_: T.Type) { sink(GH<T, Int>.self) }
@inline(never) public func mh2<T: Hashable>(_: T.Type) { sink(GH2<T, Int>.self) }
@inline(never) public func isG1<T>(_ a: Any, _: T.Type) -> Bool { a is G1<T> }
@inline(never) public func isGH<T: Hashable>(_ a: Any, _: T.Type) -> Bool { a is GH<T, Int> }
@inline(never) public func isG4<T>(_ a: Any, _: T.Type) -> Bool { a is G4<T, Int, String, Bool> }
