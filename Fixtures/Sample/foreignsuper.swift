import Foundation

// Classes whose superclass is a resilient Swift class of another image
// (Foundation.JSONEncoder), beside one with no superclass.
//
// Lowering, unstripped: under a resilient superclass the instance size is
// not a constant, so the allocating initializer reads it from the class's
// own metadata: `mov x0, x20; ldr w1, [x20, #0x30]; ldrh w2, [x20, #0x34];
// bl swift_allocObject`. x20 is the metatype; +0x30 is the 32-bit
// InstanceSize and +0x34 the 16-bit InstanceAlignMask of the class
// metadata header, and no vtable slot is read. A generic class's
// deallocating deinit reads the same two words through the object's isa:
// `ldr x8, [x0]; ldr w1, [x8, #0x30]; ldrh w2, [x8, #0x34]; b
// swift_deallocClassInstance`. The descriptor's vtable offset of such a
// class counts from the start of its own members, which the runtime places
// after the superclass's: it is not a metadata offset.
//
// Lowering, after `strip -x`: the classes are internal, so their entries
// are named from metadata. `Enc.init` and `Enc.encode` override methods
// whose descriptors are in Foundation, so nothing in this image says which
// kind either is: `ForeignSuper.Enc.override`, twice. The allocating
// initializer is entered with the metatype in x20 and the `encode`
// override with the instance.

// True behaviour: __allocating_init allocates InstanceSize bytes of Enc's
// metadata and calls Enc.init; caller returns tag + other + (tag + other).
class Enc: JSONEncoder {
    var tag: Int = 7
    var other: Int = 9
    override init() { super.init() }
    // True behaviour: adds one to tag, then calls JSONEncoder.encode.
    override func encode<T: Encodable>(_ value: T) throws -> Data {
        tag &+= 1
        return try super.encode(value)
    }
    func own0() -> Int { tag }
    func own1() -> Int { other }
    func own2() -> Int { tag &+ other }
    @inline(never) func caller() -> Int { own0() &+ own1() &+ own2() }
}

// True behaviour: __deallocating_deinit destroys u and frees InstanceSize
// bytes, both read from the object's own metadata.
class GEnc<U>: JSONEncoder {
    var u: U
    init(_ u: U) { self.u = u; super.init() }
    func mine() -> U { u }
    func second() -> U { u }
    @inline(never) func callMine() -> U { mine() }
}

// The control: no superclass, so its vtable offset is a metadata offset
// and `callTwo` dispatches through slot `two` of its own vtable.
class Plain {
    var a: Int = 1
    init() {}
    func one() -> Int { a }
    func two() -> Int { a &+ 2 }
    @inline(never) func callTwo() -> Int { two() }
}

@inline(never) public func use(_ k: Int) -> Int {
    let e = Enc()
    let g = GEnc(k)
    let size = (try? e.encode(k))?.count ?? 0
    return e.caller() &+ g.callMine() &+ Plain().callTwo() &+ size
}
