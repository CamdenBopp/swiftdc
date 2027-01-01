// Probe 1: executor references and hops. Own code, written for this review.
public actor Counter {
    var total = 0
    public init() {}
    public func bump(by n: Int) -> Int { total += n; return total }
}

// A custom serial executor: the hop's second word is a witness table.
public final class MyExec: SerialExecutor {
    public init() {}
    public func enqueue(_ job: consuming ExecutorJob) { job.runSynchronously(on: asUnownedSerialExecutor()) }
    public func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
}
public actor Custom {
    let exec = MyExec()
    var total = 0
    public init() {}
    public nonisolated var unownedExecutor: UnownedSerialExecutor { exec.asUnownedSerialExecutor() }
    public func bump(by n: Int) -> Int { total += n; return total }
}

@globalActor public actor MyGA { public static let shared = MyGA() }

@MyGA public var gaState = 0
@MainActor public var mainState = 0

@MyGA public func onGA(_ n: Int) async -> Int { gaState += n; return gaState }
@MainActor public func onMain(_ n: Int) async -> Int { mainState += n; return mainState }

// Caller outside any actor: hop to the default actor (identity = actor, impl = 0), then back to generic.
@concurrent public func callDefault(_ c: Counter, _ n: Int) async -> Int { await c.bump(by: n) &+ 1 }
@concurrent public func callCustom(_ c: Custom, _ n: Int) async -> Int { await c.bump(by: n) &+ 1 }
@concurrent public func callGA(_ n: Int) async -> Int { await onGA(n) &+ 1 }
@concurrent public func callMain(_ n: Int) async -> Int { await onMain(n) &+ 1 }

// isolated parameters: the actor is a formal, in its declared position.
public func withIso(_ n: Int, _ a: isolated Counter) async -> Int { a.total &+ n }
public func optIso(_ n: Int, _ a: isolated (any Actor)?) async -> Int { n &* 3 }
public func inheritIso(_ n: Int, isolation: isolated (any Actor)? = #isolation) async -> Int { n &* 5 }

extension Counter {
    public func useInherit(_ n: Int) async -> Int { await inheritIso(n) &+ total }
    public func useWithIso(_ n: Int) async -> Int { await withIso(n, self) }
}
@MainActor public func mainUsesInherit(_ n: Int) async -> Int { await inheritIso(n) &+ mainState }

// Actor whose async init hops to self after initialising.
public actor Late {
    var v: Int
    public init(_ n: Int) async { v = n; v &+= await onMain(n) }
}
