// Probe 4: Swift structs and classes whose fields are imported C types. An
// imported struct keeps C's size (tail padding included), a union's members
// all sit at offset 0, and bit-fields are not imported as stored properties.
// The compiler records each such type's real size in __swift5_builtin
// (GenReflection.cpp emitFieldDescriptor: `SD->hasClangNode()`).
import Foundation
@objc public enum CCode: Int { case low = 5, high = 20 }
@objc public enum CTiny: UInt8 { case a = 1, b = 2 }
public struct C01 { public var a: timeval; public var z: UInt8 }
public struct C02 { public var a: in6_addr; public var z: UInt8 }
public struct C03 { public var a: mach_msg_port_descriptor_t; public var z: UInt8 }
public struct C04 { public var a: ComparisonResult; public var z: UInt8 }
public struct C05 { public var a: CCode; public var b: CTiny; public var z: UInt8 }
public struct C06 { public var a: NSString.CompareOptions; public var z: UInt8 }
public struct C07 { public var a: timeval?; public var z: UInt8 }
public struct C08 { public var a: stat; public var z: UInt8 }
public struct C09 { public var a: sockaddr_in; public var z: UInt8 }
public struct C10 { public var a: CGAffineTransform; public var z: UInt8 }
public struct C11 { public var a: pthread_mutex_t; public var z: UInt8 }
public struct C12 { public var a: mach_timebase_info; public var b: timespec; public var z: UInt8 }
public final class CC1 { public var a = timeval(); public var z: UInt8 = 0; public var b = in6_addr(); public var y: UInt8 = 0; public init() {} }
@inline(never) public func readZ(_ c: CC1) -> UInt8 { c.z }
@inline(never) public func readY(_ c: CC1) -> UInt8 { c.y }
@inline(never) public func readC01(_ c: C01) -> UInt8 { c.z }
@inline(never) public func readC02(_ c: C02) -> UInt8 { c.z }
