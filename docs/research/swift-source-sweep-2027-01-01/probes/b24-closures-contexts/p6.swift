// Probe 6: direct calls to local functions and closures that take captures
// as trailing arguments, closures in methods, throwing method references.
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }
@inline(never) public func sinkNE(_ f: (Int) -> Int) -> Int { f(7) }
public struct E: Error {}

// a local function called directly: x0 = formal, x1 = k, x2 = j (captures)
public func direct(_ k: Int, _ j: Int) -> Int {
    @inline(never) func inner(_ x: Int) -> Int { consume(consume(x, k), j) }
    return inner(3) &+ inner(4)
}
// no formal, one capture
public func directNoFormal(_ k: Int) -> Int {
    @inline(never) func inner() -> Int { consume(k, 9) }
    return inner() &+ inner()
}
// String formal and a capture: x0, x1 = s, x2 = k
public func directStr(_ s: String, _ k: Int) -> Int {
    @inline(never) func inner(_ t: String) -> Int { consume(t.utf8.count, k) }
    return inner(s) &+ inner("zz")
}
// a mutated capture: the box (or the address) is passed
public func directBox(_ k: Int) -> Int {
    var acc = k
    @inline(never) func bump(_ x: Int) { acc = consume(acc, x) }
    bump(1); bump(2)
    return acc
}
// generic local function: metadata follows the capture
public func directGeneric<T>(_ t: T, _ k: Int) -> Int {
    @inline(never) func inner(_ x: Int) -> Int { consume(x, k) &+ MemoryLayout<T>.size }
    return inner(3) &+ inner(4)
}
public final class C {
    public var pad = 0
    public var n = 3
    public init() {}
    // the closure takes self as a trailing argument, not in x20
    public func viaClosure() -> Int { sinkNE { consume($0, self.n) } }
    @inline(never) public func risky(_ x: Int) throws -> Int { if x == n { throw E() }; return x &+ n }
    // a throwing method reference: the context is the object
    public func ref() -> (Int) throws -> Int { risky }
    public func local() -> Int {
        @inline(never) func inner(_ x: Int) -> Int { consume(x, n) }
        return inner(3) &+ inner(4)
    }
}
