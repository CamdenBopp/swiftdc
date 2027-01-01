// Probe F. True behaviour in comments.
public protocol Shape { func area() -> Int }
struct Rect: Shape { var w: Int; var h: Int; func area() -> Int { w &* h } }
struct Circle: Shape { var r: Double; func area() -> Int { Int(r) } }

// ExistentialSpecializer turns `s` into a generic parameter, and the
// generic specializer then binds it:
// useShape<Rect>:   s.w in x0, s.h in x1, k in x2, j in x3. returns w*h + k - j
// useShape<Circle>: s.r in d0, k in x0, j in x1.            returns Int(r) + k - j
@inline(never) func useShape(_ s: Shape, _ k: Int, _ j: Int) -> Int { s.area() &+ k &- j }

// A custom sequence: Array(Count) specializes Sequence._copyContents, whose
// (Iterator, Int) result keeps the iterator in a buffer passed in x0.
public struct Count: Sequence, IteratorProtocol {
  var i: Int; var n: Int
  public mutating func next() -> Int? { if i >= n { return nil }; i &+= 1; return i }
}

public func driveF(_ a: Int, _ b: Int, _ d: Double) -> Int {
  let x = useShape(Rect(w: a, h: b), 5, b)
  let y = useShape(Circle(r: d), a, b)
  let arr = Array(Count(i: a, n: b))
  return x &+ y &+ arr.count
}
