// A call through a class's vtable slot reaches whichever override the
// object's class has. `Base.speak` ignores `self`; `Sub.speak` reads a
// field of it. The caller passes the object in x20 either way.
public class Base {
    public var w = 0
    public init() {}
    // 7, whatever the object.
    @inline(never) public func speak(_ n: Int) -> Int { 7 }
}
public final class Sub: Base {
    var tail = 11
    // n + tail
    @inline(never) public override func speak(_ n: Int) -> Int { n &+ tail }
}
// A final class: one body, called directly, and it ignores `self`.
public final class Mute {
    public var v = 0
    public init() {}
    // n + 9
    @inline(never) public func ping(_ n: Int) -> Int { n &+ 9 }
}
// a.speak(n) + 100: a is in x1 and moves to x20 for `blr`.
@inline(never) public func useSpeak(_ n: Int, _ a: Base) -> Int { a.speak(n) &+ 100 }
// a.speak(n), as a tail call: `br`.
@inline(never) public func tailSpeak(_ n: Int, _ a: Base) -> Int { a.speak(n) }
// m.ping(n) + 1: a direct `bl` to the only body.
@inline(never) public func useMute(_ n: Int, _ m: Mute) -> Int { m.ping(n) &+ 1 }
// A struct passed by value: `sum` takes its two words after `k` and
// never reads x20.
public struct Two {
    public var a: Int
    public var b: Int
    // a + b + k
    @inline(never) public func sum(_ k: Int) -> Int { a &+ b &+ k }
}
// t.sum(m.speak(1)) + m.speak(2): m stays in x20 across the direct call
// to `sum`, which is not its receiver.
@inline(never) public func keep(_ m: Base, _ t: Two) -> Int {
    let r = m.speak(1)
    return t.sum(r) &+ m.speak(2)
}
