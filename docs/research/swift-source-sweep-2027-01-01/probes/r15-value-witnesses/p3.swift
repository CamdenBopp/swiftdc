// Probe 3: resilient SDK types (no fixed layout here) and a noncopyable type with a deinit.
import Foundation

public var gCount = 0
public let epoch = Date(timeIntervalSince1970: 0)          // global of a resilient type: __swift_allocate_value_buffer / __swift_project_value_buffer
public var lastURL = URL(fileURLWithPath: "/tmp")

@inline(never) public func sinkDate(_ d: Date) {}
@inline(never) public func sinkComp(_ c: Calendar.Component) {}
@inline(never) public func readEpoch() -> Date { epoch }
@inline(never) public func setURL(_ u: URL) { lastURL = u }               // assignWithCopy value witness for Foundation.URL
@inline(never) public func twoDates(_ d: Date) { sinkDate(d); sinkDate(d) }
@inline(never) public func maybeDate(_ d: Date?) -> Bool { d == nil }     // getEnumTagSinglePayload value witness for Foundation.Date
@inline(never) public func noDate() -> Date? { nil }                      // storeEnumTagSinglePayload
// A switch over a resilient enum reads its tag through the enum witness at +0x58 and compares with the case's tag global.
@inline(never) public func compKind(_ c: Calendar.Component) -> Int {
    switch c { case .era: return 1; case .year: return 2; case .day: return 3; default: return 0 }
}
// Building a no-payload case of a resilient enum injects the tag through the enum witness at +0x68.
@inline(never) public func dayComp() -> Calendar.Component { .day }
@inline(never) public func passDay() { sinkComp(.day) }

// A noncopyable struct with a deinit: destroying one runs user code.
public struct Token: ~Copyable {
    public var id: Int
    public var tag: String
    public init(id: Int) { self.id = id; self.tag = "t" }
    deinit { gCount += id }
}
@inline(never) public func useToken(_ t: consuming Token) -> Int { t.id }
@inline(never) public func dropToken(_ t: consuming Token) { }
@inline(never) public func makeAndDrop(_ n: Int) { let t = Token(id: n); gCount += t.id }
public struct Holder: ~Copyable { public var a: Token; public var b: Token }
@inline(never) public func dropHolder(_ h: consuming Holder) { }

// A private type inside a generic context.
private struct Hidden<T> { var v: T; var r: AnyObject? }
@inline(never) public func hidden<T>(_ x: T) -> Int { let h = Hidden(v: x, r: nil); let g = h; return MemoryLayout.size(ofValue: g) }
