// The other image for awaitedgetter.swift: async accessors, whose names
// carry no `async` (`AwaitedGetterProvider.Table.subscript.getter :
// (Swift.Int) -> Swift.Int`). Built with NonisolatedNonsendingByDefault, so
// each takes its caller's isolation in x0 and x1 ahead of its formals, and
// the receiver in x20.
@inline(never) public func note(_ i: Int) { print(i) }
public final class Table {
    public var base: Int
    public init(base: Int) { self.base = base }
    // x0, x1 = the isolation, x2 = i. Returns base + i.
    public subscript(i: Int) -> Int { get async { note(i); return base &+ i } }
    // x0, x1 = the isolation, no formal. Returns base.
    public var first: Int { get async { note(0); return base } }
    // x0, x1 = the isolation, x2 = i. Returns base + i.
    public func at(_ i: Int) async -> Int { note(i); return base &+ i }
}

// A value type's getter takes self's words after the isolation:
// x0, x1 = the isolation, x2 = a, x3 = b. Returns a + b.
public struct Pair {
    public var a: Int, b: Int
    public init(a: Int, b: Int) { self.a = a; self.b = b }
    public var total: Int { get async { note(a); return a &+ b } }
}
