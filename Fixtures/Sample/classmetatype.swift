// A class's `static`/`class` method receives the class's metadata in x20
// and calls another class method through that metadata's vtable slot, so
// a subclass's override is what runs. A struct's metatype is thin: its
// static method receives nothing.

public struct Plain {
    @inline(never) public static func tag(_ x: Int) -> Int { x &+ 1 }
    /// Direct calls: tag(x) + tag(x + 5).
    @inline(never) public static func twice(_ x: Int) -> Int { tag(x) &+ tag(x &+ 5) }
}

public struct Pair { public var a: Int32; public var f: Float }

open class Base {
    public init() {}
    @inline(never) open class func tag(_ x: Int) -> Int { x &+ 2 }
    @inline(never) open class func scale(_ x: Int, _ y: Int) -> Int { x &* 3 &+ y }
    /// self.tag(x) + self.tag(x + 5), through the receiver's vtable.
    /// True behaviour on Derived.self: (x + 3) + (x + 8).
    @inline(never) open class func twice(_ x: Int) -> Int { tag(x) &+ tag(x &+ 5) }
    /// self.scale(x, 7) - self.tag(x).
    @inline(never) open class func mixed(_ x: Int) -> Int { scale(x, 7) &- tag(x) }
    /// A formal passed as a struct's fields has no place in the receiver's
    /// convention: left as it was. True behaviour: Int(p.a) + tag(7).
    @inline(never) open class func weigh(_ p: Pair) -> Int { Int(p.a) &+ tag(7) }
    /// An async class method has an async context as well: left as it was.
    @inline(never) open class func later(_ x: Int) async -> Int { await Task.yield(); return tag(x) }
}

open class Derived: Base {
    @inline(never) open override class func tag(_ x: Int) -> Int { x &+ 3 }
}

/// A generic class's method dispatches the same way: its type arguments
/// are in the metadata it already has, not in another register.
open class Box<T> {
    public init() {}
    @inline(never) open class func tag(_ x: Int) -> Int { x &+ 4 }
    @inline(never) open class func twice(_ x: Int) -> Int { tag(x) &+ tag(x &+ 5) }
}

@inline(never) public func drive(_ x: Int) -> Int {
    Plain.twice(x) &+ Base.twice(x) &+ Derived.twice(x) &+ Derived.mixed(x) &+ Base.weigh(Pair(a: 3, f: 1.5)) &+ Box<Int>.twice(x)
}
