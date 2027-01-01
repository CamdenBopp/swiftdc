// Probe 3: same-named types nested in function-local types, and a top-level type of
// the same name. True behaviour: first().m returns beta (offset 8), second().m returns
// gamma (offset 0), Deeper.top returns top2 (offset 8). Written for the s05 review.
public struct Deeper { public var top1: Int; public var top2: Int
    @inline(never) public func top() -> Int { top2 } }

@inline(never) public func first(_ k: Int) -> Int {
    struct Inner { struct Deeper { var alpha: Int; var beta: Int
        @inline(never) func m() -> Int { beta }
        @inline(never) mutating func set(_ v: Int) { beta = v } } }
    var d = Inner.Deeper(alpha: k, beta: k &+ 1); d.set(k &* 3)
    return d.m()
}
@inline(never) public func second(_ k: Int) -> Int {
    struct Inner { struct Deeper { var gamma: Int; var delta: Int; var eps: Int
        @inline(never) func m() -> Int { gamma }
        @inline(never) mutating func set(_ v: Int) { eps = v } } }
    var d = Inner.Deeper(gamma: k, delta: k &+ 1, eps: 0); d.set(k &* 5)
    return d.m() &+ d.eps
}
@inline(never) public func third(_ k: Int) -> Int {
    final class Node { var left: Int = 1; var right: Int = 2
        final class Leaf { var weight: Int = 3; var depth: Int = 4
            @inline(never) func w() -> Int { depth } } }
    return Node.Leaf().w() &+ k
}
@inline(never) public func fourth(_ k: Int) -> Int {
    final class Node { var x: Int = 1
        final class Leaf { var colour: Int = 3; var size: Int = 4; var age: Int = 5
            @inline(never) func w() -> Int { age } } }
    return Node.Leaf().w() &+ k
}
