// Probe 1: entity kinds whose printed name carries another entity's arrow.
precedencegroup Pipe { associativity: left }
infix operator |> : Pipe
infix operator ~~> : Pipe

// `|>`: the `>` after `|` in the printed operator name.
@inline(never) public func |> (lhs: Int, rhs: (Int) -> Int) -> Int { rhs(lhs) &+ 1 }
@inline(never) public func ~~> (lhs: Double, rhs: Int) -> Int { Int(lhs) &+ rhs }

public struct V { public var a: Int; public var b: Int
  @inline(never) public static func |> (l: V, r: V) -> Bool { l.a < r.b }
}

// default argument generator: takes nothing, returns the String.
@inline(never) public func greet(_ n: Int, _ x: Double, tag: String = String(repeating: "ab", count: 3)) -> Int { n &+ tag.count &+ Int(x) }
@inline(never) public func callGreet(_ n: Int) -> Int { greet(n, 2.5) }

@propertyWrapper public struct Clamp { public var wrappedValue: Int
  public var projectedValue: Clamp { self }
  public init(wrappedValue: Int) { self.wrappedValue = wrappedValue < 0 ? 0 : wrappedValue }
  public init(projectedValue: Clamp) { self = projectedValue }
}
// wrapped parameter: "property wrapper backing initializer of x #1 in M.wrapped(x:y:) -> Double"
@inline(never) public func wrapped(@Clamp x: Int, y: Double) -> Double { Double(x) + y }
@inline(never) public func callWrapped(_ v: Int) -> Double { wrapped(x: v, y: 1.5) }
@inline(never) public func callWrappedP(_ v: Clamp) -> Double { wrapped($x: v, y: 1.5) }

// raw identifier (SE-0451)
@inline(never) public func `add -> two (numbers)`(_ a: Int) -> Int { a &+ 2 }
@inline(never) public func callRaw(_ a: Int) -> Int { `add -> two (numbers)`(a) }

// reabstraction thunk
@inline(never) public func gen<T>(_ t: T, _ f: (T) -> T) -> T { f(t) }
@inline(never) public func callGen(_ a: Int) -> Int { gen(a) { $0 &* 3 } }

// local types in a function with an arrow: outlined helpers and witnesses named after it
public protocol Q { func q() -> Int }
public final class K { var v = 1 }
@inline(never) public func localTypes(_ n: Int, flag: Bool) -> Double {
  struct L { var a: Any; var k: K; var k2: K; var k3: K; var k4: K; var k5: K }
  enum E { case a(K, K), b(String), c }
  let k = K()
  var l = L(a: n, k: k, k2: k, k3: k, k4: k, k5: k)
  let m = L(a: flag, k: k, k2: k, k3: k, k4: k, k5: k)
  if flag { l = m }
  var e = E.a(k, k)
  if n > 3 { e = .b("x") }
  let arr = [l, m, l]
  let es = [e, e]
  return Double(arr.count &+ es.count)
}

// method key path (6.2)
public struct S { public var x: Int
  public func twice(_ k: Int) -> Int { x &* 2 &+ k }
  public subscript(i: Int) -> Int { x &+ i }
}
@inline(never) public func kp() -> Any { (\S.x, \S.[3]) }
