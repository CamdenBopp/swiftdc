import Foundation
// A stored property of resilient type (Foundation.Date) makes every later
// field's offset a load of its `direct field offset` global (NonConstantDirect).
public final class Event {
    public var id: Int = 1            // fixed: +0x10
    public var when: Date = Date()    // resilient size
    public var count: Int = 7         // offset only known at load time
    public var flag: Bool = false
    public init() {}
    @inline(never) public func readId() -> Int { id &+ 1 }
    @inline(never) public func readCount() -> Int { count &+ 1 }
    @inline(never) public func setCount(_ v: Int) { count = v }
    @inline(never) public func readFlag() -> Bool { flag }
}
