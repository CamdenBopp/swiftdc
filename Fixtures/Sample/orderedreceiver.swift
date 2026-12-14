// A struct receiver passed directly, by the registers its scalars lower to.
// Swift's convention explodes the struct into its scalar fields, merges
// integer neighbours that share an 8-byte chunk into one register, and
// gives every float its own; `self` follows the formal parameters, each
// bank counting on its own.
//
// Every field holds a distinct sentinel in `drive`, so a swapped or merged
// register reads a different number.

/// i16, half, i16: the float keeps the two integers of one chunk apart.
/// `sum(x)` takes x in x0, a in w1, b in h0 and c in w2.
/// True behaviour: sum(x) == Int(a) + Int(c) + x.
public struct Split {
    public var a: Int16
    public var b: Float16
    public var c: Int16

    @inline(never) public func sum(_ x: Int) -> Int { Int(a) &+ Int(c) &+ x }
    /// b + Float16(x): b is h0, and x is still x0.
    @inline(never) public func scaled(_ x: Int) -> Float16 { b + Float16(x) }
    /// A float formal moves only the float bank: x in x0, y in d0, a in w1,
    /// b in h1, c in w2. True behaviour: Int(c) - Int(a) + x.
    @inline(never) public func after(_ x: Int, _ y: Double) -> Int { Int(c) &- Int(a) &+ x }
    /// A mutating receiver is its address in x20, not these registers.
    @inline(never) public mutating func bump(_ x: Int) { a = Int16(truncatingIfNeeded: x); c &+= 1 }
    /// The same without a load through x20 to show it: the address is only
    /// passed on, and w1, h0 and w2 are never read.
    @inline(never) public mutating func relay(_ x: Int) { poke(&self, x) }
}

@inline(never) public func poke(_ split: inout Split, _ x: Int) { split.c = Int16(truncatingIfNeeded: x) }

/// A generic struct's method takes the type's metadata as well.
public struct Box<T> {
    public var n: Int16
    public var h: Float16
    public var m: Int16
    /// Not Split.sum's body, or the linker folds the two into one.
    @inline(never) public func sum(_ x: Int) -> Int { Int(n) &+ Int(m) &+ x &+ 77 }
}

/// A class instance is one reference, whatever its fields.
public final class Held {
    public var n: Int16 = 1
    public var h: Float16 = 2
    public var m: Int16 = 3
    @inline(never) public func sum(_ x: Int) -> Int { Int(n) &+ Int(m) &+ x }
}

/// i32, half: a and c share one register, which is neither field.
/// True behaviour: sum(x) == Int(a) + Int(c) + x.
public struct Merged {
    public var a: Int16
    public var c: Int16
    public var b: Float16

    @inline(never) public func sum(_ x: Int) -> Int { Int(a) &+ Int(c) &+ x }
    /// b is still h0.
    @inline(never) public func scaled(_ x: Int) -> Float16 { b + Float16(x) }
}

/// i32, half, i64: the merged register names no field and still takes its
/// place, so d is the third integer register after x, not the second.
/// True behaviour: last(x) == d + x.
public struct Tail {
    public var a: Int16
    public var c: Int16
    public var b: Float16
    public var d: Int

    @inline(never) public func last(_ x: Int) -> Int { d &+ x }
}

/// The first register is a nested struct's scalar, not a scalar field.
public struct Inner { public var v: Int16 }
public struct Nested {
    public var inner: Inner
    public var b: Float16
    public var c: Int16

    @inline(never) public func sum(_ x: Int) -> Int { Int(inner.v) &+ Int(c) &+ x }
}

/// Five registers: the value is passed by address.
public struct Five {
    public var a: Int16
    public var b: Float16
    public var c: Int16
    public var d: Float16
    public var e: Int16

    @inline(never) public func sum(_ x: Int) -> Int { Int(a) &+ Int(c) &+ Int(e) &+ x }
}

/// A class reference between two scalars is one register of its own:
/// `held(x)` takes x in x0, p in x1, r in x2 and f in w3, and returns r.
public struct Linked {
    public var p: Int
    public var r: Held
    public var f: Bool
    @inline(never) public func held(_ x: Int) -> Held { r.n = Int16(truncatingIfNeeded: x); return r }
    /// True behaviour: f ? p : x.
    @inline(never) public func pick(_ x: Int) -> Int { f ? p : x }
}

@inline(never) public func drive(_ x: Int) -> Int {
    var split = Split(a: 0x111, b: 2.5, c: 0x333)
    split.bump(x)
    split.relay(x)
    return split.sum(x) &+ split.after(x, 1.5) &+ Int(split.scaled(x))
        &+ Merged(a: 0x444, c: 0x555, b: 3.5).sum(x)
        &+ Box<Int>(n: 5, h: 6, m: 7).sum(x) &+ Held().sum(x)
        &+ Linked(p: 9, r: Held(), f: x > 3).pick(x) &+ Linked(p: 9, r: Held(), f: true).held(x).sum(x)
        &+ Tail(a: 0x888, c: 0x999, b: 7.5, d: 0xaaa).last(x)
        &+ Nested(inner: Inner(v: 0x666), b: 4.5, c: 0x777).sum(x)
        &+ Five(a: 0x11, b: 5.5, c: 0x22, d: 6.5, e: 0x33).sum(x)
}
