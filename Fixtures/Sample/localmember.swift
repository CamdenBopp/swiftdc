// Members of a type declared inside a function. The demangler prints one
// with its context after it, so its name has no qualifying dot:
//     init(q: Swift.Int) -> L #1 in LocalMember.loc(…) -> Swift.Int in L #1 in LocalMember.loc(…) -> Swift.Int
//     lm(Swift.Int, Swift.Int) -> Swift.Int in L #1 in LocalMember.loc(…) -> Swift.Int
// `loc` calls the initializer with only x0 set: x1 still holds its own
// second parameter, which the initializer does not take.
//     bl init(q:)                       ; x0 = a, x1 = b left over
//     mov x2, x0 ; x0 = b ; x1 = a ; bl lm   ; self.q follows the formals
// True behaviour: loc(a, b) = L(q: a).lm(b, a) = a - b + a.
@inline(never) public func loc(_ a: Int, _ b: Int) -> Int {
    struct L {
        var q: Int
        @inline(never) init(q: Int) { self.q = q }
        // True behaviour: y - x + q.
        @inline(never) func lm(_ x: Int, _ y: Int) -> Int { y &- x &+ q }
    }
    return L(q: a).lm(b, a)
}
