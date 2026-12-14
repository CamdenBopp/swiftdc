// A generic function returns its result through x8 whatever the type
// is: `copy<T>(_ x: T) -> T` is `void (ptr sret, ptr x, ptr %T)`. The
// caller owns the buffer and knows the type, because it passes T's
// metadata: with `type metadata for Swift.Int` in x1, the eight bytes
// at x8 after the call are that call's Int.
// Built at -Onone; optimized, the callers below specialize the callee.
// genericresult.s holds one authored caller.

public protocol Marked { var mark: Int { get } }
extension Int: Marked { public var mark: Int { self } }
public struct Trio { public var a: Int; public var b: Int; public var c: Int }
public final class Crate<T> { var held: T; init(_ held: T) { self.held = held } }

@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func sink(_ n: Int) { print(n) }
@inline(never) public func sinkByte(_ n: Int8) { print(n) }

@inline(never) public func copy<T>(_ x: T) -> T { note(1); return x }
@inline(never) public func second<T, U>(_ x: T, _ y: U) -> U { note(2); return y }
@inline(never) public func marked<T: Marked>(_ x: T) -> T { note(x.mark); return x }
@inline(never) public func unboxed<T>(_ box: Crate<T>) -> T { note(3); return box.held }

// Returns copy(n) + 1.
@inline(never) public func useInt(_ n: Int) -> Int { copy(n) &+ 1 }
// Passes copy(n) on.
@inline(never) public func useIntSink(_ n: Int) { sink(copy(n)) }
// Returns copy(n) ^ 5, a UInt64.
@inline(never) public func useUnsigned(_ n: UInt64) -> UInt64 { copy(n) ^ 5 }
// U is the second parameter, its metadata in x3: returns second(d, n) - 2.
@inline(never) public func useSecond(_ d: Double, _ n: Int) -> Int { second(d, n) &- 2 }

// The caller's own type parameter: the buffer is a T of no known size.
@inline(never) public func useOwn<T>(_ t: T) -> T { let c = copy(t); note(4); return c }
// This image's own struct: its metadata is passed as an address
// (`add x1, x9, #0x10`), which nothing names yet. Returns copy(t).c.
@inline(never) public func useTrio(_ t: Trio) -> Int { copy(t).c }
// Two words: a String is not one word. Returns copy(s).
@inline(never) public func useString(_ s: String) -> String { copy(s) }
// One byte: not a size read here. Passes copy(b) on.
@inline(never) public func useByte(_ b: Int8) { sinkByte(copy(b)) }
// A requirement on the callee: which arguments it takes is not read
// from its printed name. Returns marked(n) + 3.
@inline(never) public func useMarked(_ n: Int) -> Int { marked(n) &+ 3 }
// The formal supplies T (it is the class's own argument), so no metadata
// is passed for it. Returns unboxed(box) + 4.
@inline(never) public func useUnboxed(_ box: Crate<Int>) -> Int { unboxed(box) &+ 4 }
// The buffer is handed to another call before it is read: sink(copy(n))
// after the first result was copied again.
@inline(never) public func useTwice(_ n: Int) -> Int { copy(copy(n)) &+ 6 }
