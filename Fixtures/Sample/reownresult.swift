// A function signature specialization that only changes its result's
// ownership: `<Return = Owned To Guaranteed>` (mangled `Tf4n_g`). Its
// parameters are its original's, in the same registers; only the caller
// now retains the result (FunctionSignatureOpts, OwnedToGuaranteed on the
// return value).
//
// keep: returns its closure unchanged. The clone's body is a lone `ret`:
// the closure's two words arrive in x0 and x1 and leave there. A call to it
// passes both.
// getNext: returns a.next. The clone takes a in x0 and loads `[x0 + 0x18]`.
public final class Obj { public var v = 0; public init() {} }
public final class Node { public var v = 0; public var next: Node?; public init() {} }
@inline(never) public func keep(_ f: @escaping () -> Int) -> () -> Int { f }
@inline(never) public func capture(_ o: Obj) -> () -> Int { keep { o.v } }
@inline(never) public func getNext(_ a: Node) -> Node? { a.next }
