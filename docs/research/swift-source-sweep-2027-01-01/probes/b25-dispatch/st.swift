// Probe 8: metatype receivers, marker-protocol compositions, an exact-class test.
public class Big {
    public final var f0 = 0, f1 = 0, f2 = 0, f3 = 0, f4 = 0, f5 = 0, f6 = 0, f7 = 0
    public final var f8 = 0, f9 = 0, f10 = 0, f11 = 0, f12 = 0, f13 = 0, f14 = 0, f15 = 0
    public init() {}
    public class func k0(_ x: Int) -> Int { return x &+ 1 }
    public class func k1(_ x: Int) -> Int { return x &+ 2 }
    public class func k2(_ x: Int) -> Int { return x &+ 3 }
    // In a class method x20 is the metadata: [x20 + slot] is a vtable word, not a stored property,
    // although f9...f11 live at the same byte offsets of an instance.
    @inline(never) public class func viaSelfType(_ x: Int) -> Int { return k1(x) &+ k2(x) }
    public func i0(_ x: Int) -> Int { return x &+ 4 }
    // exact-class test then a direct call: the shape speculative devirtualization left in older binaries
    @inline(never) public func exact(_ x: Int) -> Int {
        if type(of: self) == Big.self { return x &+ 4 }
        return i0(x)
    }
}
public final class Small: Big { public override func i0(_ x: Int) -> Int { return x &+ 40 } }
@inline(never) public func exactParam(_ b: Big, _ x: Int) -> Int {
    if type(of: b) == Small.self { return x &+ 40 }
    return b.i0(x)
}
public protocol P { func one(_ x: Int) -> Int; func two(_ x: Int) -> Int; static func make() -> Int }
public protocol Q { func three(_ x: Int) -> Int }
// Sendable is a marker protocol: no witness table. Tables: P only / P then Q.
@inline(never) public func anySendable(_ p: any P & Sendable, _ x: Int) -> Int { return p.two(x) }
@inline(never) public func anySendable2(_ p: any Sendable & Q & P, _ x: Int) -> Int { return p.three(x) &+ p.one(x) }
@inline(never) public func genSendable<T: P & Sendable>(_ t: T, _ x: Int) -> Int { return t.two(x) }
@inline(never) public func genSendable2<T: Sendable & Q & P>(_ t: T, _ x: Int) -> Int { return t.three(x) &+ t.one(x) }
// existential metatype: x0 metadata, x1 table
@inline(never) public func anyMeta(_ t: any P.Type) -> Int { return t.make() }
// superclass-constrained generic: a vtable call on T's object through Big's slots
@inline(never) public func genClass<T: Big>(_ t: T, _ x: Int) -> Int { return t.i0(x) }
@inline(never) public func genClassP<T: Big & P>(_ t: T, _ x: Int) -> Int { return t.i0(x) &+ t.one(x) }
