// Probe 2: operator names ending in `>` against the same bodies under plain names,
// and default-argument generators whose result is not the function's.
precedencegroup Pipe { associativity: left }
infix operator |> : Pipe
infix operator ~> : Pipe
infix operator => : Pipe
infix operator <| : Pipe
infix operator -< : Pipe

public struct V { public var a: Int; public var b: Int
  // true behaviour: l.a < r.b
  @inline(never) public static func |> (l: V, r: V) -> Bool { l.a < r.b }
  @inline(never) public static func pipe(l: V, r: V) -> Bool { l.a < r.b }
  // true behaviour: self.a + k*3 (self is in x0,x1; k in x2)
  @inline(never) public func plain(_ k: Int) -> Int { a &+ k &* 3 }
}
// true behaviour: a*2 + b
@inline(never) public func |> (a: Int, b: Int) -> Int { a &* 2 &+ b }
@inline(never) public func named(a: Int, b: Int) -> Int { a &* 2 &+ b }
// true behaviour: Int(d) is not computed; returns n*5 (n is x0, d is d0, f unused)
@inline(never) public func ~> (d: Double, n: Int) -> Int { n &* 5 }
@inline(never) public func => (n: Int, f: (Int) -> Int) -> (Int, Int) { (n &+ 1, n &+ 2) }
@inline(never) public func arrowNamed(n: Int, f: (Int) -> Int) -> (Int, Int) { (n &+ 1, n &+ 2) }
@inline(never) public func <| (a: Int, b: Int) -> Int { a &* 2 &+ b }
@inline(never) public func -< (a: Int, b: Int) -> Int { a &* 2 &+ b }

@inline(never) public func useOps(_ x: Int, _ y: Int) -> Int {
  let p = x |> y
  let q = named(a: x, b: y)
  let r = 2.5 ~> y
  let s = (x => { $0 }).1
  let t = x <| y
  let u = x -< y
  return p ^ q ^ r ^ s ^ t ^ u
}

public var seed = 7
// generator returns a Double in d0; the function returns Int
@inline(never) public func scale(_ n: Int, by f: Double = Double(seed) * 1.5) -> Int { Int(Double(n) * f) }
// generator returns Bool; function returns String
@inline(never) public func label(_ n: Int, _ m: Int, loud: Bool = seed > 3) -> String { loud ? "A" : String(n &+ m) }
// generator of a method's default: takes no self
public final class C { public var v = 3
  @inline(never) public func bump(_ n: Int, by k: Int = seed &* 11) -> Int { v &+ n &+ k }
}
@inline(never) public func useDefaults(_ n: Int, _ c: C) -> Int { scale(n) &+ label(n, 4).count &+ c.bump(n) }
