import Foundation

// A `@convention(block)` formal is one object pointer in one integer
// register, with no context word: the formal after it is in the next
// register. `callBlock(b, x, sentinel)` takes b in x0, x in w1 and sentinel
// in x2. Calling the block passes the block itself in x0 ahead of x.

nonisolated(unsafe) public var bfTotal = 0

@inline(never)
public func bfSink(_ a: Int, _ b: Int) { bfTotal = bfTotal &+ a &+ b }

// True: bfSink(Int(b(x)), sentinel)
@inline(never)
public func callBlock(_ b: @convention(block) (Int32) -> Int32, _ x: Int32, _ sentinel: Int) -> Int32 {
    let r = b(x)
    bfSink(Int(r), sentinel)
    return r
}

// True: callBlock(b, x &+ 1, sentinel &+ 7)
@inline(never)
public func passOnBlock(_ b: @convention(block) (Int32) -> Int32, _ x: Int32, _ sentinel: Int) -> Int32 {
    callBlock(b, x &+ 1, sentinel &+ 7)
}

// True: callBlock(<a block>, 5, 99)
@inline(never)
public func useOwnedBlock() -> Int32 {
    callBlock({ $0 &* 3 &+ 1 }, 5, 99)
}

// True: callBlock(<a block that captures k>, 6, 98)
@inline(never)
public func useCapturingBlock(_ k: Int32) -> Int32 {
    callBlock({ $0 &+ k }, 6, 98)
}

// An Optional of a block is one word too, and is not claimed.
// True: bfSink(Int(x), sentinel) either way.
@inline(never)
public func takeOptionalBlock(_ b: (@convention(block) (Int32) -> Int32)?, _ x: Int32, _ sentinel: Int) -> Int32 {
    bfSink(Int(x), sentinel)
    return b == nil ? 0 : 1
}
