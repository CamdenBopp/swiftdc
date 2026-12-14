// See dynreplbase.swift. replacedValue replaces value and may call the
// implementation it replaced, so the compiler emits a thunk that asks
// the runtime for it through replacedValue's own link entry:
//   adrp/add x0, <variable for replacedValue>
//   bl swift_getOrigOfReplaceable; br x0
// True behaviour: with this image loaded, value(1) is the previous
// implementation's 2 plus 9.
import DynReplBase
@_dynamicReplacement(for: value(_:))
public func replacedValue(_ x: Int) -> Int { value(x) &+ 9 }
