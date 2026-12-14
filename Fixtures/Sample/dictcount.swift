// Sprint 220 (X06): the count of a native Dictionary parameter.
// A Dictionary whose key or value can never be a class is always native:
// its one word is the storage object, whose count is the word after the
// 16-byte heap header. -O reads it inline:
//   dictCountPlus: ldr x8, [x0, #0x10]; add x0, x8, #1   -> d.count + 1
//   dictIsEmpty:   ldr x8, [x0, #0x10]; cmp; cset        -> d.count == 0
//   dictValueClass: the key is a String, so native whatever the value.
// The word at 0x18 is the capacity, which dictCapacity reads: d.capacity
// + 2. With a class key and a class value the dictionary may be a
// bridged NSDictionary: dictClassBoth tests the bridge bits first and
// is not claimed. A generic, Optional or inout dictionary has no
// storage layout here.
public final class DCNode {}
public final class DCKey: Hashable {
    public static func == (a: DCKey, b: DCKey) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) {}
}
@inline(never) public func dictCountPlus(_ d: [Int: Int]) -> Int { d.count &+ 1 }
@inline(never) public func dictIsEmpty(_ d: [String: Double]) -> Bool { d.isEmpty }
@inline(never) public func dictValueClass(_ d: [String: DCNode]) -> Int { d.count &+ 3 }
@inline(never) public func dictKeyClass(_ x: Int, _ d: [DCKey: Int]) -> Int { d.count &* x }
@inline(never) public func dictCapacity(_ d: [Int: Int]) -> Int { d.capacity &+ 2 }
@inline(never) public func dictClassBoth(_ d: [DCKey: DCNode]) -> Int { d.count &+ 5 }
@inline(never) public func dictGeneric<K, V>(_ d: [K: V]) -> Int { d.count &+ 6 }
@inline(never) public func dictOptional(_ d: [Int: Int]?) -> Int { (d?.count ?? 0) &+ 7 }
@inline(never) public func dictInout(_ d: inout [Int: Int]) -> Int { d.count &+ 8 }
