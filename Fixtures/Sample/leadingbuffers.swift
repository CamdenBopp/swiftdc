// A tuple result with an address-only element is returned through
// buffers passed ahead of the formals: one pointer in x0 for (Any, Int)
// and (T, Int), whose Int comes back in x0, and two in x0 and x1 for
// (T, T) and (Self, Self). The formals start in the register after the
// last buffer, and a value `self` passed in registers follows them.
// A tuple of loadable elements ((Int, Int), (Pt, Int)) takes no buffer.
//
// Lowering at -O, `anyInt`: `mov x19, x2; mov x20, x1; mov x21, x0; ...
// str x20, [x21]; add x0, x19, #1`: the buffer is x0, k is x1, j is x2.

@inline(never) public func sink(_ k: Int) { if k == 12345 { print(k) } }

// x0 = buffer for the Any, x1 = k, x2 = j. Stores k in the buffer, returns j + 1.
@inline(never) public func anyInt(_ k: Int, _ j: Int) -> (Any, Int) { sink(k); return (k, j &+ 1) }

// x0 = buffer for the Any, and no formal. Stores 7 in the buffer, returns 8.
@inline(never) public func anyNone() -> (Any, Int) { sink(7); return (7, 8) }

// No buffer: x0 = k, x1 = j. Returns (j, k + 2) in x0, x1.
@inline(never) public func plain(_ k: Int, _ j: Int) -> (Int, Int) { sink(k); return (j, k &+ 2) }

public struct Pt { public var x: Int; public var y: Int }
// No buffer: Pt is loadable. x0 = k, x1 = j. Returns (Pt(j, k), k + 3) in x0, x1, x2.
@inline(never) public func ptInt(_ k: Int, _ j: Int) -> (Pt, Int) { sink(k); return (Pt(x: j, y: k), k &+ 3) }

public final class Keep<T> {
    var t: T
    var n = 0
    public init(_ t: T) { self.t = t }
    // x0 = buffer for the T, x1 = k, x2 = j, x20 = self. Returns j - k + n.
    @inline(never) public func pair(_ k: Int, _ j: Int) -> (T, Int) { sink(k); return (t, j &- k &+ n) }
}

public struct Hold<T> {
    public var t: T
    public var n: Int
    public init(t: T, n: Int) { self.t = t; self.n = n }
    // x0, x1 = buffers, x2 = k, x3 = Hold<T> metadata, x20 = self by address.
    @inline(never) public func both(_ k: Int) -> (T, T) { sink(k); return (t, t) }
}

public struct Duo {
    public var a: Int
    public var b: Int
    public init(a: Int, b: Int) { self.a = a; self.b = b }
    // x0 = buffer, x1 = k, x2 = j, x3 = self.a, x4 = self.b. Returns j + b.
    @inline(never) public func anyInt(_ k: Int, _ j: Int) -> (Any, Int) { sink(k); return (a, j &+ b) }
    // A getter: x0 = buffer, x1 = self.a, x2 = self.b. sink(b), stores a, returns 3 * b.
    public var anyPair: (Any, Int) { @inline(never) get { sink(b); return (a, b &* 3) } }
}

public protocol Twin {
    // Through the witness table: x0, x1 = buffers, x2 = k, x20 = self by address.
    func twin(_ k: Int) -> (Self, Self)
}
public final class Node: Twin {
    public var v = 4
    public init() {}
    // Direct: x0 = k, x20 = self. Returns (self, self) in x0, x1.
    public func twin(_ k: Int) -> (Node, Node) { sink(k); return (self, self) }
}

// anyInt(k + 10, 11): x0 = a frame buffer, x1 = k + 10, x2 = 11.
@inline(never) public func callFree(_ k: Int) -> Int { anyInt(k &+ 10, 11).1 }
// anyNone(): x0 = a frame buffer, nothing else.
@inline(never) public func callNone() -> Int { anyNone().1 }
// plain(k + 12, 13): x0 = k + 12, x1 = 13.
@inline(never) public func callPlain(_ k: Int) -> Int { plain(k &+ 12, 13).1 }
// ptInt(k + 14, 15): x0 = k + 14, x1 = 15.
@inline(never) public func callPt(_ k: Int) -> Int { ptInt(k &+ 14, 15).1 }
// c.pair(b, a): x0 = a frame buffer, x1 = b, x2 = a, x20 = c.
@inline(never) public func callKeep(_ c: Keep<String>, _ a: Int, _ b: Int) -> Int { c.pair(b, a).1 }
// v.anyInt(k + 24, 25): x0 = a frame buffer, x1 = k + 24, x2 = 25, x3 = v.a, x4 = v.b.
@inline(never) public func callDuo(_ v: Duo, _ k: Int) -> Int { v.anyInt(k &+ 24, 25).1 }
// v.anyPair: x0 = a frame buffer, x1 = v.a, x2 = v.b.
@inline(never) public func callPair(_ v: Duo) -> Int { v.anyPair.1 }
// t.twin(k + 30) through the witness table: x0 and x1 = the two result buffers, x2 = k + 30, x20 = &t.
@inline(never) public func callTwin<T: Twin>(_ t: T, _ k: Int) -> T { t.twin(k &+ 30).0 }
// h.both(k + 40): x0, x1 = frame buffers, x2 = k + 40, x3 = metadata, x20 = &h.
@inline(never) public func callHold<T>(_ h: Hold<T>, _ k: Int) -> T { h.both(k &+ 40).1 }
