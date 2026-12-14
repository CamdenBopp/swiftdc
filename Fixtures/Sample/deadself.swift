// The optimizer drops a `self` its method never reads and says so in the
// specialization's name: `function signature specialization <Arg[1] = Dead>
// of DeadSelf.Pair.none(Swift.Int) -> Swift.Int`. `Arg[n]` counts the
// formals first, so an index at or past their count is `self`, and every
// formal is still where the name prints it.

public struct Pair {
    public var a: Int; public var b: Int
    /// Never reads self. True result: n * 3.
    @inline(never) public func none(_ n: Int) -> Int { n &* 3 }
    /// Reads self: no specialization.
    @inline(never) public func first(_ n: Int) -> Int { a &+ n }
    /// Never reads its first formal: `Arg[0] = Dead`, which moves `n` to
    /// x0. True result: n + 11.
    @inline(never) public func skip(_ unused: Int, _ n: Int) -> Int { n &+ 11 }
}

public struct Wrap<T> {
    public var x: T
    /// Never reads self: a generic specialization under the dead-self one.
    /// True result for T == Double: n + 8.
    @inline(never) public func size(_ n: Int) -> Int { n &+ MemoryLayout<T>.size }
}

/// A free function's dead formal shifts the one after it: left alone.
/// True result: b * 23.
@inline(never) public func helper(_ a: Int, _ b: Int) -> Int { b &* 23 }

@inline(never) public func drive(_ n: Int) -> Int {
    Pair(a: 1, b: 2).none(n) &+ Pair(a: 3, b: 4).first(n) &+ Pair(a: 5, b: 6).skip(n, n &+ 1)
        &+ Wrap(x: 2.5).size(n) &+ helper(n, n &+ 2)
}
