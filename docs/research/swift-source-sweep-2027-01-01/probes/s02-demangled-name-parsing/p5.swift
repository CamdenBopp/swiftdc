// Probe 5: a member whose generic parameter comes from its context, so its
// printed head has no generic clause before the argument list.
public struct G5<T> {
    public var t: T
    public var n: Int
    // returns (t, j - k): the T through a buffer, the Int directly
    @inline(never) public func pair(_ k: Int, _ j: Int) -> (T, Int) { (t, j &- k) }
    // returns (t, t): two buffers
    @inline(never) public func two(_ k: Int, _ j: Int) -> (T, T) { (t, t) }
    // static: returns (t, j - k)
    @inline(never) public static func sp(_ k: Int, _ j: Int, _ t: T) -> (T, Int) { (t, j &- k) }
}
public final class C5<T> {
    var t: T
    var n = 0
    public init(_ t: T) { self.t = t }
    // returns (t, j - k + n)
    @inline(never) public func pair(_ k: Int, _ j: Int) -> (T, Int) { (t, j &- k &+ n) }
}
public protocol PP { associatedtype E; var e: E { get } }
extension PP {
    // returns (e, j - k)
    @inline(never) public func pe(_ k: Int, _ j: Int) -> (E, Int) { (e, j &- k) }
}
// free generic for comparison: returns (a, j - k)
@inline(never) public func fp<A>(_ a: A, _ k: Int, _ j: Int) -> (A, Int) { (a, j &- k) }
// g.pair(b, a).1
@inline(never) public func callPair(_ g: G5<String>, _ a: Int, _ b: Int) -> Int { g.pair(b, a).1 }
// c.pair(b, a).1
@inline(never) public func callC(_ c: C5<String>, _ a: Int, _ b: Int) -> Int { c.pair(b, a).1 }
