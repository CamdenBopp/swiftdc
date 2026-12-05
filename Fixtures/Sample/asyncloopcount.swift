// A loop over an awaited Objective-C completion-handler method (the provider
// is objcasynccompletion.h's CCLoader).
//
// The lowering: each trip builds a continuation, stores the address of the
// funclet that resumes it into the continuation's context, sends the message
// and calls swift_continuation_await. At -Onone the function is an entry and
// three resume funclets (`…TY0_`, `…TQ1_`, `…TY2_` in the symbol table): the
// hop after the entry, the await's return, and the hop back to the loop.
//
// True behaviour: loopFetch(l, x) calls `fetch(acc + i)` for i in 0 ..< (x &
// 3), each result becoming acc, and returns the last acc plus x * 7 + 3.
// oneFetch is the control with no loop.
import Foundation

@inline(never)
public func loopFetch(_ l: CCLoader, _ x: Int) async -> Int {
    let keep = x &* 7 &+ 3
    var acc = x
    var i = 0
    while i < (x & 3) {
        acc = await l.fetch(acc &+ i)
        i &+= 1
    }
    return acc &+ keep
}

@inline(never)
public func oneFetch(_ l: CCLoader, _ x: Int) async -> Int {
    await l.fetch(x) &+ 1
}
