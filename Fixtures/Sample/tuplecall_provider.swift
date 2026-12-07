// Sprint #101 / L05-b repro, provider module "Prov".
// Lowering: an indirect SIL result beside a nonempty direct result is no
// sret (GenCall.cpp): split is `i64 (ptr noalias %0, ptr noalias %t, i64 %k, ptr %T)`.
// x0 = buffer for result.0, x1 = &t, x2 = k, x3 = T metadata; x0 returns k + 23.
// TRUE behaviour: copies t into result.0 and returns k &+ 23 beside it.
@inline(never) public func split<T>(_ t: T, _ k: Int) -> (T, Int) { (t, k &+ 23) }
// Direct element first: returns k - 7 in x0, copies t into result.1 (buffer still x0).
@inline(never) public func flip<T>(_ k: Int, _ t: T) -> (Int, T) { (k &- 7, t) }

// Controls: two result buffers; one result buffer with a formal past x7;
// different hidden result/error/async conventions.
@inline(never) public func both<A, B>(_ a: A, _ b: B) -> (A, B) { (a, b) }
@inline(never) public func seven<T>(_ t: T, _ a: Int, _ b: Int, _ c: Int,
                                  _ d: Int, _ e: Int, _ f: Int, _ g: Int) -> (T, Int) {
    (t, a &+ b &+ c &+ d &+ e &+ f &+ g)
}
@inline(never) public func nineFloats<T>(_ t: T, _ a: Double, _ b: Double, _ c: Double,
                                        _ d: Double, _ e: Double, _ f: Double,
                                        _ g: Double, _ h: Double, _ i: Double) -> (T, Int) {
    (t, Int(a + b + c + d + e + f + g + h + i))
}
public enum Failure: Error { case failed }
@inline(never) public func splitThrowing<T>(_ t: T, _ k: Int) throws(Failure) -> (T, Int) {
    if k < 0 { throw .failed }
    return (t, k &+ 23)
}
@inline(never) public func splitAsync<T>(_ t: T, _ k: Int) async -> (T, Int) { (t, k &+ 23) }
