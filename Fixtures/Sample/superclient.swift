// Super calls into a resilient class (sprint #136, F04-b). Each lowers to
// `type metadata accessor for SuperKit.Base`, a load of the method's
// descriptor, `method lookup function for SuperKit.Base`, and a call
// through the result with self in x20.
// TRUE: f calls Base.f on self and adds 1; g calls Base.g(x) on self
// and doubles it. Each names its own descriptor, never its sibling's.
import SuperKit

public class Derived: Base {
    public override func f() -> Int { super.f() + 1 }
    public override func g(_ x: Int) -> Int { super.g(x) * 2 }
}
