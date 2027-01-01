// Probe 2: structured concurrency, continuations, executors.
public enum E2: Error { case bad }
public actor Counter {
  var n = 0
  public init() {}
  @inline(never) public func bump(_ by: Int) -> Int { n &+= by; return n }
}
@inline(never) public func leaf(_ n: Int) async -> Int { n &+ 1 }
@inline(never) public func leafThrows(_ n: Int) async throws -> Int { if n == 9 { throw E2.bad }; return n &+ 1 }
@inline(never) func sink(_ c: CheckedContinuation<Int, Never>) { c.resume(returning: 41) }
@inline(never) func sinkU(_ c: UnsafeContinuation<Int, Error>) { c.resume(throwing: E2.bad) }

// async let: swift_asyncLet_begin, swift_asyncLet_get, swift_asyncLet_finish
@inline(never) public func twoLets(_ n: Int) async -> Int {
  async let a = leaf(n)
  async let b = leaf(n &+ 10)
  return await a &+ b
}
// throwing async let: the error comes back in x20 of the continuation
@inline(never) public func throwingLet(_ n: Int) async throws -> Int {
  async let a = leafThrows(n)
  return try await a &+ 3
}
// task group: swift_taskGroup_initialize, addTask, next, destroy
@inline(never) public func group(_ n: Int) async -> Int {
  await withTaskGroup(of: Int.self) { g in
    for i in 0..<n { g.addTask { await leaf(i) } }
    var s = 0
    for await v in g { s &+= v }
    return s
  }
}
// unstructured tasks: swift_task_create
@inline(never) public func spawn(_ n: Int) -> Task<Int, Never> { Task { await leaf(n) } }
@inline(never) public func spawnDetached(_ n: Int) -> Task<Int, Never> { Task.detached(priority: .high) { await leaf(n &* 2) } }
@inline(never) public func awaitTask(_ t: Task<Int, Never>) async -> Int { await t.value }
// continuations
@inline(never) public func checked() async -> Int { await withCheckedContinuation { c in sink(c) } }
@inline(never) public func unsafeThrowing() async throws -> Int { try await withUnsafeThrowingContinuation { c in sinkU(c) } }
// executor hops
@inline(never) public func onActor(_ c: Counter, _ n: Int) async -> Int { await c.bump(n) }
@MainActor @inline(never) public func onMain(_ n: Int) async -> Int { await leaf(n) &+ 1 }
@inline(never) public func toMain(_ n: Int) async -> Int { await onMain(n) }
@inline(never) public func isolatedParam(_ c: isolated Counter, _ n: Int) async -> Int { c.bump(n) &+ (await leaf(n)) }
// cancellation and sleep
@inline(never) public func cancellable(_ n: Int) async throws -> Int {
  try await withTaskCancellationHandler { try await Task.sleep(nanoseconds: 5); return n } onCancel: { }
}
