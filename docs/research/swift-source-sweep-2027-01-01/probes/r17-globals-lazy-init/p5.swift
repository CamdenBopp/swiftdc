// Probe 5: object literals (static objects), reads of globals inside
// expressions and conditions, stores into a statically initialized object.
public final class Box { public var v = 3; public var w = 4; public init() {} }
public struct S { public static let shared = Box() }
var gInt = 5
var flag = false
public let table: [UInt8] = [1, 2, 3, 4]
public let names = ["alpha", "beta"]

public func lit() -> [Int] { return [11, 22, 33] }
public func tableAt(_ i: Int) -> UInt8 { return table[i] }
public func tableCount() -> Int { return table.count }
public func sharedV() -> Int { return S.shared.v }
public func setSharedV(_ x: Int) { S.shared.w = x }
public func getShared() -> Box { return S.shared }
public func gIntPlus(_ x: Int) -> Int { return gInt &+ x }
public func setThenGet(_ x: Int) -> Int { gInt = x; return gInt }
public func isFive() -> Bool { return gInt == 5 }
public func branchOnGlobal(_ x: Int) -> Int { if flag { return x &+ 1 } else { return x &- 1 } }
public func loopToGlobal() -> Int { var s = 0; var i = 0; while i < gInt { s = s &+ i; i = i &+ 1 }; return s }
@inline(never) public func sink(_ x: Int) {}
public func passGlobal() { sink(gInt) }
