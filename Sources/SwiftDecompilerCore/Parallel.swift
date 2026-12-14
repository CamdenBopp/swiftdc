import Foundation
import Synchronization

/// Data-parallel helpers for pure per-item work over a whole image.
///
/// Results come back in input order, so output never depends on scheduling;
/// only work whose result is a pure function of its input belongs here.
enum Parallel {
    /// `items.map(transform)`, computed in chunks across the cores.
    static func map<T: Sendable, R: Sendable>(
        _ items: [T], chunk: Int = 256, _ transform: @Sendable (T) -> R
    ) -> [R] {
        guard items.count > chunk else { return items.map(transform) }
        let chunks = (items.count + chunk - 1) / chunk
        let parts = Mutex<[Int: [R]]>([:])
        DispatchQueue.concurrentPerform(iterations: chunks) { index in
            let low = index * chunk, high = min(low + chunk, items.count)
            let part = items[low..<high].map(transform)
            parts.withLock { $0[index] = part }
        }
        return parts.withLock { parts in (0..<chunks).flatMap { parts[$0] ?? [] } }
    }

    /// `range.map(transform)` in input order, with each chunk of consecutive
    /// indices handed to one call so it can set up per-thread state (a
    /// decoder) once.
    static func mapChunks<R: Sendable>(
        _ range: Range<Int>, chunk: Int, _ transform: @Sendable (Range<Int>) -> [R]
    ) -> [R] {
        guard range.count > chunk else { return transform(range) }
        let chunks = (range.count + chunk - 1) / chunk
        let parts = Mutex<[Int: [R]]>([:])
        DispatchQueue.concurrentPerform(iterations: chunks) { index in
            let low = range.lowerBound + index * chunk, high = min(low + chunk, range.upperBound)
            let part = transform(low ..< high)
            parts.withLock { $0[index] = part }
        }
        return parts.withLock { parts in (0..<chunks).flatMap { parts[$0] ?? [] } }
    }

    /// The stack a function's analysis runs on. In a debug build
    /// `renderValue` alone takes 22 KB a frame and nests eight deep under
    /// `enrichCallArguments`, and a dispatch worker or a test's thread has
    /// 512 KB: twice a new case in the renderer overflowed it. The size is
    /// virtual, committed as it is touched.
    static let analysisStackSize = 64 * 1024 * 1024

    /// How many threads `onLargeStack` has started, for tests of where the
    /// analysis runs.
    static let largeStackThreadsStarted = Atomic<Int>(0)

    private static let largeStackKey = "swiftdc.analysis-stack"

    /// Whether the current thread is one `onLargeStack` started.
    static var isOnLargeStack: Bool { Thread.current.threadDictionary[largeStackKey] != nil }

    /// Runs `body` on a thread with `analysisStackSize` of stack and waits
    /// for it; on such a thread already, runs it in place. Probe context
    /// is carried over: task-locals do not cross a raw thread.
    static func onLargeStack<R>(_ body: () -> R) -> R {
        if isOnLargeStack { return body() }
        return withoutActuallyEscaping(body) { body in
            let box = LargeStackWork(body)
            let context = Probe.context
            let done = DispatchSemaphore(value: 0)
            let thread = Thread {
                Thread.current.threadDictionary[largeStackKey] = true
                box.run(in: context)
                done.signal()
            }
            thread.stackSize = analysisStackSize
            largeStackThreadsStarted.add(1, ordering: .relaxed)
            thread.start()
            done.wait()
            guard let result = box.result else {
                preconditionFailure("the large-stack thread signalled without a result")
            }
            return result
        }
    }

    /// Runs `body` on every item across the cores, for its side effect on a
    /// thread-safe cache.
    static func forEach<T: Sendable>(_ items: [T], chunk: Int = 256, _ body: @Sendable (T) -> Void) {
        _ = map(items, chunk: chunk) { body($0) }
    }
}

/// One piece of work handed to a large-stack thread and its result. The
/// starting thread waits for the other, so nothing is shared at once.
private final class LargeStackWork<R>: @unchecked Sendable {
    private var body: (() -> R)?
    private(set) var result: R?
    init(_ body: @escaping () -> R) { self.body = body }

    /// Runs the work once and lets go of it: the closure is the caller's,
    /// borrowed for the call, and the thread object outlives the call.
    func run(in context: (ProbeRecorder?, ProbeFunction?)) {
        guard let body else { return }
        result = Probe.withContext(context) { body() }
        self.body = nil
    }
}
