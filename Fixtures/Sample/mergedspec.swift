// A generic specialization the optimizer merged.
//
// `scaleA` and `scaleB` are generic wrappers that differ only in one
// constant. Their specializations for Double (called from `callA`/`callB`)
// have the same body up to that constant, so LLVM's function merging keeps
// one body, `merged generic specialization <Double> of scaleA`, and appends
// one general-register parameter for the constant. Each original
// specialization becomes a thunk: `mov w1/x1, #const; b merged`.
//
// TRUE behaviour of the merged body: inputs are d0 (the Double x), x0 (n)
// and the appended constant in x1. It computes
//   s(s(K) ^ n) &+ s(n &* 3) &+ s(n &+ 7) &+ s(n &- 11) &+ s(5)
//   where s(v) = Double.scaled(x)(v) and K = 1001 or 2002
// At -Onone nothing is specialized or merged.
//
public protocol Scalable { func scaled(_ n: Int) -> Int }
extension Double: Scalable {
    @inline(never) public func scaled(_ n: Int) -> Int { sink(self, n) }
}
@inline(never) public func sink(_ a: Double, _ b: Int) -> Int { Int(a) ^ (b &* 29) }

@inline(never) func scaleA<T: Scalable>(_ x: T, _ n: Int) -> Int {
    x.scaled(x.scaled(1001) ^ n) &+ x.scaled(n &* 3) &+ x.scaled(n &+ 7) &+ x.scaled(n &- 11) &+ x.scaled(5)
}
@inline(never) func scaleB<T: Scalable>(_ x: T, _ n: Int) -> Int {
    x.scaled(x.scaled(2002) ^ n) &+ x.scaled(n &* 3) &+ x.scaled(n &+ 7) &+ x.scaled(n &- 11) &+ x.scaled(5)
}

/// scaleA(x, n) with T = Double
public func callA(_ x: Double, _ n: Int) -> Int { scaleA(x, n) }
/// scaleB(x, n) with T = Double
public func callB(_ x: Double, _ n: Int) -> Int { scaleB(x, n) }
