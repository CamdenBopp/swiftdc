// Probe 5: Objective-C dispatch with Swift receivers.
import Foundation
@objc public protocol Tick { func tick(_ x: Int) -> Int; @objc optional func tock(_ x: Int) -> Int }
public class Clock: NSObject {
    @objc public dynamic func beat(_ x: Int) -> Int { return x &+ 1 }     // always objc_msgSend
    @objc public func plain(_ x: Int) -> Int { return x &+ 2 }            // vtable from Swift
    @objc public class func zero() -> Int { return 0 }
    @objc public dynamic class func one() -> Int { return 1 }
    // self.beat: objc_msgSend(self, "beat:", x). self.plain: vtable slot.
    @inline(never) public func both(_ x: Int) -> Int { return beat(x) &+ plain(x) }
    // class-level dynamic send on type(of: self)
    @inline(never) public func viaType() -> Int { return type(of: self).one() }
    public override var description: String { return super.description + "!" }   // objc_msgSendSuper2 {self, Clock}
    public override func isEqual(_ o: Any?) -> Bool { return super.isEqual(o) }
    public override class func description() -> String { return super.description() } // class-method super
}
public class Watch: Clock {
    // super on a dynamic method: objc_msgSendSuper2 {self, Watch}; on a plain one: direct call to Clock.plain
    public override func beat(_ x: Int) -> Int { return super.beat(x) &* 2 }
    public override func plain(_ x: Int) -> Int { return super.plain(x) &* 2 }
}
extension Clock {
    // a method in an extension is not in the vtable; @objc ones are sent
    @objc public func ext(_ x: Int) -> Int { return x &+ 5 }
    @inline(never) public func callsExt(_ x: Int) -> Int { return ext(x) }
}
@inline(never) public func onClock(_ c: Clock, _ x: Int) -> Int { return c.beat(x) &+ c.plain(x) &+ c.ext(x) }
@inline(never) public func onTick(_ t: any Tick, _ x: Int) -> Int { return t.tick(x) &+ (t.tock?(x) ?? 0) }
@inline(never) public func onAny(_ o: AnyObject, _ x: Int) -> Int { return o.beat?(x) ?? -1 }
@inline(never) public func onString(_ s: NSString) -> Int { return s.length }
