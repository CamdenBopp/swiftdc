// One generic context of each trailing-record kind a reader must decode, so
// a test can corrupt the kind word of each and require a decline, not a trap.
//
// - Bounded<T: AnyObject>: a layout requirement (kind 0x1f, content 0 = class).
// - Constrained<T: Marker>: a protocol requirement (kind 0).
// - Sized<let Count: Int>: a value parameter, so a GenericValueHeader and one
//   GenericValueDescriptor (type 0 = Int) trail the requirements.
// - Variadic<each Element>: a pack, so a GenericPackShapeHeader and one
//   GenericPackShapeDescriptor (kind 0 = metadata) trail them.
// - Holder: Carrier gives `__swift5_assocty` one descriptor with one record.
// - Refined's associated type is constrained, so the protocol's own
//   requirement signature has one protocol requirement (Self.Item: Marker).
// Plain is the control: no generic context at all.
public protocol Marker {}
public protocol Refined { associatedtype Item: Marker }
public protocol Carrier { associatedtype Payload; var payload: Payload { get } }

public struct Plain { public var value: Int }
public struct Bounded<T: AnyObject> { public var object: T }
public struct Constrained<T: Marker> { public var marked: T }
public struct Sized<let Count: Int> { public var first: Int }
public struct Variadic<each Element> { public var count: Int }
public struct Holder: Carrier { public var payload: Int }
