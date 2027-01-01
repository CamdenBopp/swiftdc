// Probe 1: local, private and funclet symbol naming. Written for the s05 review.
@propertyWrapper
public struct Clamp {
    var v: Int
    public var wrappedValue: Int { get { v } set { v = min(max(newValue, 0), 100) } }
    public var projectedValue: Clamp { self }
    public init(wrappedValue: Int) { v = wrappedValue }
    public init(projectedValue: Clamp) { self = projectedValue }
}

@inline(never) public func sink(_ x: Int) { print(x) }
@inline(never) public func apply(_ f: (Int) -> Int, _ x: Int) -> Int { f(x) }
@inline(never) public func lazyOr(_ a: Bool, _ b: @autoclosure () -> Bool) -> Bool { a || b() }

private func hidden(_ x: Int) -> Int { x &* 3 }
fileprivate struct Secret { var a: Int; func twice() -> Int { a &* 2 } }
private enum Mode { case on, off }

public struct Holder {
    @Clamp public var level: Int = 5
    public var plain: Int = 7
    public lazy var cached: Int = { sink(1); return 41 }()
    public lazy var simple: Int = plain &+ 1
    public static let shared: Int = { sink(2); return 9 }()
    public init() {}

    public func withDefault(_ a: Int, scale: Int = 4, f: (Int) -> Int = { $0 &+ 11 }) -> Int { f(a) &* scale }

    public func locals(_ x: Int) -> Int {
        func inner(_ y: Int) -> Int { y &+ x }
        func inner(_ y: Bool) -> Int { y ? x : 0 }
        func deep(_ z: Int) -> Int {
            func deeper(_ w: Int) -> Int { apply({ $0 &+ w &+ z }, w) }
            return deeper(z)
        }
        struct LocalType { var q: Int; func get() -> Int { q &+ 1 } }
        defer { sink(x) }
        if lazyOr(x > 3, x < -3) { return inner(x) &+ inner(true) }
        return deep(x) &+ LocalType(q: x).get() &+ hidden(x) &+ Secret(a: x).twice()
    }

    public func nested(_ x: Int) -> Int {
        apply({ a in apply({ b in apply({ c in a &+ b &+ c &+ x }, b) }, a) }, x)
    }
    public func wrapperParam(@Clamp _ v: Int) -> Int { v &+ $v.v }
}

public var globalCounter: Int = { sink(3); return 12 }()

@inline(never) public func work(_ x: Int) async -> Int { await Task.yield(); return x &+ 1 }
@inline(never) public func fails(_ x: Int) async throws -> Int { if x < 0 { throw CancellationError() }; return x }

public actor Box {
    var n = 0
    public init() {}
    public func bump(_ x: Int) async -> Int {
        n &+= x
        let a = await work(n)
        n &+= a
        let b = await work(a)
        return n &+ b
    }
    private func hiddenAsync(_ x: Int) async -> Int { await work(x) &+ n }
    public func callsHidden(_ x: Int) async -> Int { await hiddenAsync(x) }
}

public func asyncLocals(_ x: Int) async throws -> Int {
    func step(_ y: Int) async -> Int { await work(y) &+ x }
    async let p = work(x)
    async let q = step(x)
    let r = try await fails(x)
    let t = Task { await work(x) &+ 5 }
    let g = await withTaskGroup(of: Int.self) { group in
        group.addTask { await work(x) }
        var s = 0
        for await v in group { s &+= v }
        return s
    }
    defer { sink(x) }
    return await p &+ q &+ r &+ t.value &+ g
}

public struct Coro {
    var items: [Int] = []
    public init() {}
    public var first: Int {
        get { items[0] }
        _modify { var t = items[0]; defer { items[0] = t }; yield &t }
    }
    public subscript(i: Int) -> Int {
        _read { yield items[i] }
        _modify { yield &items[i] }
    }
}
public func useCoro(_ c: inout Coro) { c.first &+= 1; c[0] &+= 2 }
