// A consuming value method receives two Int fields in registers. It computes
// the result before deinit calls record, and returns the saved result after.
// The saved fields are incoming values; `changed` shows why a value carried
// across a call cannot always be spelled as the current `self.first`.
@inline(never) public func record(_ value: Int) { print(value) }

public struct SnapshotLedger: ~Copyable {
    public var first: Int
    public var second: Int
    public init(_ first: Int, _ second: Int) { self.first = first; self.second = second }
    deinit { record(first) }

    public consuming func total(_ bias: Int) -> Int { first &* second &+ bias }
    public consuming func difference() -> Int { first &- second }
    public consuming func changed(_ replacement: Int) -> Int {
        let prior = first
        self.first = replacement
        return prior &+ self.first
    }
    public consuming func branched(_ flag: Bool) -> Int {
        let saved = first &+ second
        if flag { record(first); record(second) } else { record(second) }
        return saved
    }
}

@_cdecl("arc_snapshot_total")
public func oracleTotal(_ first: Int64, _ second: Int64, _ bias: Int64) -> Int64 {
    let item = SnapshotLedger(Int(first), Int(second))
    return Int64(item.total(Int(bias)))
}
@_cdecl("arc_snapshot_difference")
public func oracleDifference(_ first: Int64, _ second: Int64) -> Int64 {
    let item = SnapshotLedger(Int(first), Int(second))
    return Int64(item.difference())
}
@_cdecl("arc_snapshot_changed")
public func oracleChanged(_ first: Int64, _ second: Int64, _ replacement: Int64) -> Int64 {
    let item = SnapshotLedger(Int(first), Int(second))
    return Int64(item.changed(Int(replacement)))
}
@_cdecl("arc_snapshot_branched")
public func oracleBranched(_ first: Int64, _ second: Int64, _ flag: Bool) -> Int64 {
    let item = SnapshotLedger(Int(first), Int(second))
    return Int64(item.branched(flag))
}
