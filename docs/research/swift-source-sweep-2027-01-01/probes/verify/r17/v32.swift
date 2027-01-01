// Verifier probe for row 32: a value loaded before a store, used after it.
// swapOld: returns the OLD value of plain. pickStale: returns make(n) iff tag was 1
// at entry (and clears the tag), else 5.
@inline(never) public func make(_ s: Int) -> Int { return s &* 13 &+ 5 }
public final class H {
    public var plain = 0
    public var tag: UInt8 = 1
    public init() {}
    public func swapOld(_ n: Int) -> Int { let old = plain; plain = n; return old }
    public func pickStale(_ n: Int) -> Int {
        let t = tag
        var r = 5
        if t == 1 { r = make(n); tag = 0 }
        return r
    }
}
