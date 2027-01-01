// Probe E: formals of the enclosing context's generic type. True behaviour in comments.
public protocol Tagged { var tag: Int { get } }
public struct Two: Tagged { var a: Int; var b: Int; public var tag: Int { a } }
extension Double: Tagged { public var tag: Int { Int(self) } }

public struct Box<T: Tagged> {
  var v: T; var k: Int
  // Box<Double>.put: x in d0, n in x0; self.v in d1, self.k in x1.
  //   returns x.tag > 4 ? n*3 + k : n
  // Box<Two>.put: x in x0,x1; n in x2; self in x3,x4,x5.
  //   returns x.a > 4 ? n*3 + k : n
  @inline(never) func put(_ x: T, _ n: Int) -> Int { x.tag > 4 ? n &* 3 &+ k : n }
}

extension Tagged {
  // far<Two>: other in x0,x1; n in x2; self in x3,x4. returns other.a > 4 ? n : n*2 + self.a
  @inline(never) func far(_ other: Self, _ n: Int) -> Int { other.tag > 4 ? n : n &* 2 &+ tag }
}

// applyG<Int>: f in x0 (function) and x1 (context), x in x2.
// The closure keeps the generic abstraction: it is called with the ADDRESS of x in x0
// and a result buffer in x8. returns f(x) + 1 through a load of that buffer.
@inline(never) func applyG<T: Tagged>(_ f: (T) -> T, _ x: T) -> Int { f(x).tag &+ 1 }

public func driveE(_ f: (Two) -> Two, _ t: Two, _ d: Double, _ n: Int) -> Int {
  let b1 = Box(v: d, k: n)
  let b2 = Box(v: t, k: n)
  return b1.put(d, n) &+ b2.put(t, n) &+ t.far(t, n) &+ applyG(f, t)
}
