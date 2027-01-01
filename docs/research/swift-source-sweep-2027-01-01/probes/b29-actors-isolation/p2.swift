// Probe 2: the implicit isolation parameter outside the plain async free function,
// isolated deinit, task locals. Own code, written for this review.
@inline(never) public func sink(_ a: Int, _ b: Int) { print(a, b) }
@MainActor public var mainState = 0
@MainActor public func onMain(_ n: Int) async -> Int { mainState &+= n; return mainState }

// A defer body is a synchronous local function; SILGen gives it the enclosing
// nonsending isolation (SILGenConcurrency.cpp: assert(F.isAsync() || F.isDefer())).
nonisolated(nonsending) public func nsDefer(_ a: Int, _ b: Int) async -> Int {
    var t = a
    defer { sink(t, b) }
    t &+= await onMain(b)
    return t
}

// A closure value of nonsending type: the caller passes the actor words first.
public func takes(_ f: nonisolated(nonsending) (Int, Int) async -> Int) async -> Int { await f(7, 9) }
@MainActor public func mainTakes(_ f: nonisolated(nonsending) (Int, Int) async -> Int) async -> Int { await f(7, 9) }

nonisolated(nonsending) public func ns2(_ a: Int, _ b: Int) async -> Int { a &- b }
@concurrent public func cc2(_ a: Int, _ b: Int) async -> Int { a &- b }

public actor Box {
    var v = 0
    public init() {}
    // The caller is isolated to self: it passes (self, witness table) then the formals.
    public func callsNS(_ a: Int, _ b: Int) async -> Int { await ns2(b, a) &+ v }
    public func callsCC(_ a: Int, _ b: Int) async -> Int { await cc2(b, a) &+ v }
}
@MainActor public func mainCallsNS(_ a: Int, _ b: Int) async -> Int { await ns2(b, a) &+ mainState }
@concurrent public func plainCallsNS(_ a: Int, _ b: Int) async -> Int { await ns2(b, a) &+ 1 }

// Protocol with a nonsending requirement; the witness is @concurrent and vice versa.
public protocol Work {
    nonisolated(nonsending) func run(_ a: Int, _ b: Int) async -> Int
    @concurrent func go(_ a: Int, _ b: Int) async -> Int
}
public struct W1: Work {
    public var k: Int
    @concurrent public func run(_ a: Int, _ b: Int) async -> Int { a &- b &+ k }
    nonisolated(nonsending) public func go(_ a: Int, _ b: Int) async -> Int { a &- b &+ k }
}
public func useWork<T: Work>(_ w: T, _ a: Int, _ b: Int) async -> Int { await w.run(b, a) &+ (await w.go(a, b)) }

// Isolated deinit: the deallocating deinit hands the real one to swift_task_deinitOnExecutor.
@MainActor public final class Owner {
    var v = 3
    public init() {}
    isolated deinit { sink(v, 1) }
}
public actor Dying {
    var v = 4
    public init() {}
    isolated deinit { sink(v, 2) }
}

public enum TL { @TaskLocal public static var depth = 0 }
public func readTL() -> Int { TL.depth }
public func withTL(_ n: Int) -> Int { TL.$depth.withValue(n) { readTL() } }
public func withTLAsync(_ n: Int) async -> Int { await TL.$depth.withValue(n) { await onMain(readTL()) } }
