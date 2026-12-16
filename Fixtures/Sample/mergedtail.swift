// A function whose body the compiler merged with another's ends in a
// branch to the merged body. What the body leaves in the result register
// is the function's result.
//
// At -O the pairs below differ only in the global they touch, so each
// pair shares one `merged …` body and each original is
// `adrp/add x0, &global; b merged …`.
//
//   countA / countB   `g += 1; return g`: `return merged ….countA(&gA)`
//                     and `return merged ….countA(&gB)`. The merged name
//                     is one original's; both return through it.
//   wideA / wideB     the same with a two-word tuple result, returned
//                     in x0 and x1: `return merged ….wideA(&gA)`.
//   pairVia, mixedVia a tail call to an ordinary function of the same
//                     tuple type: (Int, Int) in x0/x1, (Int, Double) in
//                     x0/d0. `return pairMake((arg0 + 1))`.
//   labelVia          (String, Int), three words: the same.
//   fiveVia           five words through x8; the compiler copies the
//                     result here, so this one is no tail call.
//   touchA / touchB   `g += 2`, returning nothing: the call alone, no
//                     `return` of a value.
public var gA = 0
public var gB = 0

@inline(never) public func countA() -> Int { gA += 1; return gA }
@inline(never) public func countB() -> Int { gB += 1; return gB }

@inline(never) public func wideA() -> (Int, Int) { gA += 5; return (gA, gA &* 3) }
@inline(never) public func wideB() -> (Int, Int) { gB += 5; return (gB, gB &* 3) }

@inline(never) public func touchA() { gA += 2 }
@inline(never) public func touchB() { gB += 2 }

@inline(never) public func pairMake(_ x: Int) -> (Int, Int) { gA &+= x; return (gA, x &* 7) }
@inline(never) public func pairVia(_ x: Int) -> (Int, Int) { pairMake(x &+ 1) }

@inline(never) public func mixedMake(_ x: Int) -> (Int, Double) { gB &+= x; return (gB, Double(x) * 0.5) }
@inline(never) public func mixedVia(_ x: Int) -> (Int, Double) { mixedMake(x &+ 2) }

@inline(never) public func fiveMake(_ x: Int) -> (Int, Int, Int, Int, Int) { gA &+= x; return (gA, x, x &* 2, x &* 3, x &* 4) }
@inline(never) public func fiveVia(_ x: Int) -> (Int, Int, Int, Int, Int) { fiveMake(x &+ 3) }

@inline(never) public func labelMake(_ x: Int) -> (String, Int) { gB &+= x; return (String(gB), x) }
@inline(never) public func labelVia(_ x: Int) -> (String, Int) { labelMake(x &+ 4) }

// A tail call to a function of the same result type returns its result,
// whatever the type: nothing runs after the branch, and x8 is still the
// buffer this function was handed.
//   boxVia     Box is two words, in x0 and x1.
//   bigVia     Big is five words, through x8.
//   anyVia     an existential, through x8.
//   otherVia   Box from a (Int, Int) callee: another type, not claimed.
public struct Box { public var a: Int; public var b: Int }
public struct Big { public var a: Int, b: Int, c: Int, d: Int, e: Int }

@inline(never) public func boxMake(_ x: Int) -> Box { gA &+= x; return Box(a: gA, b: x &* 5) }
@inline(never) public func boxVia(_ x: Int) -> Box { boxMake(x &+ 5) }

@inline(never) public func bigMake(_ x: Int) -> Big { gA &+= x; return Big(a: gA, b: x, c: x &* 2, d: x &* 3, e: x &* 4) }
@inline(never) public func bigVia(_ x: Int) -> Big { bigMake(x &+ 6) }

@inline(never) public func anyMake(_ x: Int) -> Any { gB &+= x; return gB }
@inline(never) public func anyVia(_ x: Int) -> Any { anyMake(x &+ 7) }

@inline(never) public func otherVia(_ x: Int) -> Box { let p = pairMake(x &+ 8); return Box(a: p.0, b: p.1) }
