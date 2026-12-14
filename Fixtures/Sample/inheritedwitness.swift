// Calls through an inherited protocol's witness table (sprint #126,
// G03-b). A table for P: Q holds the conforming type's Q table in the
// word for its base-protocol requirement (SILWitnessVisitor visits Self
// conformances in requirement-signature order, after the conformance
// descriptor), so `x.q()` on T: P loads word 1 of T's P table, then Q's
// requirement word. The order is canonical, not source order.

import Foundation

public protocol Base {
    func one() -> Int
    func two(_ n: Int) -> Int
}
public protocol Other {
    func other() -> Int
}
public protocol Child: Base {
    func own() -> Int
}
public protocol Both: Other, Base {
    func mine() -> Int
}
public protocol Grand: Child {}

@inline(never) public func sink(_ n: Int) { print(n) }

// TRUE: Base requirement 0 (one) through Child's word 1, the Base table.
@inline(never) public func callOne<T: Child>(_ x: T) -> Int { x.one() + 11 }
// TRUE: Base requirement 1 (two) with 12.
@inline(never) public func callTwo<T: Child>(_ x: T) -> Int { x.two(12) }
// TRUE: Child's own requirement 1 (word 2: word 1 is the Base table).
@inline(never) public func callOwn<T: Child>(_ x: T) -> Int { x.own() + 13 }
// TRUE: Both: Other, Base keeps Base first (canonical order): word 1 is
// the Base table (`ldr x1, [x2, #8]`), Base requirement 0.
@inline(never) public func bothOne<T: Both>(_ x: T) -> Int { x.one() + 14 }
// TRUE: word 2 is the Other table (`ldr x1, [x2, #0x10]`): Other
// requirement 0.
@inline(never) public func bothOther<T: Both>(_ x: T) -> Int { x.other() + 15 }
// TRUE: two hops, Grand -> Child -> Base: Base requirement 0.
@inline(never) public func grandOne<T: Grand>(_ x: T) -> Int { x.one() + 16 }
// TRUE: T's Other table is x4 and U's Child table x5; Base requirement 1
// through word 1 of x5, with 17.
@inline(never) public func secondTwo<T: Other, U: Child>(_ t: T, _ u: U) -> Int { t.other() + u.two(17) }

// TRUE: Stocked's requirement signature also holds `Self.Item: Other`,
// a table-taking entry whose subject is no Self; word 1 is still the
// Base table.
public protocol Stocked: Base {
    associatedtype Item: Other
    func item() -> Item
}
@inline(never) public func stockedOne<T: Stocked>(_ x: T) -> Int { x.one() + 21 }
// TRUE: an @objc base takes no witness table (its entry has no key
// argument), so word 1 of a Flagged table is still the Base table.
@objc public protocol Marked { func mark() -> Int }
public protocol Flagged: Base, Marked {}
@inline(never) public func flaggedOne<T: Flagged>(_ x: T) -> Int { x.one() + 22 }

// Controls. Keyed's base table is Hashable's, whose descriptor is in
// another image (an indirect pointer): `hashValue + 18` stays unresolved.
public protocol Keyed: Hashable { func key() -> Int }
@inline(never) public func hashIt<T: Keyed>(_ x: T) -> Int { x.hashValue + 18 }
// An associated type's conformance is no base table: its table comes from
// swift_getAssociatedConformanceWitness, not a word load.
public protocol Holder { associatedtype Item: Base; func item() -> Item }
@inline(never) public func viaAssoc<T: Holder>(_ x: T) -> Int { x.item().one() + 19 }
