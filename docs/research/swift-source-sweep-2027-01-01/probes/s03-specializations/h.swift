// Probe H: an existential-specialized METHOD is thin. True behaviour in comments.
public protocol Shape { func area() -> Int }
struct Sq: Shape { var s: Int; func area() -> Int { s &* s } }
public final class Acc {
  var v: Int = 3
  public init() {}
  // ExistentialTransform makes the clone thin: after the generic specializer,
  // use<Sq> takes s.s in x0, k in x1 and SELF IN x2 (not x20).
  //   returns s.s*s.s + k + self.v
  @inline(never) func use(_ s: Shape, _ k: Int) -> Int { s.area() &+ k &+ v }
}
@inline(never) func mark(_ n: Int) -> Int { n &+ 1 }

// calls other.use(Sq(n), 5), mark(...), then a.use(Sq(n), 7)
public func driveH(_ a: Acc, _ other: Acc, _ n: Int) -> Int {
  let x = other.use(Sq(s: n), 5)
  let y = mark(x)
  return a.use(Sq(s: y), 7) &+ x
}
