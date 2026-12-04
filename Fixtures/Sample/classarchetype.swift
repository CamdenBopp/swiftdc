// A value of a type parameter bound to AnyObject is one reference: it is
// passed and returned in a register like any class instance, where a
// value of an unconstrained parameter travels by address
// (`identityObject<T: AnyObject>` is `ptr (ptr, ptr %T)`, `identityAny<T>`
// is `void (ptr sret, ptr, ptr %T)`).
// Built at -Onone, -O and -Osize.

public class Node { public var n: Int = 0; public init() {} }
public protocol ClassOnly: AnyObject { func tag() -> Int }

@inline(never) public func note(_ n: Int) { print(n) }

// Returns x, the reference in x0.
@inline(never) public func identityObject<T: AnyObject>(_ x: T) -> T { note(1); return x }
// Returns a or b: first ? a : b.
@inline(never) public func pick<T: AnyObject>(_ a: T, _ b: T, _ first: Bool) -> T {
    note(2); note(2); return first ? a : b
}
// Only T is bound: returns a.
@inline(never) public func firstOfTwo<T: AnyObject, U>(_ a: T, _ b: U) -> T {
    note(3); note(3); note(3); return a
}

// Unconstrained: the value is copied into the result buffer. Not a
// reference, and not returned in x0.
@inline(never) public func identityAny<T>(_ x: T) -> T { for n in 0 ..< 4 { note(n) }; return x }
// The unbound parameter of a clause that binds another. By address.
@inline(never) public func secondOfTwo<T: AnyObject, U>(_ a: T, _ b: U) -> U {
    for n in 0 ..< 5 { note(n) }; return b
}
// A superclass bound and a class-only protocol also make the value a
// reference. identityNode returns x in x0; the class-only protocol is not
// read as a bound and declines.
@inline(never) public func identityNode<T: Node>(_ x: T) -> T { for n in 0 ..< 6 { note(n) }; return x }
@inline(never) public func identityClassOnly<T: ClassOnly>(_ x: T) -> T { for n in 0 ..< 7 { note(n) }; return x }
