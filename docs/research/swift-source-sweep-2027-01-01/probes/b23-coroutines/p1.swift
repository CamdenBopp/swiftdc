// Probe 1: names that end in .read/.modify but are not coroutine ramps.
@inline(never) func blackHole(_ x: Int) -> Int { x &+ 1 }
@inline(never) func apply(_ f: (Int) -> Int, _ v: Int) -> Int { f(v) }

public final class Counter {
    var storage: Int = 0
    var hits: Int = 0
    // stored properties named `read` and `modify`, with initial values
    public var read: Int = blackHole(41)
    public var modify: Int = blackHole(7)

    // `$defer` inside a _modify: an ordinary function, returns nothing
    public var value: Int {
        get { storage }
        _modify {
            defer { hits = blackHole(hits) }
            yield &storage
        }
    }
    // closure inside a _modify: an ordinary function returning Int
    public var scaled: Int {
        get { storage }
        _modify {
            storage = apply({ $0 &* 3 &+ self.hits }, storage)
            yield &storage
        }
    }
    public init() {}
}

// a key path to a property named `read`
public func readPath() -> KeyPath<Counter, Int> { \Counter.read }
public func modifyPath() -> WritableKeyPath<Counter, Int> { \Counter.modify }

// a lowercase type named `modify`
public struct modify { public var a: Int; public var b: [Int] }
public func makeIt() -> Any.Type { modify.self }

// generic accessor specialized on a dictionary type
public struct Box<T> {
    var v: T
    var n: Int
    public var w: T {
        get { v }
        _modify { n &+= 1; yield &v }
    }
}
@inline(never) func bumpBox(_ b: inout Box<[String: Int]>) { b.w["k"] = 3 }
public func useBox() -> Int { var b = Box<[String: Int]>(v: [:], n: 0); bumpBox(&b); return b.n }
