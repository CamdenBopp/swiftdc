// Probe B: generic specializations. True behaviour in comments.
public protocol Tagged { var tag: Int { get } }

// Seven stored fields in 16 bytes: returned directly (x0, x1) by an ordinary
// function, but shouldExpand() refuses more than six fields, so a generic
// specialization keeps `@out Seven`: the result is written through x8.
public struct Seven: Tagged {
  var a: Int; var b: UInt8; var c: UInt8; var d: UInt8; var e: UInt8; var f: UInt8; var g: UInt8
  public var tag: Int { a }
}
public struct Two: Tagged { var a: Int; var b: Int; public var tag: Int { a } }

// pick<Seven>: params direct (x0,x1 / x2,x3), result INDIRECT via x8.
// pick<Two>:   params direct (x0,x1 / x2,x3), result direct x0,x1.
@inline(never) func pick<T: Tagged>(_ x: T, _ y: T) -> T { x.tag > y.tag ? x : y }

// ordinary function of the same type: result direct in x0, x1.
@inline(never) func plainSeven(_ x: Seven, _ y: Seven) -> Seven { x.a > y.a ? x : y }

// T := a function type. The specialization keeps the most general
// abstraction: fn is called with an indirect result (x8) and an
// indirect argument.
@inline(never) func applyTwice<T>(_ f: (T) -> T, _ x: T) -> T { f(f(x)) }

// T := (): the Void result stays `@out ()`.
@inline(never) func passThrough<T>(_ x: T, _ n: Int) -> T { if n > 100 { fatalError() }; return x }

// unused Optional<T> is dropped (Tt), not a bare T or a metatype.
@inline(never) func dropsOptional<T>(_ o: T?, _ a: Int, _ b: Int) -> Int { a &- b &* 2 }

@_specialize(where T == Int)
@inline(never) public func preSpec<T: Comparable>(_ x: T, _ y: T) -> T { x < y ? y : x }

public func driveB(_ p: Seven, _ q: Seven, _ s: Two, _ t: Two, _ n: Int) -> Int {
  let r = pick(p, q)
  let r2 = pick(s, t)
  let r3 = plainSeven(q, p)
  let r4 = applyTwice({ $0 &+ 3 }, n)
  let r5: (Int) -> Int = applyTwice({ g in { g($0) &* 2 } }, { $0 &+ n })
  passThrough((), n)
  let r6 = dropsOptional(Optional(n), n, 5)
  return r.a &+ r2.b &+ r3.a &+ r4 &+ r5(1) &+ r6 &+ preSpec(n, 4)
}
