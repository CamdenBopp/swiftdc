import Foundation

// Internal class with a resilient superclass, read after `strip -x`.
// Its allocating init overrides JSONEncoder's, whose method descriptor is in
// another image: the override table entry's kind and instance-ness are not
// in this file. In that entry x20 is the metatype, not an instance.
class Enc: JSONEncoder {
    var tag: Int = 7
    var other: Int = 9
    var third: Int = 1
    override init() { super.init() }
    func own0() -> Int { tag &* 5 }
    func own1() -> Int { other &* 11 }
}

// A class method overridden in the same image: x20 is the metatype.
class Maker {
    var seed: Int = 4
    required init() {}
    class func build() -> Maker { Maker() }
    class var rank: Int { 1 }
}
class SubMaker: Maker {
    var extra: Int = 6
    override class func build() -> Maker { self.init() }
    override class var rank: Int { 2 }
}

@inline(never) public func use(_ k: Int) -> Int {
    let e = Enc()
    let m: Maker.Type = k > 2 ? SubMaker.self : Maker.self
    return e.own0() &+ e.own1() &+ m.build().seed &+ m.rank
}
