// Probe 4: opaque result types. My own reduction.
public protocol Shape { func area() -> Int }
public struct Sq: Shape { public var s: Int; public init(s: Int) { self.s = s }
    @inline(never) public func area() -> Int { s &* s } }
public struct Rect: Shape { public var w: Int; public var h: Int; public var name: String
    @inline(never) public func area() -> Int { w &* h } }

@inline(never) public func makeSq(_ n: Int) -> some Shape { Sq(s: n) }
@inline(never) public func makeRect(_ n: Int) -> some Shape { Rect(w: n, h: 2, name: "r") }
@inline(never) public func makeGeneric<T: Shape>(_ t: T) -> some Shape { t }
public struct Holder { public var n: Int
    public var shape: some Shape { Sq(s: n) }
    @inline(never) public func pair() -> (some Shape, Int) { (Sq(s: n), n) } }

@inline(never) public func useOpaque(_ n: Int) -> Int {
    makeSq(n).area() &+ makeRect(n).area()
}
@inline(never) public func useGeneric(_ n: Int) -> Int { makeGeneric(Sq(s: n)).area() }
@inline(never) public func useHolder(_ n: Int) -> Int { Holder(n: n).shape.area() &+ Holder(n: n).pair().0.area() }
// opaque parameter = implicit generic
@inline(never) public func takeSome(_ s: some Shape, _ k: Int) -> Int { s.area() &+ k }
@inline(never) public func callTakeSome(_ n: Int) -> Int { takeSome(Sq(s: n), 3) }
