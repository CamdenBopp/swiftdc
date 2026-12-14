// A closure value's code word points at a partial-apply forwarder, which
// receives the closure's context in x20 and loads the captures from it.
// The context is a heap box: its header is 16 bytes, so the first capture
// is at +0x10 and the second at +0x18.

public final class Meter {
    public var n: Int = 7
    @inline(never) public func add(_ x: Int) -> Int { n &+ x }
}
public enum Refused: Error { case tooLarge }

@inline(never) public func invoke(_ f: (Int) -> Int, _ x: Int) -> Int { f(x) }

/// Two word captures. True behaviour of the closure: x * k - j, k at
/// context+0x10 and j at context+0x18.
@inline(never) public func makeScaled(_ k: Int, _ j: Int) -> (Int) -> Int { { x in x &* k &- j } }

/// A closure of no parameters: the forwarder has only its context.
/// True behaviour: k + 1, k at context+0x10.
@inline(never) public func makeConstant(_ k: Int) -> () -> Int { { k &+ 1 } }

/// One capture and an error result. True behaviour: throws when x > k.
@inline(never) public func makeBounded(_ k: Int) -> (Int) throws -> Int {
    { x in if x > k { throw Refused.tooLarge }; return x }
}

/// A method value: its one capture is the object, and the context is that
/// object itself, not a box. Still a context: no Meter field is named.
@inline(never) public func makeMethod(_ m: Meter) -> (Int) -> Int { m.add }

/// An async forwarder takes an async context too: left as it was.
@inline(never) public func makeAsync(_ k: Int) -> (Int) async -> Int { { x in await Task.yield(); return x &+ k } }

/// A generic forwarder's context also holds metadata: left as it was.
@inline(never) public func makeGeneric<T: BinaryInteger>(_ k: T) -> (T) -> T { { x in x + k } }

/// A forwarder whose formal is a struct passed as its fields keeps that
/// placement, and its context stays unseeded. True behaviour: v.h + k.
public struct Half { public var h: Float16 }
@inline(never) public func makeHalf(_ k: Float16) -> (Half) -> Float16 { { v in v.h + k } }

@inline(never) public func drive(_ x: Int) -> Int {
    makeConstant(x)() &+ invoke(makeScaled(x, 3), x) &+ invoke(makeMethod(Meter()), x) &+ ((try? makeBounded(9)(x)) ?? 0)
        &+ invoke(makeGeneric(x), 4) &+ Int(makeHalf(1.5)(Half(h: 2.5)))
}
