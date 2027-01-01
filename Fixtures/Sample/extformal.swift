// A member an extension adds to a value type is laid out by position: its
// formals from x0, then `self`'s words. Nothing seeds a String formal of
// the caller, so at each level the caller below is
//   mov x8, x1; mov x9, x0; mov x0, x2; mov x1, x3; mov x2, x9; mov x3, x8
//   b <member>
// with every register unknown, and the positional list trims its unknown
// tail. The true call: `appending2` takes `o` (x0, x1) and `self` (x2, x3);
// `pick` takes `n` (x0), `o` (x1, x2) and `self` (x3, x4); `times` takes
// `n` (x0) and `self` (x1, x2).
extension String {
    @inline(never) public func appending2(_ o: String) -> String { self + o + o }
    @inline(never) public func times(_ n: Int) -> Int { count &* n }
    @inline(never) public func pick(_ n: Int, _ o: String) -> String { n > 0 ? self : o }
}
@inline(never) public func useAppending(_ a: String, _ b: String) -> String { a.appending2(b) }
@inline(never) public func useTimes(_ a: String, _ n: Int) -> Int { a.times(n) }
@inline(never) public func usePick(_ a: String, _ n: Int, _ b: String) -> String { a.pick(n, b) }
