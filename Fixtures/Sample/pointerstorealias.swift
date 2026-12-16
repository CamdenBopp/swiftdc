// A value read from a field before a store through another pointer is
// the value before the store. The pointer may point at the field, so the
// compiler reloads the field afterwards (`ldr x8, [x20, #0x10]; str x9,
// [x0]; ldr x9, [x20, #0x10]`), and the two loads are different values.
//
//   throughPointer  returns (a after the store) + 3 * (a before it).
//                   With p == &box.a that is 5 + 3 * old.
//   throughOther    the same through another Box, which may be self.
//   argumentThrough the same for a field of an argument object.
//   noStore         no store between the loads: one value, a * 4.
//   Cell.throughPointer  a struct mutated in place: self is an address
//                   in x20, and p may point into it.
//   throughReturned the same through a pointer a call returned, which
//                   may be &self.a. The field is read after the call, so
//                   only the store stands between the two loads.
public final class Box {
    public var a: Int
    public var b: Int
    public init(a: Int, b: Int) { self.a = a; self.b = b }

    @inline(never)
    public func throughPointer(_ p: UnsafeMutablePointer<Int>) -> Int {
        let old = a
        p.pointee = 5
        return a &+ old &* 3
    }

    @inline(never)
    public func throughOther(_ other: Box) -> Int {
        let old = a
        other.a = 7
        return a &+ old &* 3
    }

    @inline(never)
    public func throughReturned() -> Int {
        let p = somePointer()
        let old = a
        p.pointee = 5
        return a &+ old &* 3
    }

    @inline(never)
    public func noStore() -> Int {
        let old = a
        return a &+ old &* 3
    }
}

@inline(never)
public func argumentThrough(_ box: Box, _ p: UnsafeMutablePointer<Int>) -> Int {
    let old = box.a
    p.pointee = 5
    return box.a &+ old &* 3
}

public struct Cell {
    public var a: Int
    public var b: Int
    public var c: Int
    public var d: Int
    public var e: Int

    @inline(never)
    public mutating func throughPointer(_ p: UnsafeMutablePointer<Int>) -> Int {
        let old = a
        p.pointee = 5
        b = 1
        return a &+ old &* 3
    }
}

public var slot = 0

@_optimize(none)
public func somePointer() -> UnsafeMutablePointer<Int> {
    withUnsafeMutablePointer(to: &slot) { $0 }
}
