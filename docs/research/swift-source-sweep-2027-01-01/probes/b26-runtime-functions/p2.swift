// Probe 2: runtime calls whose C declaration takes a two-word struct, and
// calls where IRGen passes undef for a parameter.
import Dispatch

@inline(never) func compute() -> Int { Int(getpid()) &* 3 }
// lazily initialised global: swift_once(token, fn, undef) in each accessor use
public let lazyGlobal: Int = compute()
// true behaviour: returns a + lazyGlobal; c is unused.
@inline(never) public func useGlobal(_ a: Int, _ b: Int, _ c: Int) -> Int { a &+ lazyGlobal }

public struct Box { public var x: Int; public var y: String }
// key path literal with no captured indices: swift_getKeyPath(pattern, undef)
@inline(never) public func keyPathFor(_ a: Int, _ b: Int) -> KeyPath<Box, Int> { \Box.x }
@inline(never) public func readKP(_ b: Box, _ k: KeyPath<Box, Int>) -> Int { b[keyPath: k] }

// custom serial executor: swift_job_run(job, SerialExecutorRef) is three registers
public final class QExec: SerialExecutor, @unchecked Sendable {
    let q = DispatchQueue(label: "q")
    public func enqueue(_ job: consuming ExecutorJob) {
        let u = UnownedJob(job)
        run(u)
    }
    @inline(never) public func run(_ u: UnownedJob) {
        u.runSynchronously(on: self.asUnownedSerialExecutor())
    }
    public func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
}
public final class TExec: TaskExecutor, @unchecked Sendable {
    public func enqueue(_ job: consuming ExecutorJob) {
        let u = UnownedJob(job)
        run(u)
    }
    @inline(never) public func run(_ u: UnownedJob) {
        u.runSynchronously(on: self.asUnownedTaskExecutor())
    }
    @inline(never) public func runBoth(_ u: UnownedJob, _ s: UnownedSerialExecutor) {
        u.runSynchronously(isolatedTo: s, taskExecutor: self.asUnownedTaskExecutor())
    }
}
public actor A {
    var n = 0
    public nonisolated func poke() { self.assumeIsolated { $0.n += 1 } }
    public nonisolated func check() { self.preconditionIsolated() }
}
