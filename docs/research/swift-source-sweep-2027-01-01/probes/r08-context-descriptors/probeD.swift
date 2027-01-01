import Foundation

// A class with no stored property of its own shares a simple name with a
// class that has one. NSA.Item reads the inherited Base0.a at +0x10;
// NSB.Item keeps zz at +0x10.
class Base0 { var a: Int = 11; init() {} }
enum NSA {
    class Item: Base0 {
        func f() -> Int { a &+ 1 }
        func g() -> Int { a &* 3 }
    }
}
enum NSB {
    class Item {
        var zz: Int = 5
        func h() -> Int { zz }
    }
}

// Imported enums that share a Swift name (Style) under different ABI names.
struct Styles {
    var n: [NumberFormatter.Style] = []
    var d: [DateFormatter.Style] = []
}
@inline(never) public func pick(_ k: Int) -> NumberFormatter.Style { k > 3 ? .decimal : .percent }
@inline(never) public func pickD(_ k: Int) -> DateFormatter.Style { k > 3 ? .short : .full }
@inline(never) public func cfArg(_ s: CFString, _ k: Int) -> Int { k &+ CFStringGetLength(s) }
@inline(never) public func optArg(_ o: NSRegularExpression.Options, _ k: Int) -> Int { k &+ Int(o.rawValue) }

@inline(never) public func use(_ k: Int) -> Int {
    let s = Styles()
    let x: Base0 = k > 2 ? NSA.Item() : Base0()
    return s.n.count &+ s.d.count &+ NSA.Item().f() &+ NSA.Item().g() &+ NSB.Item().h() &+ x.a
}
