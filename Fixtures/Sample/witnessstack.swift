// A generic function's witness table once the general registers are
// full. Its polymorphic arguments follow the formals in order, each one
// pointer: T's metadata, then a table per conformance requirement. With
// six Ints and a T, the value's address is x6, the metadata x7, and the
// table is the first eight bytes above the entry sp. A Float formal is in
// v0 throughout: the other bank is not touched.
// Built at -Onone, -O and -Osize.

public protocol Weigh { func weight() -> Int }
public protocol Tag { func tag() -> Int }
@inline(never) public func note(_ n: Int) { print(n) }

// Everything in registers: t in x5, metadata x6, table x7.
@inline(never) public func five<T: Weigh>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int,
                                           _ x: Float, _ t: T) -> Int { note(1); return t.weight() &+ a }
// The table is on the stack: t in x6, metadata x7, Weigh's table at sp.
@inline(never) public func six<T: Weigh>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
                                          _ x: Float, _ t: T) -> Int { note(2); note(2); return t.weight() &+ a }
// Two tables on the stack, in the signature's own order, which sorts
// Tag before Weigh: Tag's at sp and Weigh's at sp + 8. This calls
// Weigh's requirement, through the second slot.
@inline(never) public func sixTwo<T: Weigh & Tag>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
                                                  _ x: Float, _ t: T) -> Int {
    note(3); note(3); note(3); return t.weight() &+ a
}
// The same two, calling Tag's requirement through the first slot.
@inline(never) public func sixTwoTag<T: Weigh & Tag>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
                                                     _ x: Float, _ t: T) -> Int {
    for n in 0 ..< 7 { note(n) }; return t.tag() &+ a
}
// One table in x7 and the other on the stack: t in x5, metadata x6,
// Tag's table x7, Weigh's at sp. Calls Weigh's requirement.
@inline(never) public func fiveTwo<T: Weigh & Tag>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int,
                                                   _ x: Float, _ t: T) -> Int {
    for n in 0 ..< 4 { note(n) }; return t.weight() &+ a
}
// The metadata itself is on the stack (t is in x7). Declined: a table
// is placed only behind metadata that is in a register.
@inline(never) public func seven<T: Weigh>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                            _ x: Float, _ t: T) -> Int { for n in 0 ..< 5 { note(n) }; return t.weight() &+ a }
// The value's address is on the stack too. Declined.
@inline(never) public func eight<T: Weigh>(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                            _ x: Float, _ t: T) -> Int { for n in 0 ..< 6 { note(n) }; return t.weight() &+ a }
