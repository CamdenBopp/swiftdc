// Members an extension adds to a floating-point type. A nonmutating one
// takes `self` in a v register, after its float formals, and its integer
// formals from x0: no general register holds any of `self`. A mutating one
// takes the address of `self` in x20.
//
// Each caller still holds an argument of its own in a later general
// register when it makes the call, which is not the member's.
@inline(never) public func sink(_ a: Double, _ b: Int) -> Int { Int(a) ^ (b &* 29) }
extension Double {
    @inline(never) public func scaled(_ n: Int) -> Int { sink(self, n) }
    @inline(never) public mutating func bump(_ n: Int) -> Int { self += 1; return sink(self, n) }
    @inline(never) public func mixed(_ y: Double, _ n: Int) -> Int { sink(self + y, n) }
    @inline(never) public func pair(_ a: Int, _ b: Int) -> Int { sink(self, a &- b) }
    @inline(never) public func tagged(_ s: String, _ n: Int) -> Int { sink(self, n &+ s.utf8.count) }
}
extension Float {
    @inline(never) public func scaledF(_ n: Int) -> Int { sink(Double(self), n) }
}
extension Float16 {
    @inline(never) public func scaledH(_ n: Int) -> Int { sink(Double(self), n) }
}
/// x.scaled(k) &+ n: the call takes k alone.
@inline(never) public func useThird(_ x: Double, _ n: Int, _ k: Int) -> Int { x.scaled(k) &+ n }
/// x.scaled(k), as a tail call: x1 still holds k when it is made.
@inline(never) public func tailThird(_ x: Double, _ n: Int, _ k: Int) -> Int { x.scaled(k) }
/// x.scaledF(k)
@inline(never) public func tailFloat(_ x: Float, _ n: Int, _ k: Int) -> Int { x.scaledF(k) }
/// x.scaledH(k)
@inline(never) public func tailHalf(_ x: Float16, _ n: Int, _ k: Int) -> Int { x.scaledH(k) }
/// y.bump(k) on a copy of x: `self` is an address in x20.
@inline(never) public func tailBump(_ x: Double, _ n: Int, _ k: Int) -> Int { var y = x; return y.bump(k) }
/// x.mixed(y, k): y moves to d0 and x to d1.
@inline(never) public func tailMixed(_ x: Double, _ y: Double, _ n: Int, _ k: Int) -> Int { x.mixed(y, k) }
/// x.pair(k, n): the two integers swapped.
@inline(never) public func tailPair(_ x: Double, _ n: Int, _ k: Int, _ j: Int) -> Int { x.pair(k, n) }
/// x.tagged(s, k): a String formal is two words, and the call is left as found.
@inline(never) public func tailTagged(_ x: Double, _ s: String, _ k: Int) -> Int { x.tagged(s, k) }
