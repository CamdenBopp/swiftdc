// `Unmanaged<T>` is one frozen `unowned(unsafe)` reference: one general
// register, and no retain or release of its own. It was listed with the
// buffer pointers as a value of two words, which placed nothing after it.

public final class Box { public var n = 3 }

/// u is x0 and k x1. True result: k + 9.
@inline(never) public func after(_ u: Unmanaged<Box>, _ k: Int) -> Int { k &+ 9 }
/// k is x0, u x1 and j x2. True result: k * 3 - j.
@inline(never) public func between(_ k: Int, _ u: Unmanaged<Box>, _ j: Int) -> Int { k &* 3 &- j }
/// The same word out again, with no ownership taken: returns u's pointer.
@inline(never) public func opaque(_ u: Unmanaged<Box>) -> UnsafeMutableRawPointer { u.toOpaque() }
/// And in: returns b's reference as an Unmanaged, unretained.
@inline(never) public func pass(_ b: Box) -> Unmanaged<Box> { Unmanaged.passUnretained(b) }
/// An optional one may use an extra inhabitant this does not prove: what
/// follows it stays unplaced. True result: k + 11.
@inline(never) public func afterOptional(_ u: Unmanaged<Box>?, _ k: Int) -> Int { k &+ 11 }

@inline(never) public func drive(_ k: Int) -> Int {
    let b = Box()
    let u = pass(b)
    return after(u, k) &+ between(k, u, 2) &+ Int(bitPattern: opaque(u)) &+ afterOptional(u, k) &+ b.n
}
