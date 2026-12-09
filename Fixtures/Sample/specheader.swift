// The header a closure-propagated specialization prints
// (`// arguments are numbered as it takes them: …`) must not read as a
// full signature when it is not one. True behaviour at -O:
//
// - `takeFn` specialized for the closure in `caps` takes a, b and c:
//   two Ints in x0, x1 and the captured Double in d0, read by
//   `fcvtzs x9, d0`. The header listed only the two Ints.
// - `run1` specialized for the closure in `capVar` takes the address of
//   the captured `var t` in x0 (`ldr x8, [x0]`, `str x9, [x0]`), not an
//   Int. The header listed `run1(Swift.Int)`.
@inline(never) public func takeFn(_ f: @escaping (Int, Int) -> Int) -> Int { f(1001, 1002) }
@inline(never) public func caps(_ a: Int, _ b: Int, _ c: Double) -> Int {
    takeFn { x, y in x &* a &+ y &* b &+ Int(c) }
}

@inline(never) public func run1(_ f: (Int) -> Int) -> Int { f(5) &+ f(6) }
@inline(never) public func capVar(_ a: Int) -> Int {
    var t = a &* 7
    let r = run1 { x in t = t &+ x; return t &* 2 }
    return r &+ t
}
