// A struct and a class that share a simple name: `Node` beside `NS.Node`,
// `Item` beside `NS2.Item`. The struct is held by address in x20 (a
// mutating method, or a borrow of a struct too large for registers), and
// its first word is a stored field: a class's metatype in Node, a class
// reference in Item. A struct has no isa and no vtable.
//
// Lowering of `Node.go` (-O): `ldp x8, x9, [x20]` loads the fields kind
// and p0; `ldr x9, [x8, #0x58]; mov x20, x8; blr x9` calls slot 0x58 of
// the metadata in `kind`, which is Other's: `Other.make`. Slot 0x58 of
// NS.Node's vtable is `NS.Node.alpha`, a method this code never reaches.
//
// Lowering of `Item.peek` (-O): `ldp x19, x8, [x20]` loads box and p0;
// `ldr x8, [x19, #0x50]; add x0, x8, #1` reads the stored Int at +0x50 of
// the Wide object. Slot 0x50 of NS2.Item's vtable is its allocating
// initializer.
//
// `Pair` is small enough to arrive in registers: box in x0, n in x1, and
// x20 is not used. `Pair.read` loads `[x0, #0x50]`, the same stored Int
// of the Wide object in its first field, beside the class `NS3.Pair`.

public enum NS {
    open class Node {
        public init() {}                    // slot 0x50
        open func alpha() -> Int { 11 }     // slot 0x58
        open func beta() -> Int { 22 }      // slot 0x60
        // The control: a dispatch through a class instance's own isa.
        // True behaviour: calls NS.Node.beta through self's vtable.
        @inline(never) open func callBeta() -> Int { beta() }
    }
}
extension NS.Node {
    // A class instance member that is no vtable slot. True behaviour:
    // calls NS.Node.beta through self's vtable, as callBeta does.
    @inline(never) public final func viaFinal() -> Int { beta() }
}
open class Other {
    public required init() {}               // slot 0x50
    open class func make() -> Int { 77 }    // slot 0x58
}
public final class Wide {
    public var w0 = 0, w1 = 1, w2 = 2, w3 = 3, w4 = 4, w5 = 5, w6 = 6, w7 = 7, w8 = 8, w9 = 9
    public init() {}
}
public struct Node {
    public var kind: Other.Type
    public var p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0
    public init(_ k: Other.Type) { kind = k }
    // True behaviour: adds one to p0, then calls Other.make (or an
    // override) through the vtable of the metatype in `kind`.
    @inline(never) public mutating func go() -> Int { p0 &+= 1; return kind.make() }
    // True behaviour: the same call from a borrowed self, with no store.
    @inline(never) public func look() -> Int { kind.make() &+ p1 }
}
public struct Item {
    public var box: Wide
    public var p0 = 0, p1 = 0, p2 = 0, p3 = 0, p4 = 0
    public init(_ b: Wide) { box = b }
    // True behaviour: adds one to p0 and returns box.w8 + 1, a stored Int
    // at +0x50 of the Wide object.
    @inline(never) public mutating func peek() -> Int { p0 &+= 1; return box.w8 &+ 1 }
}
public enum NS2 {
    open class Item {
        public init() {}                    // slot 0x50
        open func gamma() -> Int { 33 }     // slot 0x58
    }
}
public struct Pair {
    public var box: Wide
    public var n = 0
    public init(_ b: Wide) { box = b }
    // True behaviour: returns box.w8 + n, with self in x0 and x1.
    @inline(never) public func read() -> Int { box.w8 &+ n }
}
public enum NS3 {
    open class Pair {
        public init() {}                    // slot 0x50
        open func delta() -> Int { 44 }     // slot 0x58
    }
}
