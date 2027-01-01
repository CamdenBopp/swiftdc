// Probe 6: concurrency runtime entry points reached from client code.
public enum Keys { @TaskLocal public static var depth: Int = 0 }
@inline(never) public func work(_ x: Int) async -> Int { x &+ 1 }
@inline(never) public func spawn(_ x: Int, _ pad: Int) -> Task<Int, Never> { Task { await work(x) } }
@inline(never) public func detached(_ x: Int) -> Task<Int, Never> { Task.detached(priority: .high) { await work(x) } }
@inline(never) public func letPair(_ x: Int) async -> Int { async let a = work(x); async let b = work(x &+ 1); return await a &+ b }
@inline(never) public func group(_ n: Int) async -> Int {
    await withTaskGroup(of: Int.self) { g in
        for i in 0..<n { g.addTask { await work(i) } }
        var s = 0
        for await v in g { s &+= v }
        return s
    }
}
@inline(never) public func cont(_ x: Int) async -> Int { await withCheckedContinuation { c in c.resume(returning: x) } }
@inline(never) public func ucont(_ x: Int) async throws -> Int { try await withUnsafeThrowingContinuation { c in c.resume(returning: x) } }
@inline(never) public func cancelled(_ a: Int) -> Bool { Task.isCancelled }
@inline(never) public func cancelH(_ x: Int) async -> Int { await withTaskCancellationHandler { await work(x) } onCancel: { print("c") } }
@inline(never) public func local(_ x: Int) async -> Int { await Keys.$depth.withValue(x) { await work(Keys.depth) } }
@inline(never) public func prio(_ a: Int) -> UInt8 { Task.currentPriority.rawValue }
@inline(never) public func cancelTask(_ t: Task<Int, Never>, _ pad: Int) { t.cancel() }
@inline(never) public func value(_ t: Task<Int, Never>) async -> Int { await t.value }
@MainActor public final class UI { public var n = 0; public func bump() { n += 1 } }
@inline(never) public func hop(_ u: UI) async { await u.bump() }
@inline(never) public func sleepy() async throws { try await Task.sleep(nanoseconds: 5) }
