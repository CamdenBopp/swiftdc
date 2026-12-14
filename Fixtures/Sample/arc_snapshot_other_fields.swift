// Each consuming method computes from an entry field in its own register,
// then returns across the call made by deinit. The returned value belongs to
// the incoming self even after a call invalidates the spelling self.field.
@inline(never) public func snapshotOtherObserve(_ value: Int) { print(value) }

public struct SnapshotDouble: ~Copyable {
    public var count: Int
    public var rate: Double
    public init(_ count: Int, _ rate: Double) { self.count = count; self.rate = rate }
    deinit { snapshotOtherObserve(count) }
    public consuming func adjusted(_ bias: Double) -> Double { rate + bias }
}

public struct SnapshotBool: ~Copyable {
    public var flag: Bool
    public var stamp: Int
    public init(_ flag: Bool, _ stamp: Int) { self.flag = flag; self.stamp = stamp }
    deinit { snapshotOtherObserve(stamp) }
    public consuming func read() -> Bool { flag }
}

public struct SnapshotNarrow: ~Copyable {
    public var part: Int32
    public var stamp: Int
    public init(_ part: Int32, _ stamp: Int) { self.part = part; self.stamp = stamp }
    deinit { snapshotOtherObserve(stamp) }
    public consuming func add(_ bias: Int32) -> Int32 { part &+ bias }
}
