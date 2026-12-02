// Built as modules named M, P3 and A: a module name that is one capital
// letter, with or without digits, prints like a generic parameter. Each
// reader below reads one register of a result that is several registers
// or one field, so the call is never the value read.
public struct Pair { public var a: Int; public var b: Int }
public struct DoubleInt { public var a: Double; public var b: Int }
public struct Wrap { public var a: Int }
public enum Choice { case one(Int), two(Int, Int) }
public protocol HasPair { associatedtype Pair; var pair: Pair { get } }
public struct Holder: HasPair { public var pair: Int }
var g = 0
// Pair(a: x + 100, b: y + 200), in x0 and x1.
@inline(never) public func makePair(_ x: Int, _ y: Int) -> Pair { g &+= 1; return Pair(a: x &+ 100, b: y &+ 200) }
// DoubleInt(a: y, b: x + 100): a in d0, b in x0.
@inline(never) public func makeDI(_ x: Int, _ y: Double) -> DoubleInt { g &+= 4; return DoubleInt(a: y, b: x &+ 100) }
// Wrap(a: x + 7), whose one field is x0.
@inline(never) public func makeWrap(_ x: Int) -> Wrap { g &+= 2; return Wrap(a: x &+ 7) }
// .two(x, x + 1) or .one(x): payload words and a tag.
@inline(never) public func makeChoice(_ x: Int) -> Choice { g &+= 16; return x > 0 ? .two(x, x &+ 1) : .one(x) }
// The result is the parameter's associated type. In module A it prints
// `A.Pair`, the name of the struct above: the two readings disagree.
@inline(never) public func proj<T: HasPair>(_ t: T) -> T.Pair { g &+= 8; return t.pair }
// makePair(x, 1).a + 5
@inline(never) public func pairFirst(_ x: Int) -> Int { return makePair(x, 1).a &+ 5 }
// makeDI(x, 1.5).b + 5
@inline(never) public func diSecond(_ x: Int) -> Int { return makeDI(x, 1.5).b &+ 5 }
// makeDI(x, 1.5).a + 5
@inline(never) public func diFirst(_ x: Int) -> Double { return makeDI(x, 1.5).a + 5 }
// makeWrap(x).a + 5
@inline(never) public func wrapOnly(_ x: Int) -> Int { return makeWrap(x).a &+ 5 }
// 11 when makePair(x, 1).a > 3, else 22
@inline(never) public func branchOnPairFirst(_ x: Int) -> Int { if makePair(x, 1).a > 3 { return 11 }; return 22 }
// The first payload word of makeChoice(x), plus 5, for either case.
@inline(never) public func choiceFirst(_ x: Int) -> Int {
    switch makeChoice(x) { case .one(let v): return v &+ 5; case .two(let v, _): return v &+ 5 }
}
// proj(Holder(pair: x)) + 5
@inline(never) public func projected(_ x: Int) -> Int { return proj(Holder(pair: x)) &+ 5 }
