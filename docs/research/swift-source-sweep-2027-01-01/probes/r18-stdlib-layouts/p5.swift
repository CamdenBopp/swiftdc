// Probe 5: a literal whose element is read before a write and used after it; string-keyed enums.
public var gInts: [Int] = []
public var gAnyBox: Any = 0
@inline(never) public func sinkInts(_ a: [Int]) { gInts = a }
public final class Counter {
  public var n = 0
  public init() {}
  // the array holds the old n; the sink is called after n changed
  public func snapshotThenBump() { let a = [n, 2]; n = 99; sinkInts(a) }
}
public func snapshotThenSet(_ c: Counter) { let a = [c.n, 2]; c.n = 99; sinkInts(a) }
public var gN = 5
public func snapshotGlobal() { let a = [gN, 2]; gN = 99; sinkInts(a) }

public enum Key: String { case alpha, beta, gamma, delta }
public func keyOf(_ s: String) -> Key? { Key(rawValue: s) }
public func rawOf(_ k: Key) -> String { k.rawValue }
public enum Coding: String, CodingKey { case identifier, displayName, createdAt }
public func codingOf(_ s: String) -> Coding? { Coding(stringValue: s) }
public func emptyArr() { sinkInts([]) }
public func optCount(_ a: [Int]?) -> Int { a?.count ?? -1 }
public func twoCounts(_ a: [Int], _ b: [String]) -> Int { a.count &+ b.count }
public func lastInt(_ a: [Int]) -> Int { a[a.count &- 1] }
public func dictAnyCount(_ d: [String: AnyObject]) -> Int { d.count }
