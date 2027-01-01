// Probe 6: whose class a vtable slot is read against in closures and local functions.
// C and D have different methods at the same slot offsets.
public class C { public init() {}
    public func c0(_ x: Int) -> Int { return x &+ 100 }
    public func c1(_ x: Int) -> Int { return x &+ 101 }
    // the closure captures only d: its context (x20) is the D object itself.
    // True behaviour: the closure calls d.d1(x), never a method of C.
    @inline(never) public func captureOther(_ d: D, _ x: Int) -> Int {
        return apply({ y in d.d1(y) }, x)
    }
    // captures only self: context is self; calls self.c1
    @inline(never) public func captureSelf(_ x: Int) -> Int {
        return apply({ y in self.c1(y) }, x)
    }
}
public class D { public init() {}
    public func d0(_ x: Int) -> Int { return x &+ 200 }
    public func d1(_ x: Int) -> Int { return x &+ 201 }
}
@inline(never) public func apply(_ f: (Int) -> Int, _ x: Int) -> Int { return f(x) }
@inline(never) public func applyC(_ f: (C, Int) -> Int, _ c: C, _ x: Int) -> Int { return f(c, x) }
// closure's first parameter is a C; the enclosing function's first parameter is a D.
// True behaviour: the closure calls c.c1(y).
@inline(never) public func outerParam(_ d: D, _ c: C, _ x: Int) -> Int {
    return applyC({ (cc: C, y: Int) in cc.c1(y) }, c, x) &+ d.d0(x)
}
// local function returning a C inside a function returning a D.
// True behaviour: calls c1 on the C that `inner` returned.
@inline(never) public func outerResult(_ x: Int) -> D {
    @inline(never) func inner(_ y: Int) -> C { return C() }
    sinkInt = inner(x).c1(x)
    return D()
}
// local function whose first parameter is a C inside a function whose first parameter is a D
@inline(never) public func outerLocal(_ d: D, _ c: C, _ x: Int) -> Int {
    @inline(never) func local(_ cc: C, _ y: Int) -> Int { return cc.c0(y) }
    return local(c, x) &+ d.d1(x)
}
public var sinkInt = 0
