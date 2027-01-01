// Probe I: an @objc enum's tag is its raw value, not its declaration index. Own code.
import Foundation
@objc public enum Level: Int { case low = 1, mid = 5, high = 10 }
@objc public enum Phase: Int { case idle = 1, busy = 2, done = 0 }
@inline(never) public func note(_ x: Int) { print(x) }
@inline(never) public func isLow(_ l: Level) -> Bool { l == .low }
@inline(never) public func isBusy(_ p: Phase) -> Bool { p == .busy }
@inline(never) public func isIdle(_ p: Phase) -> Bool { p == .idle }
@inline(never) public func isDone(_ p: Phase) -> Bool { p == .done }
@inline(never) public func pick(_ p: Phase) -> Int { switch p { case .idle: note(11); return 3; case .busy: note(22); return 4; case .done: note(33); return 5 } }
@inline(never) public func makeBusy() -> Phase { .busy }
@inline(never) public func makeIdle() -> Phase { .idle }
@inline(never) public func send(_ p: Phase) { note(p.rawValue) }
@inline(never) public func sendIdle() { send(.idle) }
@inline(never) public func sendDone() { send(.done) }
public final class Holder { public var phase: Phase = .idle; public init() {}
  @inline(never) public func setBusy() { phase = .busy }
  @inline(never) public func isIdleNow() -> Bool { phase == .idle } }
