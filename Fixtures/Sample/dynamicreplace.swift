// A `dynamic` member's own entry is a replacement thunk:
// `bl swift_getFunctionReplacement; cbz x0, original; br x0`. The body
// after `cbz` is only the original implementation; a library loaded later
// can install a replacement (`@_dynamicReplacement(for:)`) that `br x0`
// reaches with every argument register, x20 included, still as the caller
// set it. So an original body that ignores `self` proves nothing about the
// call: with `value_r() -> Int { x &* 10 }` installed, `callerHolder`
// returns 40 for `Holder(4)`, and 17 without it. True renders keep the
// receiver: `return Holder.value(self: arg0)`, `S.touch(self: arg0)`,
// `K.prop.getter(self: arg0)`.
//
// Controls: `Plain.value`, not `dynamic`, ignores self and its exact body
// is what runs, so its call drops the receiver as before; it calls a
// function of its own, which is no replacement lookup.

public final class Holder {
    public var x: Int
    public init(_ x: Int) { self.x = x }
    public dynamic func value() -> Int { 17 }
}
@inline(never) public func callerHolder(_ h: Holder) -> Int { h.value() }

public struct S {
    public var v: Int
    public init(_ v: Int) { self.v = v }
    public dynamic mutating func touch() -> Int { 3 }
}
@inline(never) public func callerS(_ s: inout S) -> Int { s.touch() }

public final class K {
    public var x = 1
    public init() {}
    public dynamic var prop: Int { 8 }
}
@inline(never) public func callerK(_ k: K) -> Int { k.prop }

public final class Plain {
    public var x = 1
    public init() {}
    @inline(never) public func value() -> Int { seventeen() }
}
@inline(never) public func seventeen() -> Int { 17 }
@inline(never) public func callerPlain(_ p: Plain) -> Int { p.value() }
