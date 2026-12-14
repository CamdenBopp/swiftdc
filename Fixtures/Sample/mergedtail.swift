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
//   wideA / wideB     the same with a two-word tuple result. A tuple's
//                     lowering is not modelled, so these still read as
//                     the call alone (issues.md).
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
