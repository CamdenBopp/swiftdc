// Probe 1: value operations on a generic parameter through T's value witness table.
public struct Pair<T> { public var a: T; public var b: T }
public enum Either<L, R> { case left(L), right(R) }

@inline(never) public func copyOut<T>(_ x: T) -> T { x }
@inline(never) public func assign<T>(_ d: inout T, _ s: T) { d = s }
@inline(never) public func takeIn<T>(_ d: inout T, _ s: consuming T) { d = s }
@inline(never) public func sizeOf<T>(_: T.Type) -> Int { MemoryLayout<T>.size }
@inline(never) public func strideOf<T>(_: T.Type) -> Int { MemoryLayout<T>.stride }
@inline(never) public func alignOf<T>(_: T.Type) -> Int { MemoryLayout<T>.alignment }
@inline(never) public func isNil<T>(_ x: T?) -> Bool { x == nil }
@inline(never) public func makeNil<T>(_: T.Type) -> T? { nil }
@inline(never) public func wrap<T>(_ x: T) -> T? { x }
@inline(never) public func unwrapOr<T>(_ x: T?, _ d: T) -> T { x ?? d }
@inline(never) public func swapTwo<T>(_ a: inout T, _ b: inout T) { let t = a; a = b; b = t }
@inline(never) public func pairFirst<T>(_ p: Pair<T>) -> T { p.a }
@inline(never) public func pairSecond<T>(_ p: Pair<T>) -> T { p.b }
@inline(never) public func isLeft<L, R>(_ e: Either<L, R>) -> Bool { if case .left = e { return true }; return false }
@inline(never) public func existCopy(_ x: Any) -> Any { x }
@inline(never) public func existAssign(_ d: inout Any, _ s: Any) { d = s }
@inline(never) public func sink<T>(_ x: T) {}
@inline(never) public func twice<T>(_ x: T) { sink(x); sink(x) }
@inline(never) public func countNil<T>(_ xs: [T?]) -> Int { var n = 0; for x in xs where x == nil { n += 1 }; return n }
