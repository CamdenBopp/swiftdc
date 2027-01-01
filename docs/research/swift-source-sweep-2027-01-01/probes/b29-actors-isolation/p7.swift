// Probe 7: an async function that hops to the generic executor on entry and
// returns indirectly. The result buffer is x0 (no sret in the async ABI), so
// the formals start at x1 even though no isolation prefix exists.
// Own code, written for this review.
@inline(never) public func sink(_ a: Int, _ b: Int) { print(a, b) }
public struct Big { public var a, b, c, d, e: Int }

// True behaviour: sink(a, b); returns Big(a, b, c, 0, 0). x0 = result, a..c = x1..x3.
@concurrent public func ccBigHop(_ a: Int, _ b: Int, _ c: Int) async -> Big {
    sink(a, b)
    return Big(a: a, b: b, c: c, d: 0, e: 0)
}
// True behaviour: sink(n, m); returns x. x0 = result, x1 = &x, n = x2, m = x3, T = x4.
@concurrent public func ccGen<T>(_ x: T, _ n: Int, _ m: Int) async -> T {
    sink(n, m)
    return x
}
public final class Maker {
    var k = 1
    public init() {}
    // True behaviour: sink(a, b); Big(a, b, k, 0, 0). x0 = result, a = x1, b = x2, self = x20.
    @concurrent public func make(_ a: Int, _ b: Int) async -> Big {
        sink(a, b)
        return Big(a: a, b: b, c: k, d: 0, e: 0)
    }
}
