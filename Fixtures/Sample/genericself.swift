// The metadata a method of a generic struct receives for its own type. A
// struct that stores a value of its type parameter is address-only, so
// `self` arrives by address in x20, and IRGen passes the struct's
// metadata right after the formals as the source of its parameters
// (GenProto.cpp, the GenericLValueMetadata source of an indirect self).
// `T`'s metadata is then read out of it, two words in.
// Built at -Onone, -O and -Osize.

@inline(never) public func note(_ n: Int) { print(n) }

public struct Holder<T> {
    public var t: T
    public init(_ t: T) { self.t = t }
    // x0 = &x, x1 = Self, x20 = self. Assigns x over self.t.
    @inline(never) public mutating func replace(_ x: T) { note(1); t = x }
    // x8 = &result, x0 = Self. Copies self.t out.
    @inline(never) public func peek() -> T { note(2); return t }
    // x0 = k, x1 = Self. Returns k + 1.
    @inline(never) public mutating func bump(_ k: Int) -> Int { note(3); return k &+ 1 }
    // x0 = k, x1 = &x, x2 = Self.
    @inline(never) public mutating func bumpStore(_ k: Int, _ x: T) -> Int { note(k); t = x; return k &+ 2 }
    // A float formal takes no general register: x0 = &x, x1 = Self.
    @inline(never) public mutating func scaled(_ f: Double, _ x: T) -> Double { note(4); t = x; return f * 2 }
    // A generic signature of its own, and a throwing method. Declined.
    @inline(never) public mutating func mapped<U>(_ u: U) -> Int { note(5); return MemoryLayout<U>.size &+ MemoryLayout<T>.size }
    @inline(never) public mutating func tryReplace(_ x: T) throws { note(6); t = x }
}

// An extension with no requirement of its own is the struct's own
// context: x8 = &result, x0 = Self.
extension Holder {
    @inline(never) public func viaExtension() -> T { note(7); return t }
}

// A constrained extension has a generic signature of its own, and its
// witness table follows the metadata: x0 = &x, x1 = Self, x2 = A's
// Equatable table (sprint #130).
extension Holder where T: Equatable {
    @inline(never) public func same(_ x: T) -> Bool { note(14); return t == x }
}

// Two parameters: A's metadata two words in, B's three. second() copies
// self.b out through B's value witnesses.
public struct Pair<T, U> {
    public var a: T
    public var b: U
    @inline(never) public func first() -> T { note(8); return a }
    @inline(never) public func second() -> U { note(9); return b }
}

// Stores no value of its parameter: loadable, and self is not an address.
// Declined.
public struct Tagged<T> {
    public var n: Int
    @inline(never) public func size() -> Int { note(10); return n &+ MemoryLayout<T>.size }
}

// A requirement on the parameter: a class bound makes the stored value a
// reference, and a conformance adds a witness table to the metadata.
// Declined.
public struct Bound<T: AnyObject> {
    public var t: T
    @inline(never) public mutating func replace(_ x: T) { note(11); t = x }
}
public struct Keyed<T: Hashable> {
    public var t: T
    @inline(never) public func hash() -> Int { note(12); return t.hashValue }
}

// Two structs with one simple name and different parameters. The index
// is keyed by simple name, so neither is read. Declined.
public enum Left {
    public struct Slot<T> {
        public var t: T
        @inline(never) public func get() -> T { note(15); return t }
    }
}
public enum Right {
    public struct Slot<T, U> {
        public var a: T
        public var b: U
        @inline(never) public func get() -> U { note(16); return b }
    }
}

// A class's method reads its parameters from its isa, as before.
public final class Cell<T> {
    public var t: T
    public init(_ t: T) { self.t = t }
    @inline(never) public func get() -> T { note(13); return t }
}
