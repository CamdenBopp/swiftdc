// Sprint 221 (X07): the count of a native Set parameter.
// A Set whose element can never be a class is always native: its one
// word is the storage object, whose count is the word after the 16-byte
// heap header. -O reads it inline:
//   setCountPlus: ldr x8, [x0, #0x10]; add x0, x8, #1   -> s.count + 1
//   setIsEmpty:   ldr x8, [x0, #0x10]; cmp; cset        -> s.count == 0
//   setSecond:    ldr x8, [x1, #0x10]; mul              -> s.count * x
// The word at 0x18 is the capacity, which setCapacity reads: s.capacity
// + 2. A Set of a class may be a bridged NSSet: setObjects tests the
// bridge bits first and is not claimed. A generic, Optional or inout
// set has no storage layout here.
public final class SCKey: Hashable {
    public static func == (a: SCKey, b: SCKey) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) {}
}
@inline(never) public func setCountPlus(_ s: Set<Int>) -> Int { s.count &+ 1 }
@inline(never) public func setIsEmpty(_ s: Set<String>) -> Bool { s.isEmpty }
@inline(never) public func setSecond(_ x: Int, _ s: Set<Double>) -> Int { s.count &* x }
@inline(never) public func setCapacity(_ s: Set<Int>) -> Int { s.capacity &+ 2 }
@inline(never) public func setObjects(_ s: Set<SCKey>) -> Int { s.count &+ 3 }
@inline(never) public func setGeneric<E>(_ s: Set<E>) -> Int { s.count &+ 4 }
@inline(never) public func setOptional(_ s: Set<Int>?) -> Int { (s?.count ?? 0) &+ 5 }
@inline(never) public func setInout(_ s: inout Set<Int>) -> Int { s.count &+ 6 }
