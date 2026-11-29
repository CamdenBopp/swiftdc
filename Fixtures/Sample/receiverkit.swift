// Value and reference types whose members take `self` every way the
// convention has, for receivernative.c to run and receiveruse.swift to
// call. Built twice: as ReceiverKit, and with library evolution as
// ReceiverKitResilient, where every struct and enum not marked @frozen is
// passed by address whatever its size.
//
// Each `sum(k)` returns the sum of the value's integer fields plus k, so
// the oracle can tell a call that saw the value from one that did not.

public final class Counter {
    public var n: Int
    public init(n: Int) { self.n = n }
    @inline(never) public func sum(_ k: Int) -> Int { n &+ k }
}

public struct One {
    public var a: Int
    public init(a: Int) { self.a = a }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ k }
    public var twice: Int { @inline(never) get { a &* 2 } }
    @inline(never) public mutating func bump(_ k: Int) -> Int { a &+= k; return a }
    @inline(never) public static func fixed(_ k: Int) -> Int { k &+ 100 }
}

@frozen public struct FrozenOne {
    public var a: Int
    public init(a: Int) { self.a = a }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ k }
}

public struct Two {
    public var a: Int, b: Int
    public init(a: Int, b: Int) { self.a = a; self.b = b }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ b &+ k }
}

public struct Four {
    public var a: Int, b: Int, c: Int, d: Int
    public init(a: Int, b: Int, c: Int, d: Int) { self.a = a; self.b = b; self.c = c; self.d = d }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ b &+ c &+ d &+ k }
}

public struct Five {
    public var a: Int, b: Int, c: Int, d: Int, e: Int
    public init(a: Int, b: Int, c: Int, d: Int, e: Int) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ b &+ c &+ d &+ e &+ k }
    @inline(never) public static func fixed(_ k: Int) -> Int { k &+ 500 }
}

// One word, and that word is a reference.
public struct Holder {
    public var counter: Counter
    public init(counter: Counter) { self.counter = counter }
    @inline(never) public func sum(_ k: Int) -> Int { counter.n &+ k }
}

// Address-only: an `Any` has no fixed way to be copied.
public struct Opaque {
    public var a: Int
    public var any: Any
    public init(a: Int) { self.a = a; self.any = a }
    @inline(never) public func sum(_ k: Int) -> Int { a &+ k }
}

public struct Empty {
    public init() {}
    @inline(never) public func sum(_ k: Int) -> Int { k &+ 7 }
}

public enum Flag {
    case off, on
    @inline(never) public func sum(_ k: Int) -> Int { (self == .on ? 1 : 0) &+ k }
}

// What the oracle cannot build from words, it asks for.
@inline(never) public func makeCounter(_ n: Int) -> Counter { Counter(n: n) }
@inline(never) public func makeOpaque(_ a: Int) -> Opaque { Opaque(a: a) }
