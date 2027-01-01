// Probe 8: private functions at -O. LLVM may rewrite the parameters and the result of a function
// with local linkage (dead argument elimination, argument promotion) without changing its name.
public struct Big { public var a, b, c, d, e, f: Int }
public final class K { public var n = 7; public var m = 9; public init() {} }

@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }
@inline(never) public func note(_ a: Int) { _ = sink(a, 1) }

// The result is computed and no caller reads it.
@inline(never) private func resultUnused(_ x: Int, _ y: Int) -> Int { note(x &+ y); return x &* 17 &+ y }
// `a` is used only in an expression that folds away after SIL.
@inline(never) private func foldedArg(_ a: Int, _ b: Int) -> Int { let z = a ^ a; return sink(b, z) }
// A six-word struct by address, four fields read.
@inline(never) private func bigRead(_ s: Big, _ k: Int) -> Int { sink(s.b &+ s.d &+ s.e &+ s.f, k) }
// An inout that is only read.
@inline(never) private func inoutRead(_ v: inout Int, _ k: Int) -> Int { sink(v, k) }
// self is only read through one field.
extension K { @inline(never) fileprivate func onlyN(_ k: Int) -> Int { sink(n, k) } }
// A pointer parameter that is only loaded from.
@inline(never) private func ptrRead(_ p: UnsafePointer<Int>, _ k: Int) -> Int { sink(p.pointee, k) }

@inline(never) public func drive(_ a: Int, _ b: Int, _ s: Big, _ k: K, _ p: UnsafePointer<Int>) -> Int {
    _ = resultUnused(a, b)
    _ = resultUnused(b, 40)
    var v = a &+ b
    return foldedArg(a, b) &+ foldedArg(41, a) &+ bigRead(s, 42) &+ bigRead(s, a) &+ inoutRead(&v, 43) &+ inoutRead(&v, b)
        &+ k.onlyN(44) &+ k.onlyN(a) &+ ptrRead(p, 45) &+ ptrRead(p, b)
}
