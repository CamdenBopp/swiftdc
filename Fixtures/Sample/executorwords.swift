// Runtime entries that take an executor reference by value (-Onone, -O,
// -Osize). A SerialExecutorRef or a TaskExecutorRef is two words, the
// executor's identity and its witness table (swift/include/swift/ABI/
// Executor.h:58-60), and each word takes a register of its own.
//
// `SerialRunner.run`: `u.runSynchronously(on:)` is emitted into the caller and
// lowers to
//     mov x2, x0   ; the SerialExecutor witness table, from its accessor
//     mov x0, x19  ; the job
//     mov x1, x20  ; self, the executor's identity
//     b swift_job_run
// True behaviour: swift_job_run(job, executor) takes three registers
// (swift/include/swift/Runtime/Concurrency.h:1136-1137).
//
// `TaskRunner.run`: the same with a TaskExecutorRef, three registers to
// swift_job_run_on_task_executor (Concurrency.h:1143-1144).
//
// `TaskRunner.runBoth`: the job, a SerialExecutorRef and a TaskExecutorRef,
// five registers to swift_job_run_on_serial_and_task_executor
// (Concurrency.h:1149-1152).
//
// `Closing.deinit`: an isolated deinit checks that it runs on its actor and
// reports when it does not:
//     mov x4, x21 ; mov x5, x22   ; the executor's two words
//     bl swift_task_reportUnexpectedExecutor
// True behaviour: the file name, its length, whether it is ASCII, the line
// and the executor, six registers (Concurrency.h:1237-1240).

public final class SerialRunner: SerialExecutor, @unchecked Sendable {
    public init() {}
    public func enqueue(_ job: consuming ExecutorJob) {
        run(UnownedJob(job))
    }
    @inline(never) public func run(_ u: UnownedJob) {
        u.runSynchronously(on: self.asUnownedSerialExecutor())
    }
    public func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
}

public final class TaskRunner: TaskExecutor, @unchecked Sendable {
    public init() {}
    public func enqueue(_ job: consuming ExecutorJob) {
        run(UnownedJob(job))
    }
    @inline(never) public func run(_ u: UnownedJob) {
        u.runSynchronously(on: self.asUnownedTaskExecutor())
    }
    @inline(never) public func runBoth(_ u: UnownedJob, _ s: UnownedSerialExecutor) {
        u.runSynchronously(isolatedTo: s, taskExecutor: self.asUnownedTaskExecutor())
    }
}

@inline(never) func note(_ value: Int) { print(value) }

public actor Closing {
    var value = 4
    public init() {}
    isolated deinit { note(value) }
}
