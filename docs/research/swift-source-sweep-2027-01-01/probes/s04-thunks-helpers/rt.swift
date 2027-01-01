// Probe B: reabstraction thunks and protocol witness thunks (own code).
public struct Big { public var a: Int, b: Int, c: Int, d: Int, e: Int }
public struct E: Error {}
@inline(never) public func sinkGen<T>(_ f: (T) -> T, _ x: T) -> T { f(x) }
@inline(never) public func sinkGen2<T, U>(_ f: (T, Int) -> U, _ x: T) -> U { f(x, 9) }
@inline(never) public func sinkGenThrow<T>(_ f: (T) throws -> T, _ x: T) -> T? { try? f(x) }
@inline(never) public func sinkOpt(_ f: (Int?) -> Int?) -> Int? { f(3) }
@inline(never) public func mk(_ k: Int) -> (Int) -> Int { { $0 &+ k } }
@inline(never) public func mk2(_ k: Int) -> (Double, Int) -> Int { { Int($0) &+ $1 &+ k } }
@inline(never) public func mkT(_ k: Int) -> (Int) throws -> Int { { if $0 == k { throw E() }; return $0 } }
@inline(never) public func mkS(_ k: Int) -> (String, Int) -> Big { { Big(a: $0.utf8.count, b: $1, c: k, d: k, e: k) } }
// (Int)->Int to (T)->T : thunk takes x0=&result? indirect formals, fn, ctx
public func reA(_ k: Int) -> Int { let f = mk(k); return sinkGen(f, 4) }
// (Double,Int)->Int to (T,Int)->U
public func reB(_ k: Int) -> Int { let f = mk2(k); return sinkGen2(f, 1.5) }
// throwing
public func reC(_ k: Int) -> Int? { let f = mkT(k); return sinkGenThrow(f, 4) }
// (String,Int)->Big to (T,Int)->U
public func reD(_ k: Int) -> Big { let f = mkS(k); return sinkGen2(f, "abcdefghijklmnopqrstuvwxyz") }
// generic to concrete, the other direction
@inline(never) public func ident<T>(_ t: T) -> (T) -> T { { _ in t } }
public func reE(_ k: Int) -> Int { let f: (Int) -> Int = ident(k); return f(7) }
// (Int)->Int converted to (Int?)->Int?
public func reF(_ k: Int) -> Int? { let f = mk(k); return sinkOpt { $0.map(f) } }

public protocol Shape {
  func area(_ scale: Int) -> Int
  func name(_ prefix: String, _ n: Int) -> String
  func mix(_ d: Double, _ n: Int) -> Double
  func big(_ n: Int) -> Big
  func risky(_ n: Int) throws -> Int
  static func make(_ n: Int) -> Self
  func same(_ o: Self, _ n: Int) -> Bool
  var side: Int { get set }
  mutating func grow(_ n: Int)
}
public struct Sq: Shape {
  public var side: Int
  @inline(never) public func area(_ scale: Int) -> Int { side &* side &* scale }
  @inline(never) public func name(_ prefix: String, _ n: Int) -> String { prefix + String(n &+ side) }
  @inline(never) public func mix(_ d: Double, _ n: Int) -> Double { d * Double(n &+ side) }
  @inline(never) public func big(_ n: Int) -> Big { Big(a: n, b: side, c: 0, d: 0, e: 0) }
  @inline(never) public func risky(_ n: Int) throws -> Int { if n == side { throw E() }; return n }
  @inline(never) public static func make(_ n: Int) -> Sq { Sq(side: n) }
  @inline(never) public func same(_ o: Sq, _ n: Int) -> Bool { o.side == side &+ n }
  @inline(never) public mutating func grow(_ n: Int) { side &+= n }
}
public final class Ci: Shape {
  public var side: Int = 1
  public init() {}
  @inline(never) public func area(_ scale: Int) -> Int { side &* scale }
  @inline(never) public func name(_ prefix: String, _ n: Int) -> String { prefix }
  @inline(never) public func mix(_ d: Double, _ n: Int) -> Double { d }
  @inline(never) public func big(_ n: Int) -> Big { Big(a: n, b: side, c: 0, d: 0, e: 0) }
  @inline(never) public func risky(_ n: Int) throws -> Int { n }
  @inline(never) public static func make(_ n: Int) -> Ci { Ci() }
  @inline(never) public func same(_ o: Ci, _ n: Int) -> Bool { o === self }
  @inline(never) public func grow(_ n: Int) { side &+= n }
}
@inline(never) public func useShape<T: Shape>(_ t: T, _ n: Int) -> Int {
  var u = T.make(n); u.grow(n)
  return t.area(n) &+ t.name("p", n).utf8.count &+ Int(t.mix(2.5, n)) &+ t.big(n).a &+ ((try? t.risky(n)) ?? 0) &+ (t.same(u, n) ? 1 : 0) &+ u.side
}
@inline(never) public func useAny(_ t: any Shape, _ n: Int) -> Int { t.area(n) &+ Int(t.mix(2.5, n)) }
