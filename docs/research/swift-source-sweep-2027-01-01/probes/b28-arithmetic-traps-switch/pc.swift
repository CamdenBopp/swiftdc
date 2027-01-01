// Probe C: bounds checks, unwraps, preconditions, fatalError, loops with checks. Own code.
public final class Box { public var v: Int = 0; public var next: Box? ; public init() {} }
public enum E3 { case a, b, c }
@inline(never) public func idx(_ xs: [Int], _ i: Int) -> Int { xs[i] }
@inline(never) public func idx2(_ xs: [Int], _ i: Int) -> Int { xs[i] + xs[i + 1] }
@inline(never) public func first(_ xs: [Int]) -> Int { xs.first! }
@inline(never) public func unwrapI(_ x: Int?) -> Int { x! }
@inline(never) public func unwrapBox(_ x: Box?) -> Int { x!.v }
@inline(never) public func unwrapChain(_ x: Box) -> Int { x.next!.next!.v }
@inline(never) public func pre(_ a: Int) -> Int { precondition(a > 3); return a }
@inline(never) public func preMsg(_ a: Int) -> Int { precondition(a > 3, "too small"); return a }
@inline(never) public func fatal(_ a: Int) -> Int { if a == 7 { fatalError("seven") }; return a }
@inline(never) public func fatalNoMsg(_ a: Int) -> Int { if a == 7 { fatalError() }; return a }
@inline(never) public func asrt(_ a: Int) -> Int { assert(a != 9, "nine"); return a }
@inline(never) public func rangeMk(_ a: Int, _ b: Int) -> Int { (a..<b).count }
@inline(never) public func closedMk(_ a: Int, _ b: Int) -> Int { var s = 0; for i in a...b { s &+= i }; return s }
@inline(never) public func sumIdx(_ xs: [Int], _ n: Int) -> Int { var s = 0; for i in 0..<n { s += xs[i] }; return s }
@inline(never) public func sumUnchecked(_ xs: [Int]) -> Int { var s = 0; for x in xs { s &+= x }; return s }
@inline(never) public func countUp(_ n: UInt) -> UInt { var s: UInt = 0; var i: UInt = 0; while i < n { s += i; i += 1 }; return s }
@inline(never) public func setAt(_ xs: inout [Int], _ i: Int, _ v: Int) { xs[i] = v }
@inline(never) public func castBox(_ x: AnyObject) -> Box { x as! Box }
@inline(never) public func dictGet(_ d: [Int: Int], _ k: Int) -> Int { d[k]! }
@inline(never) public func unreach(_ e: E3) -> Int { switch e { case .a: return 1; case .b: return 2; case .c: fatalError("no c") } }
@inline(never) public func strideSum(_ n: Int, _ by: Int) -> Int { var s = 0; for i in stride(from: 0, to: n, by: by) { s &+= i }; return s }
@inline(never) public func ptrLoad(_ p: UnsafePointer<Int>?, _ i: Int) -> Int { p![i] }
@inline(never) public func two(_ a: Int, _ b: Int) -> Int { precondition(a >= 0 && b < 10, "range"); return a &+ b }
@inline(never) public func guardTrap(_ a: Int, _ b: Int) -> Int { guard a < b else { preconditionFailure("order") }; return b - a }
@inline(never) public func u8idx(_ xs: [UInt8], _ i: UInt8) -> UInt8 { xs[Int(i)] &+ 1 }
@inline(never) public func checkedLoop(_ n: Int) -> Int { var s = 1; for _ in 0..<n { s *= 3 }; return s }
