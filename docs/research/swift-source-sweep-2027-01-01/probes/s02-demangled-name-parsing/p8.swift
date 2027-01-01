// Probe 8: a closure of a specialized generic function, propagated into a
// function signature specialization. The clause then holds "> of " itself.
// apply2(f, x, y): returns f(x) != (y > 3)
@inline(never) func apply2(_ f: (Int) -> Bool, _ x: Int, _ y: Int) -> Bool { f(x) != (y > 3) }
// g2(a, k, j): apply2({ $0 > k && a == a }, j, k)
@inline(never) func g2<A: Comparable>(_ a: A, _ k: Int, _ j: Int) -> Bool { apply2({ $0 > k && a == a }, j, k) }
// g2(5, k, j)
@inline(never) public func useG2(_ k: Int, _ j: Int) -> Bool { g2(5, k, j) }
