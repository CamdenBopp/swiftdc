public final class K { public init() {} }
private enum State { case payload(K), other(K), idle, running }   // same simple name, payload enum
@inline(never) private func bIsRunning(_ s: State) -> Bool { if case .running = s { return true }; return false }
@inline(never) private func bMake() -> State { .idle }
@inline(never) public func usePrivateB() -> Bool { bIsRunning(bMake()) }
