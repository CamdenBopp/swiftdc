// A method of an extension whose same-type requirement fixes a type
// parameter. `extension Wrap where T == Int` makes Self the concrete
// Wrap<Int>: a loadable struct passed directly (self.v in x0), with no
// metadata argument. `double()` returns self.v << 1 after the overflow
// trap; nothing in x0 is metadata.
public struct Wrap<T> { public var v: T; public init(v: T) { self.v = v } }
extension Wrap where T == Int {
    public func double() -> Int { v &* 2 }
    public func plus(_ n: Int) -> Int { v &+ n }
}

// Partly fixed: Pair<Int, U> keeps U generic, so Self is still
// address-only. Declined, not guessed.
public struct Pair<T, U> { public var a: T; public var b: U
    public init(a: T, b: U) { self.a = a; self.b = b } }
extension Pair where T == Int {
    public func first() -> Int { a &+ 1 }
}

// Control: a protocol requirement keeps Self generic and its metadata in
// x0 after no formals (17dbfc33's case).
public protocol Q { func q() -> Int }
extension Wrap where T: Q {
    public func viaQ() -> Int { v.q() &+ 31 }
}

// Class-bound: `T: AnyObject`, a class-only protocol and a superclass all
// make Wrap<T> one pointer, loadable and passed directly, with Self's
// metadata after it. -O `same(_:)` is `cmp x1, x0`: o in x0, self.v in
// x1; true iff self.v === o. Nothing in x0 or x1 is metadata.
public protocol CQ: AnyObject { func q() -> Int }
open class Base { public init() {} }
extension Wrap where T: AnyObject {
    public func same(_ o: AnyObject) -> Bool { v === o }
}
extension Wrap where T: CQ {
    public func sameCQ(_ o: AnyObject) -> Bool { v === o }
}
extension Wrap where T: Base {
    public func sameBase(_ o: AnyObject) -> Bool { v === o }
}

// Control: a stdlib protocol (Equatable is not class-bound) keeps Self
// address-only, its metadata after the formal in x1.
extension Wrap where T: Equatable {
    public func eq(_ o: T) -> Bool { v == o }
}
