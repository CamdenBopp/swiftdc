// A `@convention(c)` function pointer formal is one pointer in one integer
// register, with no context word: the formal after it is in the next
// register. `applyC(f, x, sentinel)` takes f in x0, x in w1 and sentinel in
// x2; a thick closure in its place takes x0 and x1, and pushes the rest on
// by one.

nonisolated(unsafe) public var cfpTotal = 0

@inline(never)
public func cfpSink(_ a: Int, _ b: Int) { cfpTotal = cfpTotal &+ a &+ b }

// True: cfpSink(Int(f(x)), sentinel)
@inline(never)
public func applyC(_ f: @convention(c) (Int32) -> Int32, _ x: Int32, _ sentinel: Int) -> Int32 {
    let r = f(x)
    cfpSink(Int(r), sentinel)
    return r
}

// True: applyC(f, x &+ 1, sentinel &+ 7)
@inline(never)
public func passOnC(_ f: @convention(c) (Int32) -> Int32, _ x: Int32, _ sentinel: Int) -> Int32 {
    applyC(f, x &+ 1, sentinel &+ 7)
}

// True: applyC(<a C function>, 5, 99)
@inline(never)
public func useOwnedC() -> Int32 {
    applyC({ $0 &* 3 }, 5, 99)
}

// The thick control: x in w2, sentinel in x3.
@inline(never)
public func applyThick(_ f: (Int32) -> Int32, _ x: Int32, _ sentinel: Int) -> Int32 {
    let r = f(x)
    cfpSink(Int(r), sentinel)
    return r
}

// An Optional of a C pointer is one word too, and is not claimed.
@inline(never)
public func applyOptionalC(_ f: (@convention(c) (Int32) -> Int32)?, _ x: Int32, _ sentinel: Int) -> Int32 {
    let r = f?(x) ?? 0
    cfpSink(Int(r), sentinel)
    return r
}
