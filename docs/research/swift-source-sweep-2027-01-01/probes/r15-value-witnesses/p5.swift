// Probe 5: metadata that reaches a value-witness call some other way than a formal or an accessor.
public struct Box<T> {
    public var v: T
    public var n: Int
    @inline(never) public func get() -> T { v }                       // T from Self metadata + 0x10
    @inline(never) public mutating func put(_ x: T) { v = x }
}
public enum Slot<T> { case full(T), empty, closed }                   // single payload, two empty cases
@inline(never) public func isFull<T>(_ s: Slot<T>) -> Bool { if case .full = s { return true }; return false }
@inline(never) public func pairUp<A, B>(_ a: A, _ b: B) -> (A, B) { (a, b) }          // tuple metadata
@inline(never) public func swapPair<A, B>(_ p: (A, B)) -> (B, A) { (p.1, p.0) }
@inline(never) public func later<T>(_ x: T) -> () -> T { { x } }                      // T captured in a box
@inline(never) public func arr<T>(_ x: T, _ n: Int) -> [T] { Array(repeating: x, count: n) }
public protocol Shape { associatedtype Unit; var unit: Unit { get } }
@inline(never) public func unitOf<S: Shape>(_ s: S) -> S.Unit { s.unit }              // associated type metadata
@inline(never) public func dyn(_ x: Any) -> Int { MemoryLayout.size(ofValue: x) }
@inline(never) public func open(_ x: any Shape) -> Any { x.unit }                     // opened existential
