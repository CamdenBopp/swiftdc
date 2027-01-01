// Probe 2: noncopyable types, struct/enum deinit, consuming/borrowing. My own reduction.
@inline(never) public func note(_ x: Int) { print(x) }
@inline(never) public func closeFD(_ fd: Int32, _ tag: Int) { print(fd, tag) }

// Two-word loadable noncopyable struct with a deinit: deinit takes self
// directly in x0 (fd, w0) and x1 (tag), not as an object reference.
public struct Handle: ~Copyable {
    public var fd: Int32
    public var tag: Int
    public init(fd: Int32, tag: Int) { self.fd = fd; self.tag = tag }
    deinit { closeFD(fd, tag) }

    @inline(never) public borrowing func peek() -> Int { tag &+ 1 }
    @inline(never) public consuming func finish() -> Int { let t = tag; return t &* 2 }
    @inline(never) public consuming func abandon() { note(tag); discard self }
    @inline(never) public mutating func bump() { tag &+= 1 }
}

// Noncopyable enum with a deinit
public enum Token: ~Copyable {
    case small(Int)
    case pair(Int, Int)
    @inline(never) public consuming func value() -> Int {
        switch consume self {
        case .small(let a): return a
        case .pair(let a, let b): return a &+ b
        }
    }
}

// Address-only noncopyable (has a class ref and generic payload)
public struct Owner<T>: ~Copyable {
    public var item: T
    public var n: Int
    deinit { note(n) }
    @inline(never) public borrowing func count() -> Int { n }
}

@inline(never) public func takeBorrow(_ h: borrowing Handle) -> Int { h.tag &+ 100 }
@inline(never) public func takeConsume(_ h: consuming Handle) -> Int { h.tag &+ 200 }
@inline(never) public func takeInout(_ h: inout Handle) { h.tag = 5 }

@inline(never) public func driver(_ n: Int) -> Int {
    var h = Handle(fd: 3, tag: n)
    let a = takeBorrow(h)
    h.bump()
    takeInout(&h)
    let b = h.peek()
    let c = takeConsume(h)
    return a &+ b &+ c
}

// h dropped on one path only: the deinit runs where the value dies
@inline(never) public func conditional(_ n: Int) -> Int {
    let h = Handle(fd: 4, tag: n)
    if n > 10 { return h.finish() }
    return 1
}

// generic over ~Copyable
@inline(never) public func generic<T: ~Copyable>(_ x: borrowing T, _ k: Int) -> Int { k &+ 1 }
@inline(never) public func callGeneric(_ n: Int) -> Int {
    let h = Handle(fd: 9, tag: n)
    return generic(h, 4)
}
@inline(never) public func tokenUse(_ n: Int) -> Int {
    let t = Token.pair(n, 2)
    return t.value()
}
