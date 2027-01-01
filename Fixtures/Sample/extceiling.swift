// A call to an instance member an extension adds is laid out by position,
// and a positional list showed every argument register that held a value.
//
// `useTagAny`: the opened existential is projected into x0, parked in x4
// while x0 to x3 take the String, Self's metadata and the witness table,
// then moved to x20:
//     mov x4, x0 ; mov x0, x20 ; mov x1, x19 ; mov x2, x21 ; mov x3, x22
//     mov x20, x4 ; bl tag
// `tag` takes four general registers and `self` in x20. x4 is not an
// argument.
//
// `useKeep`: `keep` ignores its String `self`, which follows the formal
// in x1 and x2. The body reads only x0, so nothing proves the other two:
// the call shows its formal and says the list may be short.
//
// `useTag3` passes `n`, the String and 7, then the two generic words: six
// registers, all read by `tag3`. Nothing is cut.

public protocol Tagger { var base: Int { get } }
extension Tagger {
    @inline(never)
    public func tag(_ s: String) -> Int { s.utf8.count &+ base }
    @inline(never)
    public func tag3(_ n: Int, _ s: String, _ m: Int) -> Int { s.utf8.count &+ base &+ n &* m }
}
public struct T1: Tagger { public var base: Int; public var other: Int }

extension String {
    @inline(never)
    public func keep(_ x: Int) -> Int { x &+ 1 }
}

@inline(never)
public func useTagAny(_ t: any Tagger, _ s: String) -> Int { t.tag(s) }
@inline(never)
public func useTag3<T: Tagger>(_ t: T, _ s: String, _ n: Int) -> Int { t.tag3(n, s, 7) }
@inline(never)
public func useKeep(_ p: String, _ x: Int, _ y: Int) -> Int { p.keep(x) &+ y }
