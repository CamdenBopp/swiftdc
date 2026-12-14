// A resilient base class (built with -enable-library-evolution) for
// layoutsound.swift. A subclass in another module reaches an overridden
// method of it through `method lookup function for LayoutSoundBase.Base`,
// then calls the returned implementation with `blr x0`: x0 is the target,
// not an argument, and `self` travels in x20.
open class Base {
    public var v: Int
    public init(v: Int) { self.v = v }
    open func value() -> Int { v }
    open func add(_ x: Int, _ y: Int) -> Int { v &+ x &+ y }
}
