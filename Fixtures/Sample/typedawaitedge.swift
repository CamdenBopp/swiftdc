// A typed-throws async callee awaited with no executor hop after it
// (`nonisolated(nonsending)` keeps the caller's isolation). The resume
// funclet opens on the outcome test: `cbz x20` / `cbnz x20`. x0 is the
// callee's Int where x20 is zero and the error's one word where it is not,
// so the awaited value is x0 on the success edge only.
//
// useCode:  onValue(codeAsync(x)) on success, onError(error.raw + 1000) on a throw.
// useWide:  the error is two words, so it is not in x0 alone.
// useReal:  the result is a Double, in d0.
// useAny:   an untyped throw: the error is in x21 and x0 is the result.
public struct Code: Error { public var raw: Int }
public struct Wide: Error { public var a: Int; public var b: Int }
public struct Plain: Error {}

@inline(never) nonisolated(nonsending) public func codeAsync(_ x: Int) async throws(Code) -> Int {
    await Task.yield()
    if x < 0 { throw Code(raw: x &* 7) }
    return x &+ 100
}
@inline(never) nonisolated(nonsending) public func wideAsync(_ x: Int) async throws(Wide) -> Int {
    await Task.yield()
    if x < 0 { throw Wide(a: x, b: x &* 3) }
    return x &+ 200
}
@inline(never) nonisolated(nonsending) public func realAsync(_ x: Int) async throws(Code) -> Double {
    await Task.yield()
    if x < 0 { throw Code(raw: x &* 5) }
    return Double(x) * 0.5
}
@inline(never) nonisolated(nonsending) public func anyAsync(_ x: Int) async throws -> Int {
    await Task.yield()
    if x < 0 { throw Plain() }
    return x &+ 300
}

@inline(never) public func onValue(_ x: Int) { print("value", x) }
@inline(never) public func onReal(_ x: Double) { print("real", x) }
@inline(never) public func onError(_ x: Int) { print("error", x) }

nonisolated(nonsending) public func useCode(_ x: Int) async {
    do {
        let v = try await codeAsync(x)
        onValue(v)
    } catch {
        onError(error.raw &+ 1000)
    }
}
nonisolated(nonsending) public func useWide(_ x: Int) async {
    do {
        let v = try await wideAsync(x)
        onValue(v)
    } catch {
        onError(error.a &+ error.b)
    }
}
nonisolated(nonsending) public func useReal(_ x: Int) async {
    do {
        let v = try await realAsync(x)
        onReal(v)
    } catch {
        onError(error.raw &+ 2000)
    }
}
nonisolated(nonsending) public func useAny(_ x: Int) async {
    do {
        let v = try await anyAsync(x)
        onValue(v)
    } catch {
        onError(3000)
    }
}
