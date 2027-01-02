// Four shapes around a throw, each with its true behaviour beside it.
// Every body has its own constants, so no two functions share code.
//
// 1. The error edge of a call whose callee carries no signature where the
//    tracer runs: a vtable slot (`ldr x8, [x8, #slot]; blr x8`), a witness
//    (`ldr x8, [table, #8]; blr x8`) and a closure (`blr x1`). The caller
//    arms x21 with zero, calls, and tests x21 (`cbz x21`/`cbnz x21`). On
//    the nonzero edge the callee threw: it made no result, and x0 there is
//    its typed error (swift/lib/IRGen/GenCall.cpp,
//    combineResultAndTypedErrorType) or nothing at all.
// 2. `throw f(x)`: one `bl f`, `mov x21, x0`, `bl swift_willThrow`, `ret`.
//    The hook and the exit read the same single result.
// 3. `throw stored` at -Onone: the error is spilled, two runtime calls
//    run, and x21 is reloaded from the slot right before `bl
//    swift_willThrow`. The hook takes exactly one operand, in x21.
// 4. A getter that throws. Its mangled name (`…Sivg`) carries no effects,
//    so nothing printed says it throws. Typed: `mov w0, #<case tag>; mov
//    w21, #1; ret`, a throw of that case and no Int at all.

public enum Fault: Error { case low, mid, high }

public nonisolated(unsafe) var noted = 0

// noted = 31 for .low, 47 otherwise
@inline(never) public func note(_ fault: Fault) { noted = fault == .low ? 31 : 47 }

open class Gauge {
    public init() {}
    // n < 0: throws .mid. Otherwise n + 5.
    open func read(_ n: Int) throws(Fault) -> Int { if n < 0 { throw .mid }; return n &+ 5 }
}

public protocol Meter { func sample(_ n: Int) throws(Fault) -> Int }

// g.read(n), or note(the Fault it threw) and -11. `note` is handed the
// error, never what `read` returned: on that path it returned nothing.
public func viaClass(_ g: Gauge, _ n: Int) -> Int {
    do { return try g.read(n) } catch { note(error); return -11 }
}

// m.sample(n), or note(the Fault it threw) and -13.
public func viaWitness(_ m: any Meter, _ n: Int) -> Int {
    do { return try m.sample(n) } catch { note(error); return -13 }
}

// f(n), or note(the Fault it threw) and -17.
public func viaClosure(_ n: Int, _ f: (Int) throws(Fault) -> Int) -> Int {
    do { return try f(n) } catch { note(error); return -17 }
}

// .low above 3, .high otherwise
@inline(never) public func makeFault(_ n: Int) -> any Error { n > 3 ? Fault.low : Fault.high }

// n < 0: throws makeFault(n), which is called once. Otherwise n + 19.
public func throwMade(_ n: Int) throws -> Int {
    if n < 0 { throw makeFault(n) }
    return n &+ 19
}

public struct Blank: Error { public init() {} }

// Control, a fresh box with nothing stored into it: n < 0 throws Blank().
// Otherwise n + 23.
public func throwBlank(_ n: Int) throws -> Int {
    if n < 0 { throw Blank() }
    return n &+ 23
}

public final class Vault {
    public var kept: any Error = Fault.low
    public init() {}
    // n < 0: throws self.kept. Otherwise n + 29.
    public func rethrowKept(_ n: Int) throws -> Int {
        if n < 0 { throw kept }
        return n &+ 29
    }
}

// n < 0: throws makeFault(n). Otherwise 3n.
@inline(never) public func check(_ n: Int) throws -> Int {
    if n < 0 { throw makeFault(n) }
    return n &* 3
}

public struct Dial {
    public var n: Int
    public init(n: Int) { self.n = n }
    // n < 0: throws Fault.high (tag 2 in x0, x21 = 1). Otherwise 9n.
    public var typed: Int {
        @inline(never) get throws(Fault) { if n < 0 { throw .high }; return n &* 9 }
    }
    // n < 0: throws makeFault(n), untyped: x21 at that `ret` is the error
    // `swift_willThrow` was given. Otherwise 11n.
    public var made: Int {
        @inline(never) get throws { if n < 0 { throw makeFault(n) }; return n &* 11 }
    }
    // Control: check(n) + 37, or whatever check threw. x21 at the exit is
    // the callee's, which nothing in this body proves set.
    public var relayed: Int {
        @inline(never) get throws { try check(n) &+ 37 }
    }
}
