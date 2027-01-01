// A slot call and a direct call to the same method, with an override in the image.
open class B8 {
    public init() {}
    open func v() -> Int { 1 }
    open func w(_ x: Int) -> Int { x }
}
open class D8: B8 {
    public var extra: Int = 4
    open override func v() -> Int { 2 }
    // direct call: `bl B8.v` (super is static)
    @inline(never) open func direct() -> Int { super.v() &+ 1 }
    // slot call on self through B8's slot, which D8's override table fills with D8.v
    @inline(never) open func viaSelf() -> Int { v() &+ 1 }
}
// slot call: at run time this is D8.v when b is a D8
@inline(never) public func slotCall(_ b: B8) -> Int { b.v() &+ 1 }
@inline(never) public func run() -> Int { slotCall(D8()) }
