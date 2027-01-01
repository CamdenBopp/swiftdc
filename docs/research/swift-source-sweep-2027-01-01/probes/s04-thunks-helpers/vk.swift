// Probe 6: vtable thunks, key path accessor thunks, outlined enum copy/consume, global init (own code).
open class Base<T> {
  public init() {}
  open func take(_ t: T, _ n: Int) -> Int { n }
  open func make(_ n: Int) -> Base<T>? { nil }
}
public final class Der: Base<Int> {
  public var k = 5
  @inline(never) public override func take(_ t: Int, _ n: Int) -> Int { t &+ n &+ k }
  @inline(never) public override func make(_ n: Int) -> Der { self }
}
@inline(never) public func useBase<T>(_ b: Base<T>, _ t: T) -> Int { b.take(t, 7) &+ (b.make(1) == nil ? 0 : 1) }
public struct S { public var a: Int; public var b: Int
  public var sum: Int { get { a &+ b } set { a = newValue &- b } }
  public subscript(i: Int, j: Int) -> Int { a &* i &+ j }
}
@inline(never) public func kpGet() -> KeyPath<S, Int> { \S.sum }
@inline(never) public func kpSet() -> WritableKeyPath<S, Int> { \S.sum }
@inline(never) public func kpSub(_ i: Int) -> KeyPath<S, Int> { \S.[i, 9] }
public enum E { case s(String), i(Int), b(Base<Int>), none }
@inline(never) public func sinkE(_ e: E) {}
@inline(never) public func dupE(_ e: E) -> (E, E) { sinkE(e); return (e, e) }
public struct W { public var e: E; public var n: Int }
@inline(never) public func setE(_ w: inout W, _ e: E) { w.e = e }
public var table: [Int] = { var a = [Int](); a.append(11); return a }()
@inline(never) public func readTable(_ i: Int) -> Int { table[i] }
