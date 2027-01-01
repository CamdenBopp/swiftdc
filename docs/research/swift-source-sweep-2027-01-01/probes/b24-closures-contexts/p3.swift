// Probe 3: closure literals emitted at an opaque (generic) abstraction
// pattern whose generic callee is not specialized, as with a closure passed
// to a non-inlinable framework generic.
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gapply<T, U>(_ x: T, _ f: (T) -> U) -> U { f(x) }
@_semantics("optimize.sil.specialize.generic.never") @inline(never)
public func gpred<T>(_ x: T, _ y: T, _ f: (T, T) -> Bool) -> Bool { f(x, y) }
@inline(never) public func consume(_ a: Int, _ b: Int) -> Int { a &- b }
@inline(never) public func note(_ s: String, _ k: Int) -> Int { s.utf8.count &+ k }

public final class C { public var n = 3; public init() {} }

// x0 = address of the Int, x8 = address of the result.
public func oInt(_ a: Int, _ k: Int) -> Int { gapply(a) { consume($0, k) } }
public func oPass(_ a: Int, _ k: Int) -> Int { gapply(a) { $0 &+ k } }
public func oPred(_ a: Int, _ b: Int, _ k: Int) -> Bool { gpred(a, b) { $0 &+ k < $1 } }
public func oStr(_ s: String, _ k: Int) -> Int { gapply(s) { note($0, k) } }
// a body too large to inline into its forwarder: x0 = &String, x1 = k, x2 = j
public func oStrBig(_ s: String, _ k: Int, _ j: Int) -> Int {
    gapply(s) { s in
        var t = note(s, k)
        for i in 0..<j { t = consume(t, note(s, i)); t = consume(note(s, t), i) }
        t = consume(t, k); t = consume(note(s, t), j)
        for i in 0..<k { t = consume(t, note(s, i)); t = consume(note(s, t), i) }
        return consume(t, note(s, j))
    }
}
// no capture: a thin closure at the opaque pattern
public func oNoCap(_ a: Int) -> Int { gapply(a) { consume($0, 1) } }
public func oIdent(_ a: Int) -> Int { gapply(a) { $0 } }
// weak capture
public func weakCap(_ c: C) -> () -> Int { { [weak c] in c?.n ?? -1 } }
// closure returning a closure
public func nest(_ a: Int) -> (Int) -> (Int) -> Int { { b in { c in consume(a &+ b, c) } } }
