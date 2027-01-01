import Foundation

@inline(never) func sink(_ x: Int) { print(x) }

// A generic NSObject subclass and a concrete subclass of one of its
// specializations: generic ancestry, so the metadata is not Fixed.
open class GenBase<T>: NSObject {
    var model: T?
    @objc func refresh() { sink(1) }
}
public final class IntScreen: GenBase<Int> {
    var taps = 0
    @objc func tapped(_ sender: Any?) { taps += 1; sink(taps) }
    override func refresh() { sink(3); super.refresh() }
    public override var description: String { sink(4); return super.description }
}
public func makeScreen() -> NSObject { return IntScreen() }

// @objc entries with an inlined super send, in classes whose runtime name
// is not the two-part _TtC form. Bodies differ in shape so they do not merge.
public class Outer: NSObject {
    public class Nested: NSObject {
        public override var hash: Int { sink(12); return super.hash &+ 1 }
    }
}
private class Priv: NSObject {
    override func isEqual(_ o: Any?) -> Bool { if o == nil { sink(21) }; return super.isEqual(o) }
}
public func makePriv() -> NSObject { return Priv() }
@objc(P3Custom) public class Custom: NSObject {
    public override var debugDescription: String { return super.debugDescription + "c" }
}
public class Plain: NSObject {
    public override func isProxy() -> Bool { sink(41); sink(42); return super.isProxy() }
}

// A method whose selector is in the init family but is no initializer.
public class Counter: NSObject {
    @objc var n = 0
    @objc func initCounter(_ v: Int) -> Int { n = v; return v &* 2 }
}
