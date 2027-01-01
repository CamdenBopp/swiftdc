// Probe G: a generic specialization of an existential-specialized function.
// True behaviour in comments.
public protocol Shape { func area() -> Int }
struct Rect: Shape { var w: Int; var h: Int; func area() -> Int { w &* h } }

@inline(never) func sink(_ j: Int) -> Int { j &* 31 }

// useShape<Rect>: s.w in x0, s.h in x1, k in x2, j in x3.
//   if k > 100 { return sink(j) }   -- k is the SECOND formal (source arg1)
//   return s.w * s.h + k
@inline(never) func useShape(_ s: Shape, _ k: Int, _ j: Int) -> Int {
  if k > 100 { return sink(j) }
  return s.area() &+ k
}

public func driveG(_ a: Int, _ b: Int) -> Int {
  useShape(Rect(w: a, h: b), 5, b) &+ useShape(Rect(w: b, h: a), a, 9)
}
