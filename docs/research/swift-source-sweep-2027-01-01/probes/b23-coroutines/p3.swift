// Probe 3: a ramp whose printed name has " : " before the accessor, and
// more non-ramps under an accessor name.
@inline(never) func opaque(_ x: Int) -> Int { x &+ 1 }

public struct Box<T> {
    var v: T
    var n: Int
    public var w: T {
        get { v }
        @inline(never) _modify { n = opaque(n); yield &v }
    }
}
// Truth: a specialized ramp `Box<[String: Int]>.w.modify`; its ret yields &self.v
public func useBox(_ b: inout Box<[String: Int]>) { b.w["k"] = 3 }
public func useBoxInt(_ b: inout Box<Int>) { b.w &+= 3 }

public struct Table {
    var rows: [[String: Int]]
    public mutating func set(_ i: Int) { rows[i]["k"] = 1 }
}

public final class Message {
    // computed property named `read`; a key path to it needs a getter thunk
    var bits: Int = 0
    public var read: Bool {
        get { bits & 1 != 0 }
        set { bits = newValue ? bits | 1 : bits & ~1 }
    }
    public lazy var modify: Int = opaque(bits)
    // a local function and a closure inside a _read
    public var total: Int {
        _read {
            func helper(_ k: Int) -> Int { opaque(k &* bits) }
            let t = [1, 2, 3].map { helper($0) }.reduce(0, &+)
            yield t
        }
    }
    public init() {}
}
public func readPath() -> ReferenceWritableKeyPath<Message, Bool> { \Message.read }
