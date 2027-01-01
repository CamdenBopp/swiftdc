// Probe 6: `any Error & Sendable` (mangled as plain Error) and a Swift.-module class-bound protocol.
public enum E: Error { case a, b(Int) }
public var g1 = 0
@inline(never) public func sink(_ v: Int) { g1 &+= v }
@inline(never) public func sinkObj(_ o: AnyObject) { g1 &+= 1 }

// An `any Error & Sendable` is an opaque existential (buffer, metadata, Error table): by address, returned through x8.
@inline(never) public func esCode(_ e: any Error & Sendable, _ k: Int) -> Int { e._code &+ k }
@inline(never) public func esMake(_ k: Int) -> any Error & Sendable { E.b(k) }
@inline(never) public func plainMake(_ k: Int) -> any Error { E.b(k) }
@inline(never) public func esCall(_ k: Int) -> Int { let e = esMake(k); return esCode(e, 5) }
public struct HoldES { var e: any Error & Sendable; var k: Int }
public struct HoldE { var e: any Error; var k: Int }
@inline(never) public func useHoldES(_ h: HoldES, _ j: Int) -> Int { sink(j); return h.k }
@inline(never) public func useHoldE(_ h: HoldE, _ j: Int) -> Int { sink(j); return h.k }
extension HoldES { @inline(never) public func m(_ j: Int) -> Int { sink(j); return k } }
public final class KeepES { var e: any Error & Sendable; var k: Int = 0; init(e: any Error & Sendable) { self.e = e }
  @inline(never) public func get() -> Int { k } }

// A generic struct constrained to a class-bound protocol of the Swift module.
public struct Box<T> { var t: T; var n: Int }
extension Box where T: Actor { @inline(never) public func viaActor(_ k: Int) -> Int { sinkObj(t); return n &+ k } }
extension Box where T: CustomStringConvertible { @inline(never) public func viaOpaque(_ k: Int) -> Int { n &+ k } }
