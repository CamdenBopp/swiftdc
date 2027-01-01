// Probe 3: names that print another entity's signature.
import Distributed

// vtable thunk: base takes T by address (x0), k in x1. Override takes Double in d0, k in x0.
open class B<T> { public init() {}; open func f(_ x: T, _ k: Int) -> Int { k } }
public final class D: B<Double> {
    @inline(never) public override func f(_ x: Double, _ k: Int) -> Int { Int(x) &+ k }
}
// vtable thunk: base (Int, Int) -> Int?; override (Int?, Int) -> Int
open class B2 { public init() {}; open func g(_ x: Int, _ k: Int) -> Int? { k } }
public final class D2: B2 {
    @inline(never) public override func g(_ x: Int?, _ k: Int) -> Int { k &- (x ?? 0) }
}

// method key paths (SE-0479)
public struct S {
    var a: Int
    // returns y - x + a
    @inline(never) func m(_ x: Int, _ y: Int) -> Int { y &- x &+ a }
}

// distributed thunk: async throws whatever the method says
distributed actor DA {
    typealias ActorSystem = LocalTestingDistributedActorSystem
    // returns y - x
    distributed func df(_ x: Int, _ y: Int) -> Int { y &- x }
}

// dynamic replacement
public dynamic func dyn(_ x: Int, _ y: Int) -> Int { y &- x }

// method of a local type: returns y - x + q
@inline(never) public func loc(_ a: Int, _ b: Int) -> Int {
    struct L { var q: Int; @inline(never) func lm(_ x: Int, _ y: Int) -> Int { y &- x &+ q } }
    return L(q: a).lm(b, a)
}
// generic call of an operator whose name has a non-leading angle
@inline(never) public func sh<T: FixedWidthInteger>(_ a: T, _ b: T) -> T { a &>> b }
// shifted argument before plain ones, then generic plumbing
@inline(never) public func g3<T>(_ a: Int, _ b: Int, _ t: T) -> Int { a &- b }
@inline(never) public func callG3(_ x: Int, _ y: Int) -> Int { g3(x << 3, y, 5 as UInt8) }
