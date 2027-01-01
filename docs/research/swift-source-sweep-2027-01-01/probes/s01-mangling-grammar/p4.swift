// Probe 4: effects the mangled name of an accessor does not carry, and operator names with an inner angle.
precedencegroup Pipe { associativity: left }
infix operator |> : Pipe
infix operator &>>> : Pipe

public enum E: Error { case bad, worse }
public var gate = 3

public struct Box { public var n: Int
  // true behaviour: throws E.bad when n < 0, else n*7
  public var checked: Int { @inline(never) get throws { if n < 0 { throw E.bad }; return n &* 7 } }
  public var typed: Int { @inline(never) get throws(E) { if n < 0 { throw .worse }; return n &* 9 } }
  public var slow: Int { @inline(never) get async { await Task.yield(); return n &* 11 } }
  public subscript(i: Int) -> Int { @inline(never) get throws { if i < 0 { throw E.bad }; return n &+ i } }
}
// true behaviour: returns b.checked + 1, or -1 when the getter throws
@inline(never) public func useChecked(_ b: Box) -> Int { do { return try b.checked &+ 1 } catch { return -1 } }
@inline(never) public func useTyped(_ b: Box) -> Int { do { return try b.typed &+ 1 } catch { return -2 } }
@inline(never) public func useSub(_ b: Box, _ i: Int) -> Int { do { return try b[i] &+ 1 } catch { return -3 } }
@inline(never) public func useSlow(_ b: Box) async -> Int { await b.slow &+ 1 }

// generic pipe: the text's first depth-0 arrow is inside the parameter list once `|>` closes an angle
@inline(never) public func |> <A, B>(x: A, f: (A) -> B) -> B { f(x) }
@inline(never) public func usePipe(_ x: Int) -> Int { x |> { $0 &* 13 } }

public struct W { public var a: Double; public var b: Int
  // true behaviour: l.b shifted by r.b, a ignored
  @inline(never) public static func &>>> (l: W, r: W) -> Int { l.b &>> r.b }
  @inline(never) public static func shr(l: W, r: W) -> Int { l.b &>> r.b }
}
@inline(never) public func useW(_ p: W, _ q: W) -> Int { (p &>>> q) &+ W.shr(l: p, r: q) }
