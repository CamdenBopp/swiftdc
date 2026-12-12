// Sprint 219 (X05): the count of a native Array parameter.
// An Array whose element is never a class or Objective-C existential
// always has native storage: its one word is the storage object, whose
// count is the word after the 16-byte heap header. -O reads it inline:
//   countPlus:   ldr x8, [x0, #0x10]; add x0, x8, #1     -> a.count + 1
//   isEmpty:     ldr x8, [x0, #0x10]; cmp x8, #0; cset   -> a.count == 0
//   second:      ldr x8, [x1, #0x10]; mul                -> b.count * x
// The word at 0x18 is the capacity shifted left with a flag: capacityOf
// reads it and is no count. An Array of a class may be a bridged
// NSArray, so countObjects tests the bridge bits first and is not
// claimed. A generic element, an Optional array, an inout array and a
// one-pointer struct that is no Array have no storage layout here.
public final class ACNode {}
public struct ACWrap { public var p: UnsafeRawPointer }
@inline(never) public func countPlus(_ a: [Int]) -> Int { a.count &+ 1 }
@inline(never) public func isEmptyInts(_ a: [Int]) -> Bool { a.isEmpty }
@inline(never) public func countStrings(_ a: [String]) -> Int { a.count &+ 2 }
@inline(never) public func second(_ x: Int, _ b: [Double]) -> Int { b.count &* x }
@inline(never) public func capacityOf(_ a: [Int]) -> Int { a.capacity }
@inline(never) public func countObjects(_ a: [ACNode]) -> Int { a.count &+ 3 }
@inline(never) public func countGeneric<T>(_ a: [T]) -> Int { a.count &+ 4 }
@inline(never) public func countOptional(_ a: [Int]?) -> Int { (a?.count ?? 0) &+ 5 }
@inline(never) public func countInout(_ a: inout [Int]) -> Int { a.count &+ 6 }
@inline(never) public func wrapWord(_ w: ACWrap) -> Int { w.p.load(fromByteOffset: 16, as: Int.self) &+ 7 }
