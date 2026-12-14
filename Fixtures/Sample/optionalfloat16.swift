// `Float16?` is one general register: the half's bits in 0-15 and the tag
// in bits 16-23 (1 is nil). It never uses h0, and the formal after it is in
// the next general register. `takeH(h, k)` takes h in w0 and k in x1;
// `callNil` is `mov w0, #0x10000; mov w1, #11`, `callSome` is
// `mov w0, #0x3e00; mov w1, #22` (0x3e00 is 1.5 as a half).

@inline(never) public func ofSink(_ a: Int, _ b: Int) -> Int { a &* 31 &+ b }

// True: k when h is nil, k &+ 1 otherwise.
@inline(never) public func takeH(_ h: Float16?, _ k: Int) -> Int { h == nil ? k : k &+ 1 }

// True: ofSink(b, a), plus 1 when h is some. a is in x1 and b in x2.
@inline(never) public func beforeH(_ h: Float16?, _ a: Int, _ b: Int) -> Int { ofSink(b, a) &+ (h == nil ? 0 : 1) }

// True: takeH(h, k &+ 100). The tag is not known here.
@inline(never) public func passOnH(_ h: Float16?, _ k: Int) -> Int { takeH(h, k &+ 100) }

// True: takeH(nil, 11), takeH(1.5, 22), takeH(-2.0, 33), takeH(.nan, 44).
@inline(never) public func callNil() -> Int { takeH(nil, 11) }
@inline(never) public func callSome() -> Int { takeH(1.5, 22) }
@inline(never) public func callNegative() -> Int { takeH(-2.0, 33) }
@inline(never) public func callNaN() -> Int { takeH(.nan, 44) }

// True: twoH(nil, 1.5, 55): each optional is its own register, w0 and w1.
@inline(never) public func twoH(_ a: Float16?, _ b: Float16?, _ k: Int) -> Int {
    (a == nil ? 0 : 1) &+ (b == nil ? 0 : 2) &+ k
}
@inline(never) public func callTwo() -> Int { twoH(nil, 1.5, 55) }

// A naked Float16 is in h0 and takes no general register: h is in w0, k in x1.
// True: ofSink(k, h == nil ? 1 : 2), plus 1 when x > 1.
@inline(never) public func mixedH(_ x: Float16, _ h: Float16?, _ k: Int) -> Int {
    ofSink(k, h == nil ? 1 : 2) &+ (x > 1 ? 1 : 0)
}

// Not claimed: a nested Optional has a second tag.
@inline(never) public func takeNestedH(_ h: Float16??, _ a: Int, _ b: Int) -> Int { ofSink(b, a) &+ (h == nil ? 0 : 1) }

// A struct that holds one: (i32, i64) in two general registers.
public struct HalfBox { public var h: Float16?; public var k: Int }
// True: ofSink(box.k, extra).
@inline(never) public func takeBox(_ box: HalfBox, _ extra: Int) -> Int { ofSink(box.k, extra) &+ (box.h == nil ? 0 : 1) }
