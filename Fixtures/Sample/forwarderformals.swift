// A call to a partial-apply forwarder takes the closure's formals only:
// the captures and generic bindings come from the context in x20. At -Osize
// `callIt` is `bl make; mov x20, x1; bl <forwarder>`, and the forwarder
// begins `ldp x0, x1, [x20, #0x10]`, overwriting the x0 `make` left.
// True behaviour: callIt calls the closure with no argument; callAdd
// passes 5 to the `(Int) -> Int` closure.
public protocol P { func p() -> Int }
public struct S: P { public var v: Int; public init(v: Int) { self.v = v }; public func p() -> Int { v } }
@inline(never) public func make<T: P>(_ t: T) -> () -> Int { { t.p() } }
@inline(never) public func makeAdd<T: P>(_ t: T) -> (Int) -> Int { { t.p() &+ $0 } }
@inline(never) public func callIt<T: P>(_ t: T) -> Int { let f = make(t); return f() }
@inline(never) public func callAdd<T: P>(_ t: T) -> Int { let f = makeAdd(t); return f(5) }
