// A function with more formals than argument registers.
//
// The first eight integer formals are x0 to x7; the ninth is at [sp].
// A register is assigned from the formals ahead of it alone, so the ninth
// going to the stack changes none of the eight. A floating-point formal
// after it is still in v0: the two banks fill separately.

/// p0 - p7: register formals only.
@inline(never) public func nine(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                _ p7: Int, _ p8: Int) -> Int { p0 &- p7 }
/// p1 * 3, with two formals on the stack.
@inline(never) public func ten(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                               _ p7: Int, _ p8: Int, _ p9: Int) -> Int { p1 &* 3 }
/// p0 + p8: the ninth is read from the stack, which nothing here names.
@inline(never) public func ninth(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                 _ p7: Int, _ p8: Int) -> Int { p0 &+ p8 }
/// p2 ^ p6, with exactly eight: all in registers, as before.
@inline(never) public func eight(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                 _ p7: Int) -> Int { p2 ^ p6 }

public protocol Shape { func area() -> Int }
public protocol Named: AnyObject { func name() -> Int }
public struct Two { public var a: Int; public var b: Int }

/// d0 - d7: nine Doubles, the ninth on the stack.
@inline(never) public func nineDoubles(_ d0: Double, _ d1: Double, _ d2: Double, _ d3: Double, _ d4: Double,
                                       _ d5: Double, _ d6: Double, _ d7: Double, _ d8: Double) -> Double { d0 - d7 }
/// p3 + 1: a generic value is its address, a ninth general word.
@inline(never) public func withGeneric<T>(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                          _ p7: Int, _ t: T) -> Int { p3 &+ 1 }
/// p4 + 2: an opaque existential is its address, a ninth general word.
@inline(never) public func withShape(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                     _ p7: Int, _ s: any Shape) -> Int { p4 &+ 2 }
/// p5 + 3: a class-bound existential is two words after seven.
@inline(never) public func withNamed(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                     _ n: any Named) -> Int { p5 &+ 3 }
/// p6 + 4: a two-word struct after seven.
@inline(never) public func withTwo(_ p0: Int, _ p1: Int, _ p2: Int, _ p3: Int, _ p4: Int, _ p5: Int, _ p6: Int,
                                   _ s: Two) -> Int { p6 &+ 4 }
