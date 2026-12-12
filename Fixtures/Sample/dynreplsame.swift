// A dynamic function and its replacement in one image. The replacement
// record (`__swift5_replace`) names the replaced function's key directly
// or through a pointer slot of this image, where dynreplprovider.swift's
// names it through an import.
//
// True behaviour: with the image loaded, same(1) runs sameReplaced and
// returns 6, and twice(1) runs twiceReplaced and returns 22: each
// replacement calls the implementation it replaced (x + 1, x * 2) and
// adds its own constant. plain is replaced by nothing.
//
// Holder.get is a method (its receiver in x20) and risky throws: their
// replacements are recorded like the others, and each calls the
// implementation it replaced through its thunk, get() + 7 and
// risky(x) + 30.
public dynamic func same(_ x: Int) -> Int { x &+ 1 }
public dynamic func twice(_ x: Int) -> Int { x &* 2 }
@inline(never) public func plain(_ x: Int) -> Int { x &+ 3 }

@_dynamicReplacement(for: same(_:))
public func sameReplaced(_ x: Int) -> Int { same(x) &+ 4 }

@_dynamicReplacement(for: twice(_:))
public func twiceReplaced(_ x: Int) -> Int { twice(x) &+ 20 }

public final class Holder {
    var stored = 1
    public init() {}
    public dynamic func get() -> Int { stored }
}
extension Holder {
    @_dynamicReplacement(for: get())
    public func getReplaced() -> Int { get() &+ 7 }
}

public struct Refused: Error { public init() {} }
public dynamic func risky(_ x: Int) throws -> Int {
    if x < 0 { throw Refused() }
    return x
}
@_dynamicReplacement(for: risky(_:))
public func riskyReplaced(_ x: Int) throws -> Int { try risky(x) &+ 30 }
