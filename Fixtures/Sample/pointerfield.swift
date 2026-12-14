// Sprint L01-e: a typed pointer as a struct's one field, and a type that
// only starts with a pointer's spelling.
//
// A struct of one `UnsafePointer<Int>` is direct in one general register
// (IRGen's GenStruct adds each field's own schema), so `addr` has the
// pointer in x0 and k in x1. Nothing here proves the memory behind the
// pointer, so a pointee read stays unknown.
//
// `UnsafePointer<Int>.Type` is a thin metatype: no register. The formal
// after it is in x0.

public struct P { public var p: UnsafePointer<Int> }
public struct M { public var p: UnsafeMutablePointer<Int> }
public struct R { public var p: UnsafeRawPointer }
public struct B { public var p: UnsafeBufferPointer<Int> }
public final class Box { public var v = 0 }
public struct W { public weak var b: Box? }
public struct T { public var t: UnsafePointer<Int>.Type; public var n: Int }

/// The pointer's address plus k.
@inline(never) public func addr(_ p: P, _ k: Int) -> Int { Int(bitPattern: p.p) &+ k }
/// The pointer's address minus k.
@inline(never) public func addrMutable(_ p: M, _ k: Int) -> Int { Int(bitPattern: p.p) &- k }
/// The pointer's address times k.
@inline(never) public func addrRaw(_ p: R, _ k: Int) -> Int { Int(bitPattern: p.p) &* k }
/// The Int the pointer points at, plus k: memory no one here proves.
@inline(never) public func read(_ p: P, _ k: Int) -> Int { p.p.pointee &+ k }
/// A buffer pointer is two words (start, count): count plus k.
@inline(never) public func count(_ p: B, _ k: Int) -> Int { p.p.count &+ k }
/// Weak storage is passed by address: the box's v (0 when gone) plus k.
@inline(never) public func weakly(_ p: W, _ k: Int) -> Int { (p.b?.v ?? 0) &+ k }
/// k times 9: the metatype takes no register, so k is in x0.
@inline(never) public func afterMeta(_ t: UnsafePointer<Int>.Type, _ k: Int) -> Int { k &* 9 }
/// k times 11.
@inline(never) public func afterMutableMeta(_ t: UnsafeMutablePointer<Int>.Type, _ k: Int) -> Int { k &* 11 }
/// n minus k: the metatype field is empty, so n is the struct's one word.
@inline(never) public func metaField(_ t: T, _ k: Int) -> Int { t.n &- k }
