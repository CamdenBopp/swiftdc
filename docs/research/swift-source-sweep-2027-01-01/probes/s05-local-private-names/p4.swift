// Probe 4: one type nested in a function-local type, plus a top-level type with the
// same short name and different fields. True behaviour: Inner.Deeper.m returns beta,
// the second stored word; Inner.Deeper.n returns alpha, the first. Written for the s05 review.
public struct Deeper { public var top1: Int; public var top2: Int
    @inline(never) public func top() -> Int { top2 } }
public enum Outer { public struct Deeper { public var o1: Int; public var o2: Int
    @inline(never) public func om() -> Int { o2 } } }

@inline(never) public func first(_ k: Int) -> Int {
    struct Inner { struct Deeper { var alpha: Int; var beta: Int
        @inline(never) func m() -> Int { beta }
        @inline(never) func n() -> Int { alpha }
        @inline(never) mutating func set(_ v: Int) { beta = v } } }
    var d = Inner.Deeper(alpha: k, beta: k &+ 1); d.set(k &* 3)
    return d.m() &+ d.n()
}
