// A nonmutating method of a no-payload enum takes its formals first and
// then `self`, the tag, in the next integer register. A mutating one
// takes the value's address in x20.
public enum Mode {
    case one, two, three

    // Self is the tag in w0. 1 for .one, else 2.
    public var weight: Int { self == .one ? 1 : 2 }

    // a is x0 and self's tag w1 (`tst w1, #0xff` at -O).
    // a * 5 for .one, else a + 9.
    @inline(never) public func scale(_ a: Int) -> Int { self == .one ? a &* 5 : a &+ 9 }

    // a is x0, b x1 and self w2. a - b for .three, else a + b.
    @inline(never) public func mix(_ a: Int, _ b: Int) -> Int { self == .three ? a &- b : a &+ b }

    // d is d0 and self w0, each first in its own bank.
    // 3 for .two when d is negative, else 4.
    @inline(never) public func sign(_ d: Double) -> Int { self == .two && d < 0 ? 3 : 4 }

    // The result is a tag too: .two after .one, else .three.
    @inline(never) public func next() -> Mode { self == .one ? .two : .three }

    // Mutating: self is behind x20, and w1 is dead.
    // .two when a is positive, else .three.
    @inline(never) public mutating func advance(_ a: Int) { self = a > 0 ? .two : .three }

    // Self is never read, so no register is proven to hold it.
    // Returns a + 21.
    @inline(never) public func ignore(_ a: Int) -> Int { a &+ 21 }

    // A setter takes its new value first, x0, and an async method is not
    // laid out here: neither is seeded as a method is.
    public var level: Int {
        get { self == .three ? 3 : 0 }
        nonmutating set { levelSink = newValue }
    }
    @inline(never) public func later(_ a: Int) async -> Int { self == .one ? a : a &+ 1 }

    // A String is two registers, not one scalar: the entry is declined
    // here and keeps what the ordinary layout gives it.
    @inline(never) public func named(_ s: String, _ a: Int) -> Int { self == .one ? a : a &+ s.utf8.count }
}

// One case: zero-sized, no register. k is x0 alone. Returns k + 31.
public enum Solo {
    case only
    @inline(never) public func bump(_ k: Int) -> Int { k &+ 31 }
}

nonisolated(unsafe) public var levelSink = 0
