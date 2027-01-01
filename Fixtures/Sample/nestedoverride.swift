// A class nested in a class that has stored fields, overriding its
// superclass's property accessors and a method, read after `strip -x`.
//
// The classes are internal, so a stripped image names their vtable
// entries from metadata, as `Owner.kind`: Inner's overrides are
// `NestedOverride.Shell.Inner.getter`, `.setter`, `.modify` and
// `.method`. An accessor's label has no property component, where a
// symbol's name has one (`NestedOverride.Shell.Inner.size.getter`).
//
// Layout: Shell has first at +0x10 and second at +0x18. Inner has mine at
// +0x10 and more at +0x18. Every function below is entered with an Inner
// in x20.
//
// Lowering of Inner's `size` getter (-O): `ldr x8, [x20, #0x10]; add x19,
// x8, x8, lsl #1; ldr x8, [x20, #0x18]; add x0, x8, x19`: mine * 3 + more.
// Lowering of its `level` setter: `add x19, x0, #5; str x19, [x20, #0x18]`:
// more = newValue + 5.
class Shell {
    var first: Int = 1
    var second: Int = 2
    class Base {
        init() {}
        var size: Int { 0 }
        var level: Int { get { 0 } set { } }
        func tick() -> Int { 1 }
    }
    final class Inner: Base {
        var mine: Int = 7
        var more: Int = 8
        // True behaviour: returns mine * 3 + more.
        override var size: Int { mine &* 3 &+ more }
        // True behaviour: the getter returns more - 9; the setter stores
        // newValue + 5 into more.
        override var level: Int { get { more &- 9 } set { more = newValue &+ 5 } }
        // True behaviour: returns more * 7.
        override func tick() -> Int { more &* 7 }
    }
}

@inline(never) public func use(_ k: Int) -> Int {
    let b: Shell.Base = k > 2 ? Shell.Inner() : Shell.Base()
    b.level = k
    let s = Shell()
    return b.size &+ b.tick() &+ b.level &+ s.first &+ s.second
}
