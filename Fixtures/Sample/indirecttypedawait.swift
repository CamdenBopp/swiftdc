// An indirect typed error carried through an await (sprint #95, E09-b).
//
// Lowering (swift/lib/IRGen/GenCall.cpp, async signature expansion): an
// async typed-throws callee whose error does not fit the direct result
// registers, or whose success result is indirect, takes a caller-allocated
// error buffer. Its address is an ordinary general-register argument that
// follows the indirect result buffer and the formals. A throw stores the
// error through that pointer and resumes the caller with x20 nonzero; x0
// carries nothing on that edge. The caller's resume funclet tests x20 and,
// on the thrown edge only, loads the error's fields from its own buffer
// (a slot of its async context).
//
// TRUE behaviour:
//   useBig(x):   x >= 0: onValue(Int(big.b)), where big.b == x + 11
//                x <  0: onError(error.c + 1000), where error.c == x * 7
//   useLarge(x): x >= 0: onValue(x + 100)
//                x <  0: onError(error.d + 2000), where error.d == x * 5
//   useTag(x):   x >= 0: onValue(Int(big.e)), where big.e == x + 53
//                x <  0: onError(tag + 3000), the tag being 2 (.high)
//
// Built by build.sh at -Onone, -O and -Osize.

@frozen public struct Big { public var a, b, c, d, e: UInt64 }
@frozen public struct LargeError: Error { public var a, b, c, d, e: Int }
@frozen public enum Fault: Error { case low, mid, high }

// Indirect result and indirect five-word error.
@inline(never) nonisolated(nonsending)
public func bigAsync(_ x: Int) async throws(LargeError) -> Big {
    await Task.yield()
    if x < 0 { throw LargeError(a: x, b: x &* 3, c: x &* 7, d: x &* 5, e: 9) }
    let u = UInt64(truncatingIfNeeded: x)
    return Big(a: u, b: u &+ 11, c: u &+ 23, d: u &+ 37, e: u &+ 53)
}
// Direct Int result, indirect five-word error.
@inline(never) nonisolated(nonsending)
public func largeAsync(_ x: Int) async throws(LargeError) -> Int {
    await Task.yield()
    if x < 0 { throw LargeError(a: x, b: x &* 3, c: x &* 7, d: x &* 5, e: 9) }
    return x &+ 100
}
// Indirect result forces a one-byte error into a buffer too.
@inline(never) nonisolated(nonsending)
public func tagAsync(_ x: Int) async throws(Fault) -> Big {
    await Task.yield()
    if x < 0 { throw .high }
    let u = UInt64(truncatingIfNeeded: x)
    return Big(a: u, b: u &+ 11, c: u &+ 23, d: u &+ 37, e: u &+ 53)
}

@inline(never) public func onValue(_ x: Int) { print("value", x) }
@inline(never) public func onError(_ x: Int) { print("error", x) }

nonisolated(nonsending) public func useBig(_ x: Int) async {
    do {
        let v = try await bigAsync(x)
        onValue(Int(truncatingIfNeeded: v.b))
    } catch {
        onError(error.c &+ 1000)
    }
}
nonisolated(nonsending) public func useLarge(_ x: Int) async {
    do {
        let v = try await largeAsync(x)
        onValue(v)
    } catch {
        onError(error.d &+ 2000)
    }
}
nonisolated(nonsending) public func useTag(_ x: Int) async {
    do {
        let v = try await tagAsync(x)
        onValue(Int(truncatingIfNeeded: v.e))
    } catch {
        let t: Int
        switch error { case .low: t = 0; case .mid: t = 1; case .high: t = 2 }
        onError(t &+ 3000)
    }
}

// CONTROL: a four-word error is the most that stays direct. It shares the
// result's registers, so x0 alone is not the result and the await binds
// nothing. TRUE: x >= 0: onValue(x + 200); x < 0: onError(error.d + 4000),
// error.d == x * 5.
@frozen public struct FourError: Error { public var a, b, c, d: Int }
@inline(never) nonisolated(nonsending)
public func fourAsync(_ x: Int) async throws(FourError) -> Int {
    await Task.yield()
    if x < 0 { throw FourError(a: x, b: x &* 3, c: x &* 7, d: x &* 5) }
    return x &+ 200
}
nonisolated(nonsending) public func useFour(_ x: Int) async {
    do {
        let v = try await fourAsync(x)
        onValue(v)
    } catch {
        onError(error.d &+ 4000)
    }
}

// CONTROL: a five-word error beside a Double result. The result is d0,
// never x0. TRUE: x >= 0: onValue(Int(Double(x) + 0.5)); x < 0:
// onError(error.d + 5000).
@inline(never) nonisolated(nonsending)
public func realAsync(_ x: Int) async throws(LargeError) -> Double {
    await Task.yield()
    if x < 0 { throw LargeError(a: x, b: x &* 3, c: x &* 7, d: x &* 5, e: 9) }
    return Double(x) + 0.5
}
nonisolated(nonsending) public func useReal(_ x: Int) async {
    do {
        let v = try await realAsync(x)
        onValue(Int(v))
    } catch {
        onError(error.d &+ 5000)
    }
}
