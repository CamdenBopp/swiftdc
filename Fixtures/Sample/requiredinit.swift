// Sprint F03-b: the metatype an allocating initializer is entered with.
//
// `C.__allocating_init` holds the class metadata in x20, allocates from it
// and calls the initializing entry with the new object (SILGenConstructor).
// The metadata is the dynamic class: `make(Sub.self)` reaches Base's
// allocating entry through Sub's vtable with Sub's metadata, and the
// object allocated is a Sub. It is never the declaring class by name.

public class Base {
    public var n: Int
    /// n = the argument.
    public required init(_ n: Int) { self.n = n }
    /// A class method: the same metadata in x20. Base's tag is 1.
    public class func tag() -> Int { 1 }
    /// tag() of the dynamic class, plus k.
    public class func tagged(_ k: Int) -> Int { tag() &+ k }
}

public final class Sub: Base {
    public override class func tag() -> Int { 2 }
}

public struct Value {
    public var v: Int
    /// A struct's initializer takes a thin metatype: no register.
    @inline(never) public init(_ v: Int) { self.v = v &+ 3 }
}

/// The dynamic class's tag, plus k.
@inline(never) public func describe(_ t: Base.Type, _ k: Int) -> Int { t.tag() &+ k }

extension Base {
    /// describe(type(of: self), k): the instance's isa, loaded from x20.
    /// In an instance method that word is a load, not the entry's own
    /// metatype, and is not named.
    @inline(never) public func kind(_ k: Int) -> Int { describe(type(of: self), k) }
    /// The same twice: optimized, the isa is kept in a callee-saved
    /// register across the first call and passed again.
    @inline(never) public func kindTwice(_ k: Int) -> Int {
        describe(type(of: self), k) &* describe(type(of: self), k &+ 1)
    }
}

/// t.init(7): the dynamic class's allocating entry, by its vtable slot.
@inline(never) public func make(_ t: Base.Type) -> Base { t.init(7) }
