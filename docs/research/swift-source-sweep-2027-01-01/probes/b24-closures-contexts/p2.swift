// Probe 2: closures emitted at a generic abstraction pattern, multi-register
// formals, direct forwarder calls, generic boxes, blocks, stored closures.
public protocol P { func v() -> Int }

@inline(never) public func apply<T, U>(_ x: T, _ f: (T) -> U) -> U { f(x) }
@inline(never) public func apply2<T>(_ x: T, _ y: T, _ f: (T, T) -> Bool) -> Bool { f(x, y) }
@inline(never) public func takeStr(_ f: (String) -> Int) -> Int { f("abcdefghijklmnopqrstuvwxyz") }
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }

// closure literal passed where T is opaque: its ABI takes the ADDRESS of the
// String in x0, the capture k in x1, and returns through x8.
public func strLen(_ s: String, _ k: Int) -> Int { apply(s) { $0.utf8.count &+ k } }
// Int formal at the opaque pattern: x0 is the address of the Int, x1 = k.
public func intAdd(_ a: Int, _ k: Int) -> Int { apply(a) { consume($0, k) } }
// two opaque formals and one capture: x0, x1 addresses, x2 = k, Bool in w0.
public func cmp2(_ a: Int, _ b: Int, _ k: Int) -> Bool { apply2(a, b) { $0 &+ k < $1 } }
// String formal, no capture, natural pattern: reads x0 and x1, both the formal.
public func strNatural() -> Int { takeStr { $0.utf8.count } }
// String formal and one capture at the natural pattern: x0, x1 formal, x2 = k.
public func strCap(_ k: Int) -> Int { takeStr { consume($0.utf8.count, k) } }

// generic box
public func gbox<T>(_ t: T) -> () -> T { var v = t; return { v = t; return v } }

// stored closure called through a struct field and a class field
public struct Holder { public var f: (Int) -> Int; public var tag: Int }
public func callHeld(_ h: Holder) -> Int { h.f(h.tag) }
public final class K { public var cb: ((Int) -> Int)?; public init() {} 
    public func fire(_ x: Int) -> Int { cb?(x) ?? -1 } }

// thin function made thick
@inline(never) public func plain(_ x: Int) -> Int { x &* 3 }
public func thinToThick() -> (Int) -> Int { plain }

// block conversion
@inline(never) public func runBlock(_ b: @convention(block) (Int) -> Int) -> Int { b(9) }
public func toBlock(_ k: Int) -> Int { runBlock { $0 &+ k } }

// generic closure returned and called at once (-Osize keeps the forwarder call)
@inline(never) public func make<T: P>(_ t: T, _ k: Int) -> (Int) -> Int { { $0 &+ t.v() &+ k } }
public func makeAndCall<T: P>(_ t: T) -> Int { make(t, 4)(11) }
