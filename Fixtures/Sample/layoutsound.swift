import Foundation
import LayoutSoundBase

// Call argument layouts that must come from the callee's ABI, never from
// whatever the caller left in x0-x7 (-O).

// An imported resilient struct's instance getter takes `self` by address
// in x20 and nothing in x0: `d.timeIntervalSince1970` is `(ptr swiftself)`.
// x0 still holds `n` here, which is no argument of the getter.
public func dateSeconds(_ n: Int, _ d: Date) -> Double { d.timeIntervalSince1970 + Double(n) }
public var tokens = 0
@inline(never) public func token() -> Int { tokens &+= 1; return tokens }
// token()'s result is still in x0 at the getter.
public func stampedSeconds(_ d: Date) -> Double { let k = token(); return d.timeIntervalSince1970 + Double(k) }
public func urlPathCount(_ n: Int, _ u: URL) -> Int { u.path.utf8.count &+ n }
// `TaskPriority` is resilient too: its `rawValue` getter reads x20 only.
public func priorityRaw() -> UInt8 { Task.currentPriority.rawValue }

// A static member of a constrained extension (`Task where Success ==
// Never, Failure == Never`) prints its clause in the type's name. It takes
// no formal: `checkCancellation()` reads neither x0 nor x1, and x20, which
// the caller only borrowed to keep `a`, is no `self`.
public func checkThenAdd(_ a: Int, _ b: Int) throws -> Int { try Task.checkCancellation(); return a &+ b }
public func cancelledOr(_ a: Int) -> Int { Task.isCancelled ? -1 : a }

// `f(v)`: x8 is f's code, x20 its context, x0 = v. x2 and x3 still hold v
// and w from the entry; they are not passed to f.
@inline(never) public func applyClosure(_ f: (Int) -> Int, _ v: Int, _ w: Int) -> Int { f(v) &+ w }

// A protocol extension member: its String formal is two words in x0 and
// x1, one argument; the Array goes by address in x20, and its metadata and
// witness table follow in x2 and x3.
public func joinWith(_ a: [String], _ sep: String) -> String { a.joined(separator: sep) }

// `super.value()` on a resilient base: `bl method lookup function`, then
// `blr x0` with self in x20. x0 is the call's target.
public final class Derived: Base {
    public override func value() -> Int { super.value() &+ 7 }
}

// A class method and a required initializer reached through self's
// vtable take the metatype in x20 (`ldr x8, [x20]; ...; mov x20, x8`):
// the receiver is `type(of: self)`, not `self`.
open class Shape {
    public var sides: Int
    public required init(sides: Int) { self.sides = sides }
    open class func kind() -> Int { 1 }
    open func clone() -> Shape { type(of: self).init(sides: sides &+ 1) }
    open func area(_ n: Int) -> Int { sides &* n }
    public final func both() -> Int { area(2) &+ Self.kind() }
}
open class Square: Shape {
    open override class func kind() -> Int { 4 }
}
