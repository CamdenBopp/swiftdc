// A function whose body ends in a tail call returns what its callee
// returns: the branch leaves the callee's result registers to the
// function's caller.
//
// `rep` is `b String.init(repeating:count:)` and `twice` is `b scale`:
// each returns its callee's result, and both declare the same type.
// `asUnsigned` tail-calls `scale` too, but declares `UInt` where `scale`
// declares `Int`. `checked` and its callee throw. `relayNothing` returns
// `()`. `maybe` returns an `Int?`, a payload and a tag, from a callee
// that declares the same. `pass` returns a generic `T` from `hold`: the
// two print the same result, which is not a proof of the same registers.
// `labelOrNone` returns a `String?` from `label`, which declares a
// `String`: the same bits here, and not the same type.
@inline(never) public func scale(_ x: Int, _ by: Int) -> Int { x &* by &+ (x >> 3) }
@inline(never) public func risky(_ x: Int) throws -> Int {
    if x == 7 { throw Stop.now }
    return x &+ 1
}
@inline(never) public func note(_ x: Int) { sinkWord = x }

public enum Stop: Error { case now }
nonisolated(unsafe) public var sinkWord = 0

@inline(never) public func rep() -> String { String(repeating: "ab", count: 3) }
@inline(never) public func twice(_ x: Int) -> Int { scale(x, 2) }
@inline(never) public func asUnsigned(_ x: Int) -> UInt { UInt(bitPattern: scale(x, 5)) }
@inline(never) public func checked(_ x: Int) throws -> Int { try risky(x &+ 2) }
@inline(never) public func relayNothing(_ x: Int) { note(x &+ 4) }
@inline(never) public func find(_ x: Int) -> Int? { x > 9 ? x &* 3 : nil }
@inline(never) public func maybe(_ x: Int) -> Int? { find(x &+ 6) }
@inline(never) public func hold<T>(_ x: T) -> T { sinkWord &+= 1; return x }
@inline(never) public func pass<T>(_ x: T) -> T { hold(x) }
@inline(never) public func label(_ x: Int) -> String { String(repeating: "x", count: x) }
@inline(never) public func labelOrNone(_ x: Int) -> String? { label(x &+ 1) }
