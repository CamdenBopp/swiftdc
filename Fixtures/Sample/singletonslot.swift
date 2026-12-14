// A one-case enum has no value to pass: it takes no register, and the
// parameters after it sit where they would without it. Built with library
// evolution it is resilient and is passed by address, one register.
//
// True behaviour: callTake(a, b) is a * 7 - b + 1; callMix(x, y) is
// x * 3 - y + 1; callTail(a, b) is a * 5 + b + 2; callInout(a, b) is
// a * 11 - b + 3; callOptional(a, b) is a * 13 - b + 4.
public enum Only { case only }

// A one-case enum takes no register: a in x0, b in x1.
@inline(never) public func take(_ a: Int, _ o: Only, _ b: Int) -> Int { a &* 7 &- b }
@inline(never) public func callTake(_ a: Int, _ b: Int) -> Int { take(a, .only, b) &+ 1 }

// Between two floating-point scalars: x in d0, y in d1.
@inline(never) public func mix(_ x: Double, _ o: Only, _ y: Double) -> Double { x * 3 - y }
@inline(never) public func callMix(_ x: Double, _ y: Double) -> Double { mix(x, .only, y) + 1 }

// Last, after two formals.
@inline(never) public func tail(_ a: Int, _ b: Int, _ o: Only) -> Int { a &* 5 &+ b }
@inline(never) public func callTail(_ a: Int, _ b: Int) -> Int { tail(a, b, .only) &+ 2 }

// Negatives. An `inout` one is its address, one register. An Optional of
// one has a case of its own to carry, one byte.
@inline(never) public func viaInout(_ a: Int, _ o: inout Only, _ b: Int) -> Int { a &* 11 &- b }
@inline(never) public func callInout(_ a: Int, _ b: Int) -> Int { var o = Only.only; return viaInout(a, &o, b) &+ 3 }
@inline(never) public func viaOptional(_ a: Int, _ o: Only?, _ b: Int) -> Int { (o == nil ? a : a &* 13) &- b }
@inline(never) public func callOptional(_ a: Int, _ b: Int) -> Int { viaOptional(a, .only, b) &+ 4 }
