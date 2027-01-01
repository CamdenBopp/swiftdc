// Built with -enable-library-evolution. Dir is frozen (fixed layout); Mode and RP are resilient.
@frozen public enum Dir { case n, e, s, w }
@inline(never) public func apply(_ f: (Int) -> Int) -> Int { f(1) }
@inline(never) public func apply2(_ f: (Int, Int) -> Bool) -> Bool { f(1, 2) }
@inline(never) public func applyD(_ f: (Dir) -> Int) -> Int { f(.e) }
@inline(never) public func sinkInt(_ x: Int) { print(x) }

// A closure that returns an Int constant inside a function that returns Dir.
@inline(never) public func outerReturnsDir(_ k: Int) -> Dir {
    let v = apply { _ in 2 }
    return v == k ? .n : .w
}
// A closure over (Int, Int) inside a function whose second formal is Dir.
@inline(never) public func outerTakesDir(_ x: Int, _ d: Dir) -> Bool {
    apply2 { a, b in b == 2 }
}
// A closure over Dir inside a function whose formals are Ints.
@inline(never) public func outerTakesInts(_ x: Int, _ y: Int) -> Int {
    applyD { d in d == .s ? 10 : 20 }
}
// A local function that returns Int inside a function that returns Dir, and the reverse.
@inline(never) public func outerLocal(_ k: Int) -> Dir {
    @inline(never) func three() -> Int { 3 }
    return three() == k ? .e : .s
}
@inline(never) public func outerLocal2(_ k: Int) -> Int {
    @inline(never) func pick() -> Dir { .w }
    @inline(never) func isE(_ a: Int, _ d: Dir) -> Bool { a == 1 }
    return isE(k, pick()) ? 1 : 2
}

// Resilient enums of this module.
public enum Mode { case a, b, c }
public enum RP { case p(Int), x, y }
@inline(never) public func modeIsB(_ m: Mode) -> Bool { if case .b = m { return true }; return false }
@inline(never) public func modeMakeC() -> Mode { .c }
@inline(never) public func rpIsY(_ r: RP) -> Bool { if case .y = r { return true }; return false }
@inline(never) public func rpMakeX() -> RP { .x }
@inline(never) public func rpMakeP() -> RP { .p(7) }
@inline(never) public func modeAfter(_ m: Mode, _ k: Int) { sinkInt(k) }
public struct Keep { public var m: Mode; public var n: Int
    @inline(never) public func isC() -> Bool { if case .c = m { return true }; return false } }
