// Probe 5: where a new task starts. The isolation of a Task's closure reaches
// swift_task_create as an option record (GenConcurrency.cpp), not as an argument.
// Own code, written for this review.
@inline(never) public func sink(_ a: Int, _ b: Int) { print(a, b) }
@MainActor public var mainState = 0

public actor Box {
    var v = 0
    public init() {}
    // The closure is isolated to self: the record carries (self, 0).
    public func spawn(_ n: Int) { Task { self.v &+= n; sink(self.v, 1) } }
}
// The record carries the main executor.
@MainActor public func spawnMain(_ n: Int) { Task { mainState &+= n; sink(mainState, 2) } }
// No isolation: no serial-executor record.
public func spawnPlain(_ n: Int) { Task { sink(n, 3) } }
public func spawnDetached(_ n: Int) { Task.detached { sink(n, 4) } }
// A group child carries the group record.
public func spawnGroup(_ n: Int) async -> Int {
    await withTaskGroup(of: Int.self) { g in
        g.addTask { n &* 2 }
        var t = 0
        for await x in g { t &+= x }
        return t
    }
}
