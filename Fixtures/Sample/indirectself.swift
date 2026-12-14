// A struct of five words is passed by address in x20 whether its method
// reads it or changes it. The address alone does not say which: a
// borrowing or nonmutating method only loads through it, and a mutating
// one also stores.

public struct Five {
    public var a: Int; public var b: Int; public var c: Int; public var d: Int; public var e: Int

    /// Reads every field and changes none.
    /// True result: a + 2b + 3c + 5d + 7e.
    @inline(never) public borrowing func sum() -> Int { a &+ b &* 2 &+ c &* 3 &+ d &* 5 &+ e &* 7 }
    /// Nonmutating, with a formal. True result: a + e + k.
    @inline(never) public func plain(_ k: Int) -> Int { a &+ e &+ k }
    /// Changes c and nothing else.
    @inline(never) public mutating func bump() { c &+= 1 }
    /// Stores k into e and returns what e held before: the value read
    /// before the store is not the field after it.
    @inline(never) public mutating func swap(_ k: Int) -> Int { let old = e; e = k; return old }
}

@inline(never) public func drive(_ k: Int) -> Int {
    var f = Five(a: 1, b: 2, c: 3, d: 4, e: 5)
    f.bump()
    return f.sum() &+ f.plain(k) &+ f.swap(k)
}
