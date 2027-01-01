// Enums whose descriptor's parent is not a module or a type: private (anonymous
// context), declared in an extension, local to a function. Plus a same-named
// private pair, one with payloads and one without.
public struct Host { public var n = 0; public init() {} }
extension Host {
    public enum Kind { case a, b, c }                     // parent: extension context
    @inline(never) public func isB(_ k: Kind) -> Bool { k == .b }
    @inline(never) public func makeC() -> Kind { .c }
}
public enum Top { case a, b, c }
@inline(never) public func topIsB(_ k: Top) -> Bool { k == .b }           // control: names Top.b
private enum State { case idle, running, done }           // parent: anonymous context
@inline(never) private func stateIsRunning(_ s: State) -> Bool { s == .running }
@inline(never) private func makeDone() -> State { .done }
@inline(never) public func usePrivate(_ n: Int) -> Bool { stateIsRunning(n == 1 ? .running : makeDone()) }
public struct Model {
    private enum Phase { case one, two, three }           // private nested: anonymous context under a type
    private var phase: Phase = .one
    public var k: Int = 0
    public init() {}
    @inline(never) public func isTwo() -> Bool { phase == .two }
    @inline(never) public mutating func toThree() { phase = .three }
}
@inline(never) public func localEnum(_ n: Int) -> Int {
    enum Local { case x, y, z }                           // local type
    @inline(never) func pick(_ n: Int) -> Local { n == 0 ? .x : (n == 1 ? .y : .z) }
    @inline(never) func isY(_ l: Local) -> Bool { l == .y }
    return isY(pick(n)) ? 1 : 2
}
// Conformance extension case: enum in a constrained extension of a generic type.
public struct Box<T> { public var v: T }
extension Box where T == Int {
    public enum Mode { case fast, slow }
    @inline(never) public func isSlow(_ m: Mode) -> Bool { m == .slow }
}
// Generic context: non-generic-looking enum nested in a generic type.
public struct G<T> {
    public enum Kind { case p, q, r }
    @inline(never) public func isQ(_ k: Kind) -> Bool { k == .q }
}
@inline(never) public func gIsQ(_ k: G<Int>.Kind) -> Bool { k == .q }
@inline(never) public func gMakeR() -> G<Int>.Kind { .r }
