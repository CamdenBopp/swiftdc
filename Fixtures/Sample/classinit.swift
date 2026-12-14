// Sprint F03-a: a class's initializing entry point, `C.init`, beside its
// allocating one, `C.__allocating_init`.
//
// The allocating entry takes the metatype in x20, allocates, and calls the
// initializing entry with the new object in x20 (SILGenConstructor). The
// initializing entry stores through x20 and returns it in x0. A struct's
// initializer has no object: it returns its value in registers.
//
// `Outer.Inner.init` is an initializer of Inner, not a member of Outer:
// its stores are Inner's a and b, never Outer's first and second.

public class Plain {
    public var n: Int
    public var m: Int
    /// n = the argument, m = three times it.
    @inline(never) public init(_ n: Int) { self.n = n; self.m = n &* 3 }
}

public final class Pair {
    public var sum: Int
    /// sum = n + k.
    @inline(never) public init(_ n: Int, _ k: Int) { self.sum = n &+ k }
    /// nil when n is negative; else sum = n.
    @inline(never) public init?(positive n: Int) { if n < 0 { return nil }; self.sum = n }
}

public final class Outer {
    public var first: Int = 1
    public var second: Int = 2
    public final class Inner {
        public var a: Int
        public var b: Int
        /// a = n, b = five times n.
        @inline(never) public init(_ n: Int) { a = n; b = n &* 5 }
    }
    public struct Value {
        public var v: Int
        /// v = n + 2, returned in x0.
        @inline(never) public init(_ n: Int) { v = n &+ 2 }
    }
}

public final class Other {
    /// A second `Inner`: the simple name alone picks neither layout.
    public final class Inner {
        public var x: Int
        public var y: Int
        /// x = n + 7, y = n.
        @inline(never) public init(_ n: Int) { x = n &+ 7; y = n }
    }
}

public struct Lone {
    public var n: Int
    /// n = the argument + 1, returned in x0.
    @inline(never) public init(_ n: Int) { self.n = n &+ 1 }
}
