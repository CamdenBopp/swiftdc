// Probe 5: a tuple result with one address-only element beside a direct
// element, in functions whose own name has no generic clause. GenCall.cpp
// expandDirectResult: "Disable the use of sret if we have a non-trivial
// direct result", so the element's buffer is x0 and the formals start at x1.
import Foundation
public protocol Shape { func area() -> Int }
public struct Sq: Shape { public var s: Int; public init(s: Int) { self.s = s }
    @inline(never) public func area() -> Int { s &* s } }

// True behaviour: returns (Sq(s: k), k + 5). x0 = buffer, x1 = k.
@inline(never) public func someAndInt(_ k: Int) -> (some Shape, Int) { (Sq(s: k), k &+ 5) }
// True behaviour: returns (k as Any, j - k). x0 = buffer, x1 = k, x2 = j.
@inline(never) public func anyAndInt(_ k: Int, _ j: Int) -> (Any, Int) { (k, j &- k) }
// True behaviour: returns (u, k * 3). x0 = buffer, x1 = u (address), x2 = k.
@inline(never) public func urlAndInt(_ u: URL, _ k: Int) -> (URL, Int) { (u, k &* 3) }

public struct Box<T> {
    public var item: T
    public var n: Int
    // True behaviour: returns (item, n + k). x0 = buffer, x1 = k, x20 = self.
    @inline(never) public func pair(_ k: Int) -> (T, Int) { (item, n &+ k) }
}
public struct Holder { public var n: Int
    // True behaviour: returns (Sq(s: n), n - k). x0 = buffer, x1 = k, x2 = self.n.
    @inline(never) public func pair(_ k: Int) -> (some Shape, Int) { (Sq(s: n), n &- k) } }

@inline(never) public func callers(_ a: Int, _ u: URL) -> Int {
    let p = someAndInt(a)
    let q = anyAndInt(a, 40)
    let r = urlAndInt(u, a)
    let s = Box(item: a, n: 6).pair(70)
    let t = Holder(n: a).pair(80)
    return p.1 &+ q.1 &+ r.1 &+ s.1 &+ t.1 &+ p.0.area()
}
