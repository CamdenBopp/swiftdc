// Probe 8: symbols inside a freestanding macro expansion (#Predicate), a
// lifetime-dependent ~Escapable result, and a generic typed throw. My own reduction.
import Foundation

@inline(never) public func note(_ x: Int) { print(x) }

// ASTMangler: a closure inside a freestanding macro expansion is mangled in
// the expansion's discriminator context (fMf_).
@inline(never) public func bigOnes(_ limit: Int) -> Predicate<Int> {
    #Predicate<Int> { $0 > limit }
}
@inline(never) public func run(_ xs: [Int]) -> Int {
    let mapped = xs.map { v in stringify2(v) }
    return mapped.count
}
@inline(never) public func stringify2(_ v: Int) -> Int { v &+ 1 }

public struct View2: ~Escapable {
    let base: UnsafePointer<Int>
    let n: Int
    @_lifetime(borrow p)
    @inline(never) public init(_ p: UnsafePointer<Int>, _ n: Int) { self.base = p; self.n = n }
    @inline(never) public func first() -> Int { n > 0 ? base.pointee : 0 }
}
@_lifetime(copy v)
@inline(never) public func narrowed(_ v: View2, _ k: Int) -> View2 {
    var c = v; _ = k; return c
}
@inline(never) public func useView(_ p: UnsafePointer<Int>) -> Int {
    let v = View2(p, 3)
    return narrowed(v, 1).first()
}
