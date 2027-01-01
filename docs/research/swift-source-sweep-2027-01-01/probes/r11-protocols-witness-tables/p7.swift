// Probe 7 (library evolution): requirements named by method descriptors, generic class arguments,
// two classes with one simple name, a generic type conforming to the image's own resilient protocol.
public protocol Q { func q0() -> Int; func q1() -> Int; func q2() -> Int }
public protocol R { func r0() -> Int; func r1() -> Int; func r2() -> Int }
public protocol V {
    var v: Int { get set }
    subscript(d: Double) -> Int { get }
    static func sd(_ d: Double) -> Int
    init(d: Double)
    func a0() async -> Int
    func md(_ d: Double, _ i: Int) -> Int
}
public enum NA { public final class Node<T: Q> { var t: T; init(t: T) { self.t = t }
    @inline(never) public func run() -> Int { t.q1() &+ 11 } } }
public enum NB { public final class Node<T: R> { var t: T; init(t: T) { self.t = t }
    @inline(never) public func run() -> Int { t.r2() &+ 22 } } }
public final class Two<A: Q, B: R> { var a: A; var b: B; init(a: A, b: B) { self.a = a; self.b = b }
    @inline(never) public func run() -> Int { a.q1() &+ b.r2() &+ 33 } }
public class Gauge<M: Q> { var m: M; init(m: M) { self.m = m }
    @inline(never) public func read() -> Int { m.q2() &+ 44 } }
public final class Sub<X: Q, Y: R>: Gauge<X> { var y: Y; init(x: X, y: Y) { self.y = y; super.init(m: x) }
    @inline(never) public func both() -> Int { m.q0() &+ y.r1() &+ 55 } }

@inline(never) public func gV<T: V>(_ t: inout T, _ d: Double) -> Int { t.v = 3; return t[d] &+ T.sd(d) &+ t.md(d, 7) &+ 66 }
@inline(never) public func gVInit<T: V>(_ d: Double) -> T { T(d: d) }
@inline(never) public func gVMod<T: V>(_ t: inout T) { t.v += 77 }
@inline(never) public func eV(_ e: any V, _ d: Double) -> Int { e[d] &+ e.md(d, 9) &+ 88 }

public struct GS<T>: Q { var t: T
    public func q0() -> Int { 100 }
    public func q1() -> Int { 101 }
    public func q2() -> Int { 102 } }
struct Plain: R { func r0() -> Int { 200 }; func r1() -> Int { 201 }; func r2() -> Int { 202 } }
protocol Hidden { func h0() -> Int; func h1() -> Int }
struct HS: Hidden { @inline(never) func h0() -> Int { 300 }; @inline(never) func h1() -> Int { 301 } }
struct HG<T>: Hidden { var t: T; @inline(never) func h0() -> Int { 400 }; @inline(never) func h1() -> Int { 401 } }
@inline(never) func useHidden<T: Hidden>(_ t: T) -> Int { t.h1() &+ 500 }
@inline(never) public func entry() -> Int { useHidden(HS()) &+ useHidden(HG(t: 1)) &+ NB.Node(t: Plain()).run() }
