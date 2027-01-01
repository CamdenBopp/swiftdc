// Probe 7: context shapes the first probe did not have.
public final class Meter { public var n: Int = 7; public var m: Int = 9; public init() {} }
public struct Acc { public var a: Int; public var b: Int }
@inline(never) public func apply(_ f: (Int) -> Int, _ x: Int) -> Int { f(x) }
@inline(never) public func run(_ f: () -> Void) { f() }

// A noescape closure: the context is on the stack and has no metadata.
// True: 5 * k - j.
@inline(never) public func useNoEscape(_ k: Int, _ j: Int) -> Int { apply({ $0 &* k &- j }, 5) }
// A generic box: swift_allocBox returns the box in x0 and the value's address in x1.
@inline(never) public func makeGenBox<T>(_ v: T) -> () -> T { var c = v; return { c } }
// An inout capture: the context holds the address of x. True: x += k.
@inline(never) public func bump(_ x: inout Int, _ k: Int) { run { x &+= k } }
// A struct captured by value: a at +0x10, b at +0x18. True: a - b.
extension Acc { @inline(never) public func make() -> () -> Int { { a &- b } } }
// self and a word: Meter at +0x10, k at +0x18. True: n + k.
extension Meter { @inline(never) public func make(_ k: Int) -> () -> Int { { self.n &+ k } } }
// A weak capture: the context holds a weak reference at +0x10. True: m?.n ?? -1.
@inline(never) public func makeWeak(_ m: Meter) -> () -> Int { { [weak m] in m?.n ?? -1 } }
// An unowned capture: the context IS the object (one refcounted pointer). True: m.m.
@inline(never) public func makeUnowned(_ m: Meter) -> () -> Int { { [unowned m] in m.m } }
// One array capture: the context is the array's own buffer. True: a.count (at +0x10 of the buffer).
@inline(never) public func makeArr(_ a: [Int]) -> () -> Int { { a.count } }
// A closure and a word: fn at +0x10, its context at +0x18, k at +0x20. True: f(k).
@inline(never) public func makeNested(_ f: @escaping (Int) -> Int, _ k: Int) -> () -> Int { { f(k) } }
// A formal in a float register and captures in both banks. True: x * d + Double(i).
@inline(never) public func makeFP(_ d: Double, _ i: Int) -> (Double) -> Double { { x in x * d + Double(i) } }
// Only a generic binding, no capture: T's metadata at +0x10.
@inline(never) public func makeMeta<T>(_ t: T.Type) -> () -> Bool { { T.self == Int.self } }
// A result returned through x8. True: Acc(a: k, b: k + 1) padded to five words.
public struct Five { public var a, b, c, d, e: Int }
@inline(never) public func makeFive(_ k: Int) -> () -> Five { { Five(a: k, b: k &+ 1, c: 3, d: 4, e: 5) } }
// A throwing closure with one capture and a formal. True: throws when x > k, else x - k.
public enum Refused: Error { case tooLarge }
@inline(never) public func makeThrowing(_ k: Int) -> (Int) throws -> Int { { x in if x > k { throw Refused.tooLarge }; return x &- k } }
