// A resilient provider for superclient.swift and superneg.s (sprint #136,
// F04-b). Built with -enable-library-evolution, so a client's super call
// cannot use a vtable offset: it asks `method lookup function for
// SuperKit.Base` with Base's metadata and the method's descriptor, then
// calls what that returns (IRGenSIL.cpp, super_method on a resilient
// class). Other gives superneg.s a second class's metadata and
// descriptor.
open class Base {
    public init() {}
    open func f() -> Int { 10 }
    open func g(_ x: Int) -> Int { x + 100 }
}

open class Other {
    public init() {}
    open func f() -> Int { 20 }
}
