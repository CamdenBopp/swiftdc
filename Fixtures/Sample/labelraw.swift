// Raw identifiers (SE-0451) that hold the characters a printed name is
// parsed by: a comma, each bracket, a quote, a colon and a dot. The
// demangler prints one with its backticks and U+00A0 for each space
// (`init(`a, b`: Swift.Int, k: Swift.Int)`), and all of it is one name.
// Every initializer takes two words, the labelled one and `k`.
//     bl init(`a, b`:k:)   ; madd x0, k, #3, x
//     bl init(`a(b`:k:)    ; madd x0, k, #5, x
//     bl init(`a)b`:k:)    ; madd x0, k, #7, x
//     bl init(`a: b`:k:)   ; madd x0, k, #9, x
//     bl init(`a"b`:k:)    ; madd x0, k, #13, x
//     bl init(`a<b`:k:)    ; madd x0, k, #15, x
//     bl init(`a[b`:k:)    ; madd x0, k, #17, x
public struct R {
    var s: Int
    // True behaviour: s = x + k*3.
    @inline(never) public init(`a, b` x: Int, k: Int) { s = x &+ k &* 3 }
    // True behaviour: s = x + k*5.
    @inline(never) public init(`a(b` x: Int, k: Int) { s = x &+ k &* 5 }
    // True behaviour: s = x + k*7.
    @inline(never) public init(`a)b` x: Int, k: Int) { s = x &+ k &* 7 }
    // True behaviour: s = x + k*9.
    @inline(never) public init(`a: b` x: Int, k: Int) { s = x &+ k &* 9 }
    // True behaviour: s = x + k*13.
    @inline(never) public init(`a"b` x: Int, k: Int) { s = x &+ k &* 13 }
    // True behaviour: s = x + k*15.
    @inline(never) public init(`a<b` x: Int, k: Int) { s = x &+ k &* 15 }
    // True behaviour: s = x + k*17.
    @inline(never) public init(`a[b` x: Int, k: Int) { s = x &+ k &* 17 }
}
// True behaviour: a + b*21. The function's own name is raw too.
@inline(never) public func `f(g`(_ a: Int, `h,i.j` b: Int) -> Int { a &+ b &* 21 }
// True behaviour: each calls one two-argument function with (a, b).
@inline(never) public func comma(_ a: Int, _ b: Int) -> Int { R(`a, b`: a, k: b).s }
@inline(never) public func open(_ a: Int, _ b: Int) -> Int { R(`a(b`: a, k: b).s }
@inline(never) public func close(_ a: Int, _ b: Int) -> Int { R(`a)b`: a, k: b).s }
@inline(never) public func colon(_ a: Int, _ b: Int) -> Int { R(`a: b`: a, k: b).s }
@inline(never) public func quote(_ a: Int, _ b: Int) -> Int { R(`a"b`: a, k: b).s }
@inline(never) public func angle(_ a: Int, _ b: Int) -> Int { R(`a<b`: a, k: b).s }
@inline(never) public func square(_ a: Int, _ b: Int) -> Int { R(`a[b`: a, k: b).s }
@inline(never) public func rawName(_ a: Int, _ b: Int) -> Int { `f(g`(a, `h,i.j`: b) }
