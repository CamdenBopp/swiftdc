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
//   fiveVia           five words go through x8, and labelVia's String
//                     element is two words of a layout not modelled:
//                     neither is claimed, and both read as the call.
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
