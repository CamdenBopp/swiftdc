// Probe 7: `global op= call()`. The value stored is the call's result
// combined with the global's old value, computed into x0.
var total = 0
public struct S { public static var sum = 0 }
@inline(never) public func f(_ x: Int) -> Int { return x &* 3 &+ 1 }
public func addCall(_ x: Int) { total = total &+ f(x) }        // total + f(x)
public func subCall(_ x: Int) { total = f(x) &- total }        // f(x) - total
public func xorStatic(_ x: Int) { S.sum ^= f(x) }              // sum ^ f(x)
public func plain(_ x: Int) { total = f(x) }                   // f(x): here x0 is the result
