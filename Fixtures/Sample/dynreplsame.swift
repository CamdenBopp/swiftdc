// A dynamic function and its replacement in one image. The replacement
// record (`__swift5_replace`) names the replaced function's key directly
// or through a pointer slot of this image, where dynreplprovider.swift's
// names it through an import.
//
// True behaviour: with the image loaded, same(1) runs sameReplaced and
// returns 6, and twice(1) runs twiceReplaced and returns 22: each
// replacement calls the implementation it replaced (x + 1, x * 2) and
// adds its own constant. plain is replaced by nothing.
public dynamic func same(_ x: Int) -> Int { x &+ 1 }
public dynamic func twice(_ x: Int) -> Int { x &* 2 }
@inline(never) public func plain(_ x: Int) -> Int { x &+ 3 }

@_dynamicReplacement(for: same(_:))
public func sameReplaced(_ x: Int) -> Int { same(x) &+ 4 }

@_dynamicReplacement(for: twice(_:))
public func twiceReplaced(_ x: Int) -> Int { twice(x) &+ 20 }
