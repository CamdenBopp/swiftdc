// A noncopyable struct's `deinit` and a class's destroying destructor
// both demangle as a bare `T.deinit`. The class's returns the object in
// x0 for its caller to free (symbol `…Cfd`). The struct's returns nothing
// (symbol `…VfD`), and x0 at its `ret` is whatever its last call left.
// Built at -Onone and -O.

nonisolated(unsafe) public var tally = 0
// Adds one to tally and returns the new value.
@inline(never) public func bump() -> Int { tally &+= 1; return tally }

public struct Small: ~Copyable {
    public var fd: Int
    public init(fd: Int) { self.fd = fd }
    // Calls bump() and discards its result. Returns nothing.
    deinit { _ = bump() }
}

public struct Wide: ~Copyable {
    public var a: Int, b: Int, c: Int, d: Int, e: Int
    public init(_ x: Int) { a = x; b = x &+ 1; c = x &+ 2; d = x &+ 3; e = x &+ 4 }
    // Calls bump() and discards its result. Returns nothing.
    deinit { _ = bump() }
}

public final class Held {
    public var n: Int
    public init(n: Int) { self.n = n }
    // The destroying destructor returns the object.
    deinit { _ = bump() }
}
