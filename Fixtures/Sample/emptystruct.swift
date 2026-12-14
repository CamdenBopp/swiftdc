// Sprint L02-b: an empty struct as a formal.
//
// A struct of no stored properties is laid out in zero bytes and travels
// in no register (IRGen's GenStruct adds nothing for it). The formals
// around it keep their own registers, and their own source positions.
//
// A struct is known empty by its type descriptor's field count, which
// the image keeps whatever reflection metadata it was built with. Built
// with `-disable-reflection-metadata`, `Solo` lays out no fields here
// either, and is not empty: it is one register.

public struct Empty {}
public struct Wrapper { public var e: Empty }
public struct Mixed { public var e: Empty; public var n: Int }
public struct Solo { public var a: Int }
public final class Hollow {}

/// k + 3: the empty formal takes no register, so k is in x0.
@inline(never) public func after(_ e: Empty, _ k: Int) -> Int { k &+ 3 }
/// a - b, with an empty formal between them: x0 and x1.
@inline(never) public func between(_ a: Int, _ e: Empty, _ b: Int) -> Int { a &- b }
/// k + 5: a struct whose one field is empty is empty too.
@inline(never) public func afterWrapped(_ w: Wrapper, _ k: Int) -> Int { k &+ 5 }
/// m.n * k: the empty field takes nothing, n is the struct's one word.
@inline(never) public func afterMixed(_ m: Mixed, _ k: Int) -> Int { m.n &* k }
/// s.a + k: Solo is one register, k the next.
@inline(never) public func afterSolo(_ s: Solo, _ k: Int) -> Int { s.a &+ k }
/// k + 9: an empty class is still a reference, in x0.
@inline(never) public func afterHollow(_ h: Hollow, _ k: Int) -> Int { k &+ 9 }
/// after(Empty(), k) + between(k, Empty(), 2).
@inline(never) public func caller(_ k: Int) -> Int { after(Empty(), k) &+ between(k, Empty(), 2) }
