// The five-word success result needs a buffer. The async call passes its
// address before the ordinary arguments. Only a successful return provides
// the result. The caller's resume reads field b from the buffer.

@frozen public struct WideResult {
    public var a, b, c, d, e: UInt64
}

public enum WideFault: Error { case rejected }

// Returns five distinct words derived from x, with wraparound.
@inline(never) public func produceWide(_ x: UInt64) async -> WideResult {
    WideResult(a: x, b: x &+ 11, c: x &+ 23, d: x &+ 37, e: x &+ 53)
}

// Returns the second word of this call's result.
@inline(never) public func readWideSecond(_ x: UInt64) async -> UInt64 {
    await produceWide(x).b
}

// Throws for zero. Otherwise returns the same five words as produceWide.
@inline(never) public func maybeWide(_ x: UInt64) async throws -> WideResult {
    if x == 0 { throw WideFault.rejected }
    return WideResult(a: x, b: x &+ 11, c: x &+ 23, d: x &+ 37, e: x &+ 53)
}

// The catch reads no result. It returns 73, while success returns b plus one.
@inline(never) public func catchWide(_ x: UInt64) async -> UInt64 {
    do { return try await maybeWide(x).b &+ 1 } catch { return 73 }
}

// Returns the second word from the supplied closure, not from a known callee.
@inline(never) public func closureWide(_ make: () async -> WideResult) async -> UInt64 {
    (await make()).b
}

// Returns the value at its generic abstraction.
@inline(never) public func copyWideGeneric<T>(_ value: T) async -> T { value }

// Returns a caller-supplied projection of the generic result.
@inline(never) public func genericWide<T>(_ value: T, _ pick: (T) -> UInt64) async -> UInt64 {
    pick(await copyWideGeneric(value))
}

// Reads a different object's second field before suspension and uses it later.
@inline(never) public func otherWide(_ previous: WideResult, _ x: UInt64) async -> UInt64 {
    let saved = previous.b
    let current = await produceWide(x)
    return saved ^ current.e
}
