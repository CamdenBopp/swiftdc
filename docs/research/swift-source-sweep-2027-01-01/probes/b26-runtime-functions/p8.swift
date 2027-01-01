// Probe 8: opaque result types looked up at run time (a dynamic function's
// `some P`): swift_getOpaqueTypeMetadata2 / swift_getOpaqueTypeConformance2
// take (request,) arguments, descriptor, index, and IRGen passes undef for
// `arguments` when the opaque declaration has no generic parameters.
public protocol P { func v() -> Int }
extension Int: P { public func v() -> Int { self } }
public dynamic func make() -> some P { 7 }
// true behaviour: returns make().v(); a and b are unused.
@inline(never) public func useOpaque(_ a: Int, _ b: Int) -> Int { make().v() }
@inline(never) public func opaqueType(_ a: Int, _ b: Int) -> Any.Type { type(of: make()) }
