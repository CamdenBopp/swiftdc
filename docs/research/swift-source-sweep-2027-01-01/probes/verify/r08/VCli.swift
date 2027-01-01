import VBase
// Override of an init and a class method whose base descriptors are in
// another image. In both entries x20 is the metatype, never an instance.
// Instance layout: a 0x10, b 0x18, c 0x20, d 0x28, e (Int32) 0x30, f (Int16) 0x34.
class VK: VB {
    var a: Int = 1
    var b: Int = 2
    var c: Int = 3
    var d: Int = 4
    var e: Int32 = 5
    var f: Int16 = 6
    override init() { super.init() }
    // True behaviour: returns 42; x20 is the metatype.
    override class func make() -> Int { 42 }
}
@inline(never) public func use(_ k: Int) -> Int {
    let v = VK()
    return v.a &+ Int(v.e) &+ VK.make()
}
