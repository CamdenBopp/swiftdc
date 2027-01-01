// Probe 6: a subscript getter whose element is a tuple.
public struct T6 {
    var a: Int
    var b: Int
    // returns (a + i, b - i) in x0, x1
    public subscript(i: Int) -> (Int, Int) { @inline(never) get { (a &+ i, b &- i) } }
    // same, as a method
    @inline(never) public func m2(_ i: Int) -> (Int, Int) { (a &+ i, b &- i) }
    // static subscript, same shape: (i + j, i - j)
    public static subscript(i: Int, j: Int) -> (Int, Int) { @inline(never) get { (i &+ j, i &- j) } }
}
// r.0 - r.1 of s[k]
@inline(never) public func useSub(_ s: T6, _ k: Int) -> Int { let r = s[k]; return r.0 &- r.1 }
// r.0 - r.1 of s.m2(k)
@inline(never) public func useM2(_ s: T6, _ k: Int) -> Int { let r = s.m2(k); return r.0 &- r.1 }
// r.1 only of T6[k, j]
@inline(never) public func useStat(_ k: Int, _ j: Int) -> Int { T6[k, j].1 }
// r.0 only of s[k], plus k
@inline(never) public func useFirst(_ s: T6, _ k: Int) -> Int { s[k].0 &+ k }
