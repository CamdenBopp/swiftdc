// An outlined copy helper rendered as the assignment it performs.
// IRGen's `outlined init with copy of T` (swift/lib/IRGen/Outlining.cpp)
// takes (source, destination[, metadata…]) and returns the destination.
// The render names it only between a field of self and the result, both
// of the helper's own type.
public protocol P { func id() -> Int }
public struct W2 { public var e: any P; public var k: Int }

public final class Box {
    public var e: any P
    public var w: W2
    public init(e: any P, w: W2) { self.e = e; self.w = w }
    // -Onone: `outlined init with copy of P(&self.e, &result)`.
    // TRUE: result = self.e
    @inline(never) public func getE() -> any P { e }
    // Controls. `&self.w` is also the address of w.e, its first member:
    // the helper for P copies only that member. TRUE: result = self.w.e,
    // never result = self.w.
    @inline(never) public func firstE() -> any P { w.e }
    // The field is the helper's type (P), the result is not (W2).
    // TRUE: result.e = self.e, result.k = 2.
    @inline(never) public func rebuilt() -> W2 { W2(e: e, k: 2) }
}
