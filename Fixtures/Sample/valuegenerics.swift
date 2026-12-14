// Value generic parameters. A function's `let N: Int` is passed as an Int
// after the formals, in generic-parameter order, and its mangling marks it
// with a value marker whose children are the parameter and its type. True
// behaviour: `interface` prints `func vn<let A: Swift.Int>(…)`, and a value
// parameter after a type parameter keeps its `let` (`tn<A, let B:
// Swift.Int>`), where it printed as a type parameter (`vn<A>`).
public struct V<let N: Int> {
    public var x: Int
    public init(x: Int) { self.x = x }
}
@inline(never) public func vn<let N: Int>(_ v: V<N>) -> Int { N &+ v.x }
@inline(never) public func tn<T, let N: Int>(_ t: T, _ v: V<N>) -> Int { N &+ MemoryLayout<T>.size }
@inline(never) public func nt<let N: Int, T>(_ v: V<N>, _ t: T) -> Int { N &* 3 &+ MemoryLayout<T>.stride }
