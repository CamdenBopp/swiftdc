// Calls to functions named by raw identifiers (SE-0451). The mangled name
// keeps the backticks and spells each space U+00A0, so the printed name
// holds parentheses, an arrow and dots that are no part of a signature:
//     RawCall.`f (x) -> y`(Swift.Int, Swift.Int) -> Swift.Int
//     RawCall.`ratio of.parts`(Swift.Double, Swift.Int) -> Swift.Double

// True behaviour: b - a.
@inline(never) public func `f (x) -> y`(_ a: Int, _ b: Int) -> Int { b &- a }
// d is d0 and n is x0. True behaviour: d + Double(n).
@inline(never) public func `ratio of.parts`(_ d: Double, _ n: Int) -> Double { d + Double(n) }
// The same shape under a plain name. True behaviour: d - Double(n).
@inline(never) public func plainRatio(_ d: Double, _ n: Int) -> Double { d - Double(n) }

// `mov x0, x2; bl f`: the callee takes r in x0 and q in x1, and x2 still
// holds r. True behaviour: f(r, q) + p = q - r + p.
@inline(never) public func callRaw(_ p: Int, _ q: Int, _ r: Int) -> Int { `f (x) -> y`(r, q) &+ p }
// `fmov d0, #1.5; bl ratio`: the Double is in d0, n stays in x0.
// True behaviour: (1.5 + Double(n)) * (1.5 - Double(n)).
@inline(never) public func useRaw(_ n: Int) -> Double { `ratio of.parts`(1.5, n) * plainRatio(1.5, n) }
