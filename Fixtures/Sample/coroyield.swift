// A `yielding borrow` / `yielding mutate` accessor (the yield_once_2
// lowering) yields at every `ret` of its ramp: x0 is the `.resume.N`
// continuation and x1 the yielded storage, here `&self.a` or `&self.b`
// by `flag`. It finishes only in the continuation. With a branch the
// ramp has a join before its `ret`; with `-enable-arm64-corocc` it also
// splits on x23 (the allocator) into a normal and a popless `ret`, and
// both are yields.
public final class C {
    public var a = 1
    public var b = 2
    public var flag = false
    public init() {}
    public var pick: Int {
        yielding borrow { if flag { yield a } else { yield b } }
        yielding mutate { if flag { yield &a } else { yield &b } }
    }
}

public struct G<T> {
    public var x: T
    public var count = 0
    public init(_ x: T) { self.x = x }
    public var value: T {
        yielding borrow { yield x }
        yielding mutate { count += 1; yield &x }
    }
}
