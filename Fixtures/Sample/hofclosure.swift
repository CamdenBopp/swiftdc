// A closure literal passed straight to a generic higher-order function is
// emitted at -Onone at that function's abstraction, not at its printed
// type. `reduce`'s and `map`'s closures produce a generic result, so the
// closure writes its Int through the x8 buffer (`str x8, [x9]; ret`) and
// leaves nothing in x0; its partial-apply forwarder passes the caller's
// x8 on (`bl closure; ret`). True behaviour: neither forwarder returns a
// value in x0.
// `filter`'s predicate result is a plain Bool, so `countAbove`'s closure
// returns it in w0 (`cset w0, gt; ret`), and its forwarder returns that
// Bool, though the enclosing function returns an Int.
@inline(never) public func sumWith(_ a: [Int], _ k: Int) -> Int { a.reduce(0) { $0 &+ $1 &* k } }
@inline(never) public func firstDoubled(_ a: [Int], _ k: Int) -> Int { a.map { $0 &* k }.first ?? 0 }
@inline(never) public func countAbove(_ a: [Int], _ t: Int) -> Int { a.filter { $0 > t }.count }
