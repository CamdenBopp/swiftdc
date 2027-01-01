// Probe 6: an async callee with an indirect result. The async ABI cannot use
// sret (GenCall.cpp expandAsyncEntryType), so the result buffer is the first
// ordinary argument and every formal moves one register up.
// Own code, written for this review.
public struct Big { public var a, b, c, d, e: Int }

// True behaviour: Big(a: a, b: b, c: c, d: 0, e: 0). x0 = result buffer, a..c in x1..x3.
@inline(never) @concurrent public func ccBig(_ a: Int, _ b: Int, _ c: Int) async -> Big {
    Big(a: a, b: b, c: c, d: 0, e: 0)
}
// x0 = result buffer, x1/x2 = isolation, a..c in x3..x5.
@inline(never) nonisolated(nonsending) public func nsBig(_ a: Int, _ b: Int, _ c: Int) async -> Big {
    Big(a: a, b: b, c: c, d: 0, e: 0)
}
// True calls: ccBig(7, 9, 7) and nsBig(7, 9, 7).
@concurrent public func callsCCBig() async -> Int { await ccBig(7, 9, 7).b }
@concurrent public func callsNSBig() async -> Int { await nsBig(7, 9, 7).b }
// True calls: ccBig(n, 9, n).
@concurrent public func callsCCBigN(_ n: Int) async -> Int { await ccBig(n, 9, n).b }
