// Control for a merged body's appended word (sprint #98, C07-d): the originals differ in a Double
// constant AND an Int constant, so the merged body takes an appended float
// (d1) and an appended word (x1). The registers do not say which was
// appended first, so the appended word must stay unnamed (`?`).
//
// TRUE behaviour of the merged body: inputs d0 (a), x0 (b), then appended
// d1 (2.5 or 3.5) and x1 (41 or 43):
//   mixf(a, K_d, b) &+ blend(a, K_i) &+ blend(a, b) &+ mix(b, 5)
// Built by build.sh at -O.
@inline(never) public func mix(_ a: Int, _ b: Int) -> Int { a ^ (b &* 31) }
@inline(never) public func blend(_ a: Double, _ b: Int) -> Int { Int(a) ^ (b &* 29) }
@inline(never) public func mixf(_ a: Double, _ k: Double, _ b: Int) -> Int { Int(a * k) ^ b }
@inline(never) public func keepReal(_ f: @escaping (Double, Int) -> Int) -> (Double, Int) -> Int { f }

public func floatFirst() -> (Double, Int) -> Int { keepReal { a, b in mixf(a, 2.5, b) &+ blend(a, 41) &+ blend(a, b) &+ mix(b, 5) } }
public func floatSecond() -> (Double, Int) -> Int { keepReal { a, b in mixf(a, 3.5, b) &+ blend(a, 43) &+ blend(a, b) &+ mix(b, 5) } }
