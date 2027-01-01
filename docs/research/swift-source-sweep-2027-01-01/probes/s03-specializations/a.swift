// Probe A: function signature specializations (FSO). True behaviour in comments.
public final class Node { var v: Int = 1; var w: Int = 2; init() {} }
public struct Trio { var a: Int; var b: Int; var c: Int }
public protocol Shape { func area() -> Int }

// Arg[1] = Dead: takes a in x0, c in x1. returns a*3+c
@inline(never) func deadMid(_ a: Int, _ unused: Int, _ c: Int) -> Int { a &* 3 &+ c }

// Arg[0] = Exploded, only live leaf b: takes p.b in x0, k in x1. returns p.b*k
@inline(never) func explodeOne(_ p: Trio, _ k: Int) -> Int { p.b &* k &+ 7 }

// generic, T value dead -> Arg[0] = Dead and the generic signature is removed
// (usesGenerics false): takes a in x0, b in x1, NO metadata. returns a-b
@inline(never) func genDead<T>(_ t: T, _ a: Int, _ b: Int) -> Int { a &- b &+ 11 }
public func callGenDead<T>(_ t: T, _ a: Int, _ b: Int) -> Int { genDead(t, a, b) &+ 1 }

// generic with a live class argument re-owned; T only via dead value.
@inline(never) func genOwned<T>(_ t: T, _ n: __owned Node, _ a: Int) -> Int { n.v &+ a }
public func callGenOwned<T>(_ t: T, _ a: Int) -> Int { genOwned(t, Node(), a) &+ 1 }

extension Trio {
  // self exploded (only b live) -> thin: k in x0, self.b in x1. returns b*k+5
  @inline(never) func selfExploded(_ k: Int) -> Int { b &* k &+ 5 }
}
extension Node {
  // self owned->guaranteed -> thin: k in x0, self in x1. returns v+k
  @inline(never) __consuming func consumeSelf(_ k: Int) -> Int { v &+ k }
}

// existential specializer: Arg[0] = Existential To Protocol Constrained Generic
@inline(never) func useShape(_ s: Shape, _ k: Int) -> Int { s.area() &+ k }
struct Sq: Shape { var s: Int; func area() -> Int { s &* s } }

public func driveA(_ x: Int, _ y: Int, _ z: Int) -> Int {
  var r = deadMid(x, y, z)
  r &+= explodeOne(Trio(a: x, b: y, c: z), 9)
  r &+= Trio(a: z, b: x, c: y).selfExploded(13)
  r &+= Node().consumeSelf(x)
  r &+= useShape(Sq(s: x), y)
  return r
}
