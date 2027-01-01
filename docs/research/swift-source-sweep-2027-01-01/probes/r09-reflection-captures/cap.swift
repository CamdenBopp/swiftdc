// Probe 1: closure contexts, boxes and their capture descriptors.
public final class Meter { public var n: Int = 7; public var m: Int = 9 }
public final class Holder<T> { public var v: T; public var k: Int = 1; init(_ v: T) { self.v = v } }
public struct Pair { public var a: Int32; public var b: Double }

// Float at +0x10, Int32 at +0x14, String at +0x18, Int at +0x28.
@inline(never) public func makeMixed(_ f: Float, _ i: Int32, _ s: String, _ k: Int) -> () -> Int {
    { Int(f) &+ Int(i) &+ s.utf8.count &+ k }
}
// One class capture: the context is the object itself. True: m.n + m.m.
@inline(never) public func makeObj(_ m: Meter) -> () -> Int { { m.n &+ m.m } }
// A captured var: a box. True: c += 1; return c.
@inline(never) public func makeCounter(_ start: Int) -> () -> Int { var c = start; return { c &+= 1; return c } }
// Box and a word: box pointer at +0x10, k at +0x18.
@inline(never) public func makeCounter2(_ start: Int, _ k: Int) -> () -> Int { var c = start; return { c &+= k; return c } }
// Generic: T's metadata is the binding at +0x10, the array at +0x18, k at +0x20.
@inline(never) public func makeGen<T>(_ a: [T], _ k: Int) -> () -> Int { { a.count &+ k } }
// Generic fulfilled from a captured class: no binding, a metadata source.
@inline(never) public func makeHeld<T>(_ h: Holder<T>, _ k: Int) -> () -> Int { { h.k &+ k } }
// Struct capture: Pair at +0x10 (a at +0x10, b at +0x18), Bool at +0x20.
@inline(never) public func makePair(_ p: Pair, _ flag: Bool) -> () -> Double { { flag ? p.b : Double(p.a) } }
// A closure with a formal and two captures of different classes.
@inline(never) public func makeTwo(_ x: Meter, _ y: Meter) -> (Int) -> Int { { z in x.n &+ y.m &+ z } }

@inline(never) public func drive(_ x: Int) -> Int {
    makeMixed(1.5, 2, "abc", x)() &+ makeObj(Meter())() &+ makeCounter(x)() &+ makeCounter2(x, 2)()
      &+ makeGen([x], 3)() &+ makeHeld(Holder(x), 4)() &+ Int(makePair(Pair(a: 1, b: 2), true)()) &+ makeTwo(Meter(), Meter())(x)
}
