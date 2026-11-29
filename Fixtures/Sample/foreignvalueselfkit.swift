// The types foreignvalueself.swift calls from another module, so each call
// is an import with no body to summarize. Built without library evolution:
// Reading is one loadable word, so a non-mutating member takes `self` as that
// word after its formals and leaves x20 alone, and only the mutating one
// takes `self` by address in x20. The import's name is the same either way.
public struct Reading {
    public var n: Int
    public init(n: Int) { self.n = n }
    @inline(never) public static func make(_ n: Int) -> Reading { Reading(n: n &+ 1) }
    @inline(never) public func scaled(_ k: Int) -> Int { n &* k }
    public var doubled: Int { @inline(never) get { n &* 2 } }
    @inline(never) public mutating func bump(_ k: Int) { n &+= k }
}

// A class instance member takes `self`, its reference, in x20.
public final class Gauge {
    public var n: Int
    public init(n: Int) { self.n = n }
    @inline(never) public func scaled(_ k: Int) -> Int { n &* k }
}

// Five words: returned through a result address and, by the same rule,
// passed as `self` by address in x20, mutating or not.
public struct Wide {
    public var a: Int, b: Int, c: Int, d: Int, e: Int
    @inline(never) public static func make(_ n: Int) -> Wide { Wide(a: n, b: n &+ 1, c: n &+ 2, d: n &+ 3, e: n &+ 4) }
    @inline(never) public func total() -> Int { a &+ b &+ c &+ d &+ e }
}

@inline(never) public func kitNote() { kitNotes &+= 1 }
public var kitNotes = 0
