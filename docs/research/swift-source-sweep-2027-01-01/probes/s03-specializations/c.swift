// Probe C. True behaviour in comments.
public final class Obj { var v: Int = 1; init() {} }

// Seven one-byte fields: an ordinary function returns it in x0, a generic
// specialization keeps `@out` (shouldExpand: more than six fields).
public struct Bytes7 { var a: UInt8; var b: UInt8; var c: UInt8; var d: UInt8; var e: UInt8; var f: UInt8; var g: UInt8 }

// second<Bytes7>: x in x0, y in x1, result = y stored through x8. x0 is left holding x.
@inline(never) func second<T>(_ x: T, _ y: T) -> T { y }
// ordinary: returns y in x0
@inline(never) func secondPlain(_ x: Bytes7, _ y: Bytes7) -> Bytes7 { y }

// The escaping closure is a partial_apply of a generic closure; in
// maker<Int> it becomes a `TG` (not re-abstracted) thunk: takes nothing
// but the context (x20), returns Int INDIRECTLY through x8, no metadata.
@inline(never) func maker<T>(_ x: T, _ o: Obj) -> () -> T { return { o.v &+= 1; return x } }

// (T) -> T argument closure escaping with a capture, T := Int:
// thunk takes an ADDRESS of Int in x0 and returns through x8.
@inline(never) func adder<T: AdditiveArithmetic>(_ x: T, _ o: Obj) -> (T) -> T { return { o.v &+= 1; return $0 + x } }

public struct Box<T> {
  var v: T; var k: Int
  // Box<Int>.twice: self unused.
  @inline(never) func twice(_ a: Int) -> Int { a &* 2 &+ 1 }
  // Box<Int>.get: returns v + a
  @inline(never) func pair(_ a: Int) -> (T, Int) { (v, k &+ a) }
}

public struct Wide { var o: Obj; var s: String; var k: Int; var j: Int }
// Arg[0] exploded, live leaves k and j only: k in x0, j in x1, m in x2. returns k*m - j
@inline(never) func wideUse(_ w: Wide, _ m: Int) -> Int { w.k &* m &- w.j }

public func driveC(_ p: Bytes7, _ q: Bytes7, _ n: Int, _ o: Obj, _ w: Wide) -> Int {
  let r = second(p, q)
  let r1 = secondPlain(p, q)
  let f = maker(n, o)
  let g = adder(n, o)
  let b = Box(v: n, k: 3)
  let t = b.pair(n)
  return Int(r.a) &+ Int(r1.b) &+ f() &+ g(5) &+ b.twice(n) &+ t.0 &+ t.1 &+ wideUse(w, n)
}
