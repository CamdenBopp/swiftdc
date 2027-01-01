import Foundation

// Partial application of an Objective-C method: IRGen emits a forwarder
// (emitObjCPartialApplicationForwarder) that loads self from the closure
// context and sends the selector.
public func curry(_ s: NSString) -> (String) -> String { return s.appending }
public func curry2(_ a: NSArray, _ n: Int) -> (Any) -> Int { return a.index(of:) }
public func curry3(_ u: UserDefaults) -> (Any?, String) -> Void { return u.set(_:forKey:) }
