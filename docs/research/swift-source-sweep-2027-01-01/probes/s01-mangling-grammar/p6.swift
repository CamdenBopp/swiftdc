// Probe 6: results the printed name does not spell: `some`, a thin metatype, an empty struct.
public protocol Totalling { func total() -> Int }
public struct Pair: Totalling { public var a: Int; public var b: Int; public func total() -> Int { a &+ b } }
public struct Empty { public init() {} }
extension Double: Totalling { public func total() -> Int { 1 } }

// underlying type Double: the result is d0 = Double(n) * 1.5; x0 is left holding n.
@inline(never) public func makeD(_ n: Int) -> some Totalling { Double(n) * 1.5 }
// underlying type Pair: x0 = n + 1, x1 = 2
@inline(never) public func makeP(_ n: Int) -> some Totalling { Pair(a: n &+ 1, b: 2) }
public struct View1 { public var k: Int
  public var body: some Totalling { @inline(never) get { Double(k) * 2.5 } }
}
@inline(never) public func useSome(_ n: Int) -> Int { makeD(n).total() &+ makeP(n).total() &+ View1(k: n).body.total() }

// a thin metatype and an empty struct take no register: both bodies are a bare `ret`, x0 still holds n.
@inline(never) public func pickType(_ n: Int) -> Pair.Type { Pair.self }
@inline(never) public func pickEmpty(_ n: Int) -> Empty { Empty() }
// n is in x0: the thin metatype and the empty value before it take no register.
@inline(never) public func afterThin(_ t: Pair.Type, _ e: Empty, _ n: Int) -> Int { n &* 3 }
@inline(never) public func useThin(_ n: Int) -> Int { _ = pickType(n); _ = pickEmpty(n); return afterThin(Pair.self, Empty(), n) }
