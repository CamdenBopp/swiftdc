// A call whose result is handed to `swift_retain` as the tail: `bl producer;
// b swift_retain`. The compiler emits it when a function returns at +1 what
// a `Return = Owned To Guaranteed` specialization of itself produced at +0.
// `swift_retain` returns its argument, so each body below runs its producer
// once.
//
// True behaviour: current() returns `shared`; pick returns one of its
// arguments; get() adds 2 to `made` and returns the holder's box; borrowed
// forwards get(); noted() adds 5 to `made`, then does what borrowed does.
// forward() is the control with no retain: one call to make().

public final class Box { public var v = 0; public init() {} }
public var made = 0
public var shared = Box()

@inline(never) public func make() -> Box { made &+= 1; return Box() }
@inline(never) public func forward() -> Box { make() }
@inline(never) public func current() -> Box { shared }
@inline(never) public func pick(_ a: Box, _ b: Box, _ first: Bool) -> Box { first ? a : b }
@inline(never) public func borrowed(_ h: Holder) -> Box { h.get() }
@inline(never) public func note() { made &+= 5 }
@inline(never) public func noted(_ h: Holder) -> Box { note(); return h.get() }

public final class Holder {
    var b = Box()
    public init() {}
    @inline(never) public func get() -> Box { made &+= 2; return b }
}

// The producer's result is used before it is returned: stored to, then
// retained in the tail. True behaviour: one call to make(), its box's `v`
// set to 9, the same box returned.
@inline(never) public func stamped() -> Box { let b = make(); b.v = 9; return b }
