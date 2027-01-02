// A generic specialization of an existential-to-generic clone.
//
// At -O and -Osize the existential specializer clones a function that takes
// `any P` into a generic one (`function signature specialization <Arg[n] =
// Existential To Protocol Constrained Generic> of …`), and the generic
// specializer then clones that for the concrete type a caller passes
// (`generic specialization <T> of function signature specialization <…> of
// …`). Both print the original's signature, `(ExistClone.Shape, Swift.Int,
// Swift.Int)`, but the second takes the concrete value where the existential
// was: two words for Rect, one register and no witness table for the class
// Ob. Every formal after it is in another register than the printed list
// places it. -Onone makes neither clone.
//
// `area`'s <Rect> clone: s.w in x0, s.h in x1, k in x2, j in x3.
//   `cmp x2, #0x65; b.lt`: taken iff k < 101 (k is the second formal)
//   taken: returns s.w * s.h + k (`madd x0, x1, x0, x2`)
//   else:  returns sink(j) (`mov x0, x3; b sink`)
//
// `late`'s <Ob> clone: k in x0, the Ob in x1, j in x2, m in x3.
//   calls mark(m) with x3, then mark2(j) with x2, then returns o.w + k.
//
// `twice`'s <Rect> clone is a generic specialization of an ordinary generic
// function, whose substituted signature the symbol proves: s.w in x0, s.h
// in x1, k in x2, and it returns s.w * s.h + k + k. Its seeds stand.

public protocol Shape { func area() -> Int }
public protocol Obj: AnyObject { func poke(_ k: Int) -> Int }

struct Rect: Shape {
    var w: Int
    var h: Int
    func area() -> Int { w &* h }
}

public final class Ob: Obj {
    public var w: Int = 3
    public init() {}
    public func poke(_ k: Int) -> Int { w &+ k }
}

public var total = 0
public var total2 = 0

@inline(never) func sink(_ j: Int) -> Int { j &* 31 }
@inline(never) public func mark(_ v: Int) { total &+= v }
@inline(never) public func mark2(_ v: Int) { total2 &+= v }

@inline(never) func area(_ s: any Shape, _ k: Int, _ j: Int) -> Int {
    if k > 100 { return sink(j) }
    return s.area() &+ k
}

public func driveArea(_ a: Int, _ b: Int) -> Int {
    area(Rect(w: a, h: b), 5, b) &+ area(Rect(w: b, h: a), a, 9)
}

@inline(never) public func late(_ k: Int, _ o: any Obj, _ j: Int, _ m: Int) -> Int {
    mark(m)
    mark2(j)
    return o.poke(k)
}

@inline(never) public func driveLate(_ o: Ob, _ k: Int, _ j: Int, _ m: Int) -> Int {
    late(k, o, j, m)
}

@inline(never) func twice<T: Shape>(_ s: T, _ k: Int) -> Int { s.area() &+ k &+ k }

public func driveTwice(_ a: Int, _ b: Int) -> Int {
    twice(Rect(w: a, h: b), b)
}
