// Read after `strip -x`: the override table names Inner's accessors, and the
// label has no property component (`PE.Shell.Inner.getter`).
// Shell: first at +0x10, second at +0x18. Inner: mine at +0x10, more at +0x18.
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
        // True behaviour: stores newValue + 5 into more.
        override var level: Int { get { more &- 9 } set { more = newValue &+ 5 } }
        // True behaviour: returns more * 7.
        override func tick() -> Int { more &* 7 }
    }
}

// A class with no stored property of its own, sharing a simple name with
// one that has a field at the same offset as the inherited one.
class Base0 { final var a: Int = 11; init() {} }
enum NSA { class Item: Base0 { func f() -> Int { a &* 3 &+ 1 } } }
enum NSB { class Item { var zz: Int = 5; func h() -> Int { zz &* 2 } } }

@inline(never) public func use(_ k: Int) -> Int {
    let b: Shell.Base = k > 2 ? Shell.Inner() : Shell.Base()
    b.level = k
    let s = Shell()
    return b.size &+ b.tick() &+ b.level &+ s.first &+ s.second &+ NSA.Item().f() &+ NSB.Item().h()
}
