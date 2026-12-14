// A call's result stored to memory. The store names the result, bound
// where the call runs (`let r0 = c.me()`, `mem64[arg1] = r0`): spelled
// out at the store it would read as a second call, and as its register
// (`mem64[arg1] = x0`) it said nothing.
// Built at -Onone, -O and -Osize.

public final class Node {
    public var n: Int = 0
    public init() {}
    // Returns the receiver itself.
    @inline(never) public func me() -> Node { self }
    // Returns another instance.
    @inline(never) public func other() -> Node { Node() }
    // A field store names its field: self.n = plain(k). The exclusivity
    // check runs between the call and the store, so the result was
    // already bound.
    @inline(never) public func remember(_ k: Int) { n = plain(k) }
}

@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func plain(_ k: Int) -> Int { k &+ 3 }

// out.pointee = c.me(): the result, not the receiver it happens to be.
@inline(never) public func keepMe(_ c: Node, _ out: UnsafeMutablePointer<Node>) { out.pointee = c.me() }
// out.pointee = c.other()
@inline(never) public func keepOther(_ c: Node, _ out: UnsafeMutablePointer<Node>) { out.pointee = c.other() }
// out.pointee = plain(k)
@inline(never) public func keepPlain(_ k: Int, _ out: UnsafeMutablePointer<Int>) { out.pointee = plain(k) }
// One result, two stores.
@inline(never) public func keepTwice(_ k: Int, _ a: UnsafeMutablePointer<Int>, _ b: UnsafeMutablePointer<Int>) {
    let v = plain(k)
    a.pointee = v
    b.pointee = v
}
// A call between the result and its store: the result is still the first
// call's.
@inline(never) public func keepLater(_ k: Int, _ out: UnsafeMutablePointer<Int>) {
    let v = plain(k)
    note(7)
    out.pointee = v
}
// Arithmetic on the result: plain(k) * 5 + 1.
@inline(never) public func keepScaled(_ k: Int, _ out: UnsafeMutablePointer<Int>) { out.pointee = plain(k) &* 5 &+ 1 }
// Two results in one store: plain(a) - plain(b).
@inline(never) public func keepBoth(_ a: Int, _ b: Int, _ out: UnsafeMutablePointer<Int>) { out.pointee = plain(a) &- plain(b) }
// No call: the formal itself.
@inline(never) public func keepFormal(_ k: Int, _ out: UnsafeMutablePointer<Int>) { out.pointee = k &+ 9 }

// A result stored into a five-word result buffer: Big(a: plain(k), …).
public struct Big { public var a: Int, b: Int, c: Int, d: Int, e: Int }
@inline(never) public func keepWide(_ k: Int) -> Big { Big(a: plain(k), b: 1, c: 2, d: 3, e: 4) }

// A metatype stored: its metadata accessor is plumbing a reader does not
// see as a call, so nothing is bound and the store keeps its register.
@inline(never) public func keepType(_ out: UnsafeMutablePointer<Any.Type>) { out.pointee = Node.self }

// A struct's field store, with nothing between the call and the store:
// the call is spelled in place, self.count = plain(k), and is not bound.
public struct Tally {
    public var count = 0
    @inline(never) public mutating func recount(_ k: Int) { count = plain(k) }
}
