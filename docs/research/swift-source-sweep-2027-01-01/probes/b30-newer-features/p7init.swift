// Probe 7: an init accessor with two initialized properties and one accessed
// property, two address-only tuple elements in a non-generic function, and an
// isolated deinit. My own reduction.
@inline(never) public func note(_ x: Int) { print(x) }

public struct Pt {
    var x: Int
    var y: Int
    var scale: Int
    // SILFunctionType.cpp getSILFunctionTypeForInitAccessor: inputs are the
    // new value then one inout per accessed property; each initialized
    // property is an @out result. Two @out results are no sret, so:
    // x0 = &x, x1 = &y, x2 = newValue, x3 = &scale.
    public var both: Int {
        @storageRestrictions(initializes: x, y, accesses: scale)
        init(newValue) { x = newValue &* scale; y = newValue &+ 1 }
        get { x &+ y }
    }
    @inline(never) public init(both b: Int, scale s: Int) { self.scale = s; self.both = b }
}

// True behaviour: result.0 = k, result.1 = j. x0, x1 = buffers, x2 = k, x3 = j.
@inline(never) public func twoAny(_ k: Int, _ j: Int) -> (Any, Any) { (k, j) }
@inline(never) public func callTwoAny(_ a: Int) -> Int {
    let p = twoAny(a, 33)
    return (p.0 as! Int) &+ (p.1 as! Int)
}

@MainActor public final class Res {
    var n = 0
    public init() {}
    isolated deinit { note(n) }
}
public final class Plain { var n = 0; public init() {}; deinit { note(n) } }
@inline(never) public func makePt(_ a: Int) -> Int { Pt(both: a, scale: 4).both }
