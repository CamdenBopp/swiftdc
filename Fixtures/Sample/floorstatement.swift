// A call to an instance member an extension adds, standing as a statement
// (its result is not folded into a later expression), with none of its
// argument registers tracked.
//
// `useAny` calls `grown`, which takes one Int in x0, three times around a
// call that returns (Self, Int) into a buffer.
//
// -Onone, the third call: k was saved in a frame slot below a frame sized
// at run time, and is read back from it:
//     ldur x8, [x29, #-…]
//     adds x0, x8, #0x34     ; k + 52, the one formal
//     ldur x20, [x29, #-…]   ; the opened payload
//     bl   grown
// -O and -Osize: the existential is specialized away (`function signature
// specialization <Arg[0] = Existential To Protocol Constrained Generic>
// of useAny`), and in that body k lives in a saved register:
//     add  x0, x<saved>, #0x32   ; k + 50
//     mov  x20, x<payload>
//     bl   grown
// (and again with #0x34).
//
// True behaviour: `grown` is passed one Int at every call. A list closed
// with nothing in it, `grown(self: ?)`, says the member was given no
// argument.

public protocol Sized { func size() -> Int }
extension Sized {
    @inline(never)
    public func grown(_ k: Int) -> Int { size() &+ k &+ 1 }
    @inline(never)
    public func grownPair(_ k: Int) -> (Self, Int) { (self, size() &+ k) }
}

public struct Unit: Sized {
    public var v: Int
    public init(v: Int) { self.v = v }
    public func size() -> Int { v }
}

@inline(never)
public func useAny(_ t: any Sized, _ k: Int) -> Int {
    t.grown(k &+ 50) &+ t.grownPair(k &+ 51).1 &+ t.grown(k &+ 52)
}
// The caller with a concrete type is what makes the optimizer specialize
// the existential away.
@inline(never)
public func top(_ k: Int) -> Int { useAny(Unit(v: k), k) }
