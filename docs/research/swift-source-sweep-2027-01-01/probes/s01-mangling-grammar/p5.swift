// Probe 5: raw identifiers, reabstraction thunks, members of local types, non-ASCII names.
// raw identifier (SE-0451) holding an arrow and parentheses. True behaviour: n*5 (n is the second formal, in x0).
@inline(never) public func `ratio -> scaled (by five)`(_ d: Double, _ n: Int) -> Int { n &* 5 }
@inline(never) public func plainRatio(_ d: Double, _ n: Int) -> Int { n &* 5 }
@inline(never) public func useRaw(_ n: Int) -> Int { `ratio -> scaled (by five)`(1.5, n) &+ plainRatio(1.5, n) }

// reabstraction thunk from a direct (Double, Int) -> Int to the generic convention.
// The thunk takes x0 = &Double, x1 = &Int, x8 = &result, x20 = the closure context.
@inline(never) public func apply2<A, B, R>(_ a: A, _ b: B, _ f: (A, B) -> R) -> R { f(a, b) }
@inline(never) public func mix(_ d: Double, _ n: Int) -> Int { n &* 3 &+ Int(d) }
@inline(never) public func useThunk(_ n: Int) -> Int { apply2(2.5, n, mix) }

// members of a type declared inside a function. True behaviour of total(): a + b*2.
public protocol Totalling { func total() -> Int }
@inline(never) public func makeLocal(_ x: Int, flag: Bool) -> any Totalling {
  struct Pair: Totalling { var a: Int; var b: Int
    @inline(never) func total() -> Int { a &+ b &* 2 }
    @inline(never) mutating func bump(_ k: Int) { b &+= k }
  }
  final class Cell: Totalling { var v: Int; init(_ v: Int) { self.v = v }
    @inline(never) func total() -> Int { v &* 7 }
  }
  var p = Pair(a: x, b: 1); p.bump(x)
  return flag ? p : Cell(x)
}

// non-ASCII identifiers and operator
infix operator ≈ : ComparisonPrecedence
public struct Größe { public var länge: Int
  @inline(never) public func verdoppeln(_ k: Int) -> Int { länge &* 2 &+ k }
  @inline(never) public static func ≈ (l: Größe, r: Größe) -> Bool { l.länge == r.länge }
}
@inline(never) public func useG(_ g: Größe) -> Int { g.verdoppeln(3) &+ ((g ≈ g) ? 1 : 0) }
