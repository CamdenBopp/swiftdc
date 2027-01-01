// Probe 7: IRGen's per-module helpers for resilient (non-fixed-size) values.
import Foundation
// a global of a resilient type lives in a value buffer:
// __swift_allocate_value_buffer(type, buffer) / __swift_project_value_buffer(type, buffer)
public let epoch: Date = Date(timeIntervalSince1970: 0)
public var lastURL: URL? = nil
@inline(never) public func sinceEpoch(_ pad: Int, _ d: Date) -> Double { d.timeIntervalSince(epoch) }
// Optional of a resilient type: __swift_getEnumTagSinglePayload(value, 1, type)
@inline(never) public func hasURL(_ u: URL?) -> Bool { u != nil }
@inline(never) public func setURL(_ u: URL) { lastURL = u }
@inline(never) public func clearURL(_ pad: Int) { lastURL = nil }
@inline(never) public func orNow(_ d: Date?) -> Date { d ?? Date() }
public struct Rec { public var when: Date; public var id: Int
  public init(id: Int, when: Date) { self.id = id; self.when = when } }
@inline(never) public func recWhen(_ r: Rec) -> Date { r.when }
public final class Holder { public var d: Date; public var x: Int = 3; public init(d: Date) { self.d = d } }
@inline(never) public func holderX(_ h: Holder) -> Int { h.x }
