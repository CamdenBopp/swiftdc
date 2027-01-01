// 1. An inherited stored field read in a subclass method: [x20, #0x10] is Base4.a.
open class Base4 {
    public final var a: Int = 1
    public final var a2: Int = 2
    public init() {}
    open func f() -> Int { a }
}
open class Sub4: Base4 {
    public final var b: Int = 3
    @inline(never) open func readInherited() -> Int { a2 &+ 100 }
    @inline(never) open func readOwn() -> Int { b &+ 100 }
    @inline(never) open func writeInherited(_ v: Int) { a2 = v }
}
// 2. A struct and a class share the simple name Node. The struct is passed by
// address (mutating), and its first word is another class's metatype / object.
public enum NS {
    open class Node {
        public init() {}
        open func alpha() -> Int { 11 }     // slot 0x50
        open func beta() -> Int { 22 }      // slot 0x58
    }
}
open class Other {
    public required init() {}
    open class func make() -> Int { 77 }    // slot 0x58 of Other (0x50 is init)
    open func inst() -> Int { 5 }
}
public final class Wide {
    public var w0 = 0, w1 = 1, w2 = 2, w3 = 3, w4 = 4, w5 = 5, w6 = 6, w7 = 7, w8 = 8, w9 = 9
    public init() {}
}
public struct Node {
    public var kind: Other.Type
    public var p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0
    public init(_ k: Other.Type) { kind = k }
    // true behaviour: calls Other.make through Other's class vtable
    @inline(never) public mutating func go() -> Int { p0 &+= 1; return kind.make() }
}
public struct Item {
    public var box: Wide
    public var p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0
    public init(_ b: Wide) { box = b }
    // true behaviour: returns box.w8 (offset 0x50 of the Wide object) + 1
    @inline(never) public mutating func peek() -> Int { p0 &+= 1; return box.w8 &+ 1 }
}
public enum NS2 {
    open class Item {
        public init() {}
        open func gamma() -> Int { 33 }     // slot 0x50
    }
}
// 3. Metatype receivers.
open class Meta {
    public required init() {}
    open class func one() -> Int { 1 }
    open class func two() -> Int { one() &+ 1 }          // x20 is the metatype
    @inline(never) open func viaType() -> Int { type(of: self).one() }
    @inline(never) open func fresh() -> Meta { type(of: self).init() }
}
// 4. A class nested in a generic type: its metadata holds T before its vtable.
public struct Outer<T> {
    open class Inner {
        public var t: T
        public init(_ t: T) { self.t = t }
        open func first() -> Int { 1 }
        open func second() -> Int { 2 }
        @inline(never) open func callSecond() -> Int { second() }
    }
}
