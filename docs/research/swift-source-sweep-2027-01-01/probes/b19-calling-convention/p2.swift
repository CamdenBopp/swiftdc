// Probe 2: typed throws (direct, multi-word, indirect, generic) and a resilient tuple element.
import Foundation
public enum E: Error { case a, b, c }
public struct BigErr: Error { public var a, b, c, d, e: Int }
public struct PairErr: Error { public var code: Int; public var sub: Int }

@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }

// Direct small error, FP result: the error is in x0, the result in d0, x21 is the flag.
@inline(never) public func tDouble(_ x: Double, _ n: Int) throws(E) -> Double {
    if n < 0 { throw .b }
    return x * 2
}
// Result (Int, Int) and a two-word error share x0 and x1.
@inline(never) public func tPair(_ n: Int) throws(PairErr) -> (Int, Int) {
    if n < 0 { throw PairErr(code: n, sub: 7) }
    return (n &+ 100, n &+ 1)
}
// A five-word error is indirect: an extra pointer parameter after the formals.
@inline(never) public func tBig(_ n: Int) throws(BigErr) -> Int {
    if n < 0 { throw BigErr(a: n, b: 2, c: 3, d: 4, e: 5) }
    return n &+ 1
}
// A generic error is indirect: the pointer follows the closure's two words and X's metadata and table.
@inline(never) public func tGen<X: Error>(_ n: Int, _ f: (Int) throws(X) -> Int) throws(X) -> Int {
    try f(n) &+ 1
}
@inline(never) public func useDouble(_ x: Double, _ n: Int) -> Double {
    do { return try tDouble(x, n) } catch { return error == .b ? 5 : 9 }
}
@inline(never) public func usePair(_ n: Int) -> Int {
    do { let (a, b) = try tPair(n); return sink(a, b) } catch { return sink(error.sub, error.code) }
}
@inline(never) public func useBig(_ n: Int) -> Int {
    do { return try tBig(n) } catch { return error.c }
}
@inline(never) public func useGen(_ n: Int) -> Int {
    do {
        return try tGen(n) { (v: Int) throws(E) -> Int in
            if v > 3 { throw E.c }
            return v
        }
    } catch { return 77 }
}
// URL is a resilient struct of Foundation: address-only here. Buffer in x0, n in x1, u in x2.
@inline(never) public func tupURL(_ n: Int, _ u: URL) -> (Int, URL) { (n &+ 41, u) }
@inline(never) public func useURL(_ n: Int, _ u: URL) -> Int { tupURL(n &+ 2, u).0 }
