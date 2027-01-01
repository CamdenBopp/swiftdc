// Probe library: a second image that exports generic and plain types, so the
// user probe calls their metadata accessors as imports.
open class BoxC<T> { public var t: T; public init(_ t: T) { self.t = t } }
open class PlainC { public var n = 1; public init() {} }
public struct BoxS<T> { public var t: T; public init(_ t: T) { self.t = t } }
public struct Pair<A, B> { public var a: A; public var b: B; public init(_ a: A, _ b: B) { self.a = a; self.b = b } }
public struct PlainS { public var n = 1; public init() {} }
