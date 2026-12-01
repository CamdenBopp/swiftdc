// A typed throw whose path joins the return's own epilogue. A function
// that returns nothing has no result to keep apart from the error's tag,
// so the optimizer folds the throw's `mov w0, #tag` into the shared tail:
// `mov w21, #1; b tail` … `tail: mov w0, #1; ret`. The error is what x0
// holds at the `ret` along the throwing path, not at the branch into it.
// Built at -Onone, -O and -Osize.

public enum Fault: Error { case low, mid, high }

@inline(never) public func note(_ n: Int) { print(n) }

// throw .mid, tag 1.
@inline(never) public func midOrNote(_ b: Bool) throws(Fault) { if b { throw .mid }; note(1) }
// throw .low, tag 0.
@inline(never) public func lowOrNote(_ b: Bool) throws(Fault) { if b { throw .low }; note(2) }
// throw .high, tag 2.
@inline(never) public func highOrNote(_ b: Bool) throws(Fault) { if b { throw .high }; note(3) }

// The card's own shape: a float and an integer result beside the error.
// The error pairs with the integer register, x0. throw .high.
@inline(never) public func mixed(_ b: Bool) throws(Fault) -> (Double, UInt64) { if b { throw .high }; return (2.5, 7003) }

// Two throwing paths with different errors into one tail: each names its
// own.
@inline(never) public func either(_ k: Int) throws(Fault) {
    if k < 0 { throw .low }
    if k > 100 { throw .high }
    note(k)
}

// An untyped throw joins its tail too. Its error is a box in x21, and x0
// says nothing about it.
public struct Plain: Error { public var code: Int }
@inline(never) public func untyped(_ b: Bool) throws { if b { throw Plain(code: 7) }; note(4) }

// Two bodies authored in typedthrowtail.s:
// - forked(_:_:) throws(Fault): one throwing path end reaches two tails
//   with different tags, so the end names neither.
// - wideTail(_:) throws(Fault) -> Big: a five-word result, so the error
//   goes through a buffer and the tail's x0 is not its tag.
public struct Big { public var a: UInt64, b: UInt64, c: UInt64, d: UInt64, e: UInt64 }

// A payload is not a tag: declined.
public struct Code: Error { public var code: UInt64 }
@inline(never) public func coded(_ b: Bool, _ k: UInt64) throws(Code) { if b { throw Code(code: k &+ 9) }; note(5) }
