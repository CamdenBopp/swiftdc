// Where an async function's formals are when its body proves the two
// leading isolation words of `nonisolated(nonsending)`. The mangled name
// is the same with and without them, so only the body's reads tell the two
// ABIs apart: with N one-register formals, a read of xN or x(N+1) before a
// write. Built as written, and with every `nonisolated(nonsending)`
// replaced by `@concurrent` (no hidden words: formals from x0, and the
// body in a resume funclet after the hop), each at -Onone, -O and -Osize.

// x0, x1 = the actor; x2 = a, x3 = b. Returns a * 10 + b.
@inline(never) nonisolated(nonsending) public func order(_ a: Int, _ b: Int) async -> Int { a &* 10 &+ b }

// x2 = a. Returns a + 7.
@inline(never) nonisolated(nonsending) public func one(_ a: Int) async -> Int { a &+ 7 }

// b is unused: the body reads x2 and not x3. x2 is past the registers of
// two formals without a prefix, so one read is the proof. Returns a - 5.
@inline(never) nonisolated(nonsending) public func unusedTail(_ a: Int, _ b: Int) async -> Int { a &- 5 }

// a is unused: the body reads x3 only. Returns b ^ 9.
@inline(never) nonisolated(nonsending) public func unusedHead(_ a: Int, _ b: Int) async -> Int { b ^ 9 }

// Nothing is read: nothing is proven, and nothing needs to be. Returns 23.
@inline(never) nonisolated(nonsending) public func unusedBoth(_ a: Int, _ b: Int) async -> Int { 23 }

// Six formals end in x7 behind the prefix: the last register there is.
@inline(never) nonisolated(nonsending) public func six(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int) async -> Int {
    a &+ b &* 2 &+ c &* 3 &+ d &* 4 &+ e &* 5 &+ f &* 6
}

// A float formal is in the other bank: the general registers of the
// formals are not one each in order. Declined, and f stays in v0.
@inline(never) nonisolated(nonsending) public func mixed(_ a: Int, _ f: Double, _ b: Int) async -> Double {
    Double(a &* 10 &+ b) + f
}

// Seven formals put the last on the stack behind the prefix. Declined.
@inline(never) nonisolated(nonsending) public func seven(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int) async -> Int {
    a &+ b &* 2 &+ c &* 3 &+ d &* 4 &+ e &* 5 &+ f &* 6 &+ g &* 7
}

// A generic function's metadata follows its formals in the same bank:
// without a prefix x1 is T's metadata, and a read of it proves nothing.
// Declined.
@inline(never) nonisolated(nonsending) public func generic<T>(_ a: Int, _ t: T) async -> Int {
    a &+ MemoryLayout<T>.size
}

// A result returned indirectly and a throwing function are declined: the
// proof counts the general registers of the formals alone.
@inline(never) nonisolated(nonsending) public func wide(_ a: Int) async -> (Int, Int, Int, Int, Int) { (a, a, a, a, a) }
public struct Odd: Error {}
@inline(never) nonisolated(nonsending) public func throwing(_ a: Int) async throws -> Int {
    if a & 1 == 1 { throw Odd() }
    return a &+ 3
}

// The formals cross a suspension in the context. The resume funclets take
// none of them in a register.
@inline(never) nonisolated(nonsending) public func suspended(_ a: Int, _ b: Int) async -> Int {
    await Task.yield()
    return a &* 10 &+ b
}

// A method's formals follow the prefix too, with self in x20. Declined
// here: only a free function is read.
public final class Holder: @unchecked Sendable {
    public let base: Int
    public init(_ base: Int) { self.base = base }
    @inline(never) nonisolated(nonsending) public func add(_ a: Int) async -> Int { base &+ a }
}

// A class formal is one register: x2 = h, x3 = a. Returns h.base + a.
@inline(never) nonisolated(nonsending) public func held(_ h: Holder, _ a: Int) async -> Int { h.base &+ a }

// Not async: formals from x0, as ever.
@inline(never) public func plain(_ a: Int, _ b: Int) -> Int { a &* 10 &+ b }

// The formals passed on, swapped, to a function that is not async:
// plain(b, a), from x3 and x2.
@inline(never) nonisolated(nonsending) public func relay(_ a: Int, _ b: Int) async -> Int { plain(b, a) &+ 1 }
