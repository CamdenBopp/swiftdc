// Probe 7: observers, a context-generic tuple result in the standard library,
// a generic operator whose name opens with an angle.
infix operator <> : AdditionPrecedence

public final class O7 {
    var hits = 0
    var last = 0
    // willSet: last = newValue + hits.  didSet: hits = oldValue - x.
    public var x: Int = 0 {
        willSet { last = newValue &+ hits }
        didSet { hits = oldValue &- x }
    }
    public init() {}
}
public struct K7: Hashable { var a: Int; var b: String }
// s.insert(k).inserted: Set.insert returns (inserted: Bool, memberAfterInsert: K7)
@inline(never) public func ins(_ s: inout Set<K7>, _ k: K7) -> Bool { s.insert(k).inserted }
// d.remove(at: i).value
@inline(never) public func rem(_ d: inout [K7: Int], _ i: Dictionary<K7, Int>.Index) -> Int { d.remove(at: i).value }

// generic operator: returns l + r
@inline(never) public func <> <A: BinaryInteger>(l: A, r: A) -> A { l + r }
// (a <> b) with UInt8
@inline(never) public func useOp(_ a: UInt8, _ b: UInt8) -> UInt8 { a <> b }

public struct U7 {
    var s: Int
    @inline(never) public init(größe: Int) { s = größe &+ 1 }
    @inline(never) public init(_ x: Int) { s = x &- 1 }
}
// U7(größe: a).s + U7(b).s
@inline(never) public func mkU7(_ a: Int, _ b: Int) -> Int { U7(größe: a).s &+ U7(b).s }
