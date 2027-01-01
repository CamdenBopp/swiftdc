// Adjacent one-byte enum fields: LLVM merges the loads/stores of neighbours into
// one wider access, so a compare or store constant covers several tags at once.
public enum Dir { case n, e, s, w }
public final class Cls {
    public var a: Dir = .n
    public var b: Dir = .n
    public var c: Dir = .n
    public var d: Dir = .n
    public var k: Int = 0
    public init() {}
    @inline(never) public final func two() -> Bool { a == .e && b == .n }                     // true iff a==.e and b==.n
    @inline(never) public final func all() -> Bool { a == .e && b == .n && c == .n && d == .n }
    @inline(never) public final func setAll() { a = .e; b = .s; c = .w; d = .n }
    @inline(never) public final func setTwo() { a = .e; b = .n }
    @inline(never) public final func one() -> Bool { a == .e }                                 // control
}
public struct Two {
    public var a: Dir; public var b: Dir; public var k: Int
    @inline(never) public func both() -> Bool { a == .e && b == .n }
    @inline(never) public mutating func setBoth() { a = .e; b = .n }
}
@inline(never) public func ptrBoth(_ p: UnsafePointer<Two>) -> Bool { p.pointee.a == .e && p.pointee.b == .n }
@inline(never) public func inoutBoth(_ p: inout Two) -> Bool { p.a == .e && p.b == .n }
@inline(never) public func inoutSet(_ p: inout Two) { p.a = .e; p.b = .n }
// A mutating enum method next to nothing: self through x20.
extension Dir {
    @inline(never) public mutating func flip() { self = (self == .e) ? .n : .e }
}
// Optional<Dir> field beside a Dir field.
public final class Opt {
    public var a: Dir = .n
    public var o: Dir? = nil
    public init() {}
    @inline(never) public final func both() -> Bool { a == .e && o == nil }
    @inline(never) public final func clear() { a = .e; o = nil }
}
