// Destination storage initialized through a proved copy witness (sprint
// #96, O05-a).
//
// Lowering: a generic copy is `initializeWithCopy` from T's value witness
// table: `ldur x8, [T, #-8]; ldr x8, [x8, #0x10]; blr x8` with x0 = the
// destination (uninitialized before, initialized after), x1 = the source
// (valid before and after) and x2 = T. It returns the destination in x0
// (swift/include/swift/ABI/ValueWitness.def, initializeWithCopy).
//
// TRUE behaviour:
//   duplicate(x)        the result buffer (incoming x8) holds a copy of x on
//                       return; x is still valid. Nothing is returned in x0.
//   twice(x)            result.0 and result.1 are both copies of x.
//   localRound(x)       y = copy of x; sink(y); y = x; result = y.
//   callDuplicate(h)    returns h.k, read back from the buffer `duplicate`
//                       filled.
//   callDuplicateInt(n) returns n + 1.
//
// Defect (completeness, a decline): at -Onone `duplicate` renders
//     initializeWithCopy value witness for A(&result, arg0)
//     return ?
// The witness call that receives the result pointer poisons the result
// buffer, so the `ret` that follows knows nothing about it. At -O and -Osize
// the witness is a tail call (`br x3`), there is no `ret`, and the body is
// the witness statement alone: nothing declines there.
//
// Built by build.sh at -Onone.

public final class Ref { public var n = 0; public init() {} }
public struct Holder { public var r: Ref; public var k: Int }

@inline(never)
public func duplicate<T>(_ x: T) -> T { x }

@inline(never)
public func twice<T>(_ x: T) -> (T, T) { (x, x) }

@inline(never)
public func sink<T>(_ x: T) {}

// The copy lands in a local buffer that is then read by a second call.
@inline(never)
public func localRound<T>(_ x: T) -> T {
    var y = x
    sink(y)
    y = x
    return y
}

// A concrete caller: the destination is a frame slot the caller reads back.
@inline(never)
public func callDuplicate(_ h: Holder) -> Int {
    let d = duplicate(h)
    return d.k
}

@inline(never)
public func callDuplicateInt(_ n: Int) -> Int {
    duplicate(n) &+ 1
}

// CONTROL: the copy fills one field of the result, not the whole of it.
// TRUE: result.v is a copy of x and result.n is 7.
public struct Box<T> { public var v: T; public var n: Int }
@inline(never)
public func box<T>(_ x: T) -> Box<T> { Box(v: x, n: 7) }

// CONTROL: the copy fills the whole result buffer, through the witness of
// T, and the result is a One<T>. TRUE: result.v is a copy of x. The
// witness is for another type than the result, so its extent is unproven.
public struct One<T> { public var v: T }
@inline(never)
public func one<T>(_ x: T) -> One<T> { One(v: x) }
