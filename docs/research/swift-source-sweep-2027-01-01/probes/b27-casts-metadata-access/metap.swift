// Probe: metadata access forms in lib/IRGen/MetadataRequest.cpp and allocation in GenHeap.cpp.
public protocol P { func p() -> Int }
public struct G1<A> { var a: A }
public struct G3<A, B, C> { var a: A; var b: B; var c: C }
public struct G4<A, B, C, D> { var a: A; var b: B; var c: C; var d: D }
public struct GH<K: Hashable, V> { var k: K; var v: V }            // 3 key args: K, V, K: Hashable
public struct GH2<K: Hashable, V: Equatable> { var k: K; var v: V } // 4 key args: a buffer
public class GC<T> { var t: T; public init(_ t: T) { self.t = t } }
public final class Node { var a: Int; var b: Int
    init(_ a: Int, _ b: Int) { self.a = a; self.b = b }
    deinit { side += 1 } }
public var side = 0
public class Fail { var a: Int; var s: String
    public init?(_ x: Int) { s = "s"; if x < 0 { return nil }; a = x } }
public enum Err: Error { case a(Int), b }

@inline(never) public func sink(_ t: Any.Type) { side += 1 }
@inline(never) func use(_ n: Node) -> Int { n.a &+ n.b }

@inline(never) public func m1<T>(_: T.Type) { sink(G1<T>.self) }
@inline(never) public func m3<T>(_: T.Type) { sink(G3<T, Int, String>.self) }
@inline(never) public func m4<T>(_: T.Type) { sink(G4<T, Int, String, Bool>.self) }
@inline(never) public func mh<T: Hashable>(_: T.Type) { sink(GH<T, Int>.self) }
@inline(never) public func mh2<T: Hashable>(_: T.Type) { sink(GH2<T, Int>.self) }
@inline(never) public func concrete() { sink(G3<Int, Int, String>.self) }
@inline(never) public func tuple<T>(_: T.Type) { sink((T, Int).self) }
@inline(never) public func tuple4<T>(_: T.Type) { sink((T, Int, T, Bool).self) }
@inline(never) public func fn<T>(_: T.Type) { sink(((T) -> Int).self) }
@inline(never) public func exist() { sink((any P).self) }
@inline(never) public func meta<T>(_: T.Type) { sink(T.Type.self) }
@inline(never) public func newGC<T>(_ t: T) -> GC<T> { GC(t) }
@inline(never) public func size<T>(_: T.Type) -> Int { MemoryLayout<G1<T>>.size }
@inline(never) public func optArr<T>(_: T.Type) { sink([T]?.self) }

@inline(never) public func stackProm(_ x: Int) -> Int { let n = Node(x, 2); return use(n) }
@inline(never) public func box(_ x: Int) -> () -> Int { var c = x; return { c += 1; return c } }
@inline(never) public func gbox<T>(_ x: T) -> () -> T { var c = x; return { c } }
@inline(never) public func capt(_ a: Int, _ b: String) -> () -> Int { { a &+ b.count } }
@inline(never) public func mkArr(_ a: Int) -> [Int] { [a, a, a] }
@inline(never) public func localArr(_ a: Int) -> Int { let r = [a, a &+ 1, a &+ 2]; return r[a & 1] }
public let staticArr = [1, 2, 3, 4]
@inline(never) public func thrower(_ x: Int) throws { if x > 0 { throw Err.a(x) } }
@inline(never) public func mkNode(_ x: Int) -> Node { Node(x, x) }
