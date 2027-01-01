// Probe 8: boxes of different types with the same shape. IRGen shares one
// box type info per (stride, alignment) of a POD type and one for every
// single native reference (GenHeap.cpp convertBoxType), and a layout builds
// its private metadata once (HeapLayout::getPrivateMetadata), with the box
// descriptor of whichever allocation came first.
public final class A { public var n = 1; public init() {} }
public final class B { public var s = "x"; public init() {} }
@inline(never) public func boxInt(_ v: Int) -> () -> Int { var c = v; return { c &+= 1; return c } }
@inline(never) public func boxDouble(_ v: Double) -> () -> Double { var c = v; return { c += 1; return c } }
@inline(never) public func boxUInt(_ v: UInt) -> () -> UInt { var c = v; return { c &+= 1; return c } }
@inline(never) public func boxA(_ v: A) -> () -> A { var c = v; return { c = A(); return c } }
@inline(never) public func boxB(_ v: B) -> () -> B { var c = v; return { c = B(); return c } }
@inline(never) public func boxString(_ v: String) -> () -> String { var c = v; return { c += "y"; return c } }
@inline(never) public func boxInt32(_ v: Int32) -> () -> Int32 { var c = v; return { c &+= 1; return c } }
@inline(never) public func boxFloat(_ v: Float) -> () -> Float { var c = v; return { c += 1; return c } }
