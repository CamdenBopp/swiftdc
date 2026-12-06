// Two `modify` accessors of function-typed properties. At -O their
// resume halves are one body (`b swift_endAccess`), so `Second.g.modify`'s
// `.resume.0` is a thunk: `b <First.f.modify's .resume.0>`.
//
// TRUE: that branch goes to the RESUME half of `First.f.modify`, which
// ends the access. It is not a call of the accessor's ramp, which would
// begin one. The property's type has an arrow of its own, and the callee
// name was cut there before its suffix was kept.

public final class First {
    public var f: @convention(c) (Int32) -> Int32
    public init(f: @escaping @convention(c) (Int32) -> Int32) { self.f = f }
}

public final class Second {
    public var g: @convention(c) (Int, Int) -> Int
    public init(g: @escaping @convention(c) (Int, Int) -> Int) { self.g = g }
}
