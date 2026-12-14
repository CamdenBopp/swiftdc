// A call through a vtable slot of a class parameter whose class has no
// stored property: `ldr x8, [x0]; ldr x8, [x8, #slot]; blr x8` with self in
// x20. True behaviour: callEmpty calls the method Empty's vtable holds at
// that slot, `Empty.work`, or an override of it. The class has no field
// map, and a parameter's class was kept only with one, so the call read
// `indirect_call(?)`; `callStored`, the same shape over a class with a
// stored property, was named.
open class Empty {
    public init() {}
    open func work(_ x: Int) -> Int { x &+ 1 }
    open func other(_ x: Int) -> Int { x &* 3 }
}
open class Stored {
    public var k = 3
    public init() {}
    open func work(_ x: Int) -> Int { x &+ k }
}
@inline(never) public func callEmpty(_ b: Empty, _ x: Int) -> Int { b.work(x) }
@inline(never) public func callOther(_ b: Empty, _ x: Int) -> Int { b.other(x) }
@inline(never) public func callStored(_ b: Stored, _ x: Int) -> Int { b.work(x) }
