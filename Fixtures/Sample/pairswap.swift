// A pair store whose second value is what its first target held.
//
// swapF: `let t = x.a; x.a = x.b; x.b = t`. At -O both fields are loaded
// and then written by one `stp x8, x20, [x19, #0x10]`: a swap.
//
// setBoth: `x.a = v; x.b = v &+ 1`. Neither value reads a field.
public final class P { public var a = 1; public var b = 2; public init() {} }
public func swapF(_ x: P) { let t = x.a; x.a = x.b; x.b = t }
public func setBoth(_ x: P, _ v: Int) { x.a = v; x.b = v &+ 1 }
