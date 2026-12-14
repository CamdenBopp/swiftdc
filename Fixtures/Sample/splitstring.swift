// Sprint L08-d. A String is two lowered words, and each takes the next
// integer place on its own (swift/lib/IRGen/GenCall.cpp, the exploded
// operands). After seven Ints the first word is x7 and the second is the
// first stack word; after eight, both are stack words. The formals after
// it follow its words:
//
//     split:  mov x1, x7; ldr x2, [sp]      // s
//             ldr x8, [sp, #8]              // z
//
// Every Int is read, so -O keeps the whole signature.
// Built at -Onone and -O.

@inline(never) public func sink(_ s: String) -> Int { s.utf8.count }
nonisolated(unsafe) public var lastNoted = 0.0
@inline(never) public func noteD(_ d: Double) { lastNoted = d }

// s in x7 and [sp], z at [sp, #8]. Returns sink(s) + 3z + (a ^ b ^ c ^ d ^ e ^ f ^ g).
@inline(never) public func split(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                 _ s: String, _ z: Int) -> Int {
    sink(s) &+ z &* 3 &+ (a ^ b ^ c ^ d ^ e ^ f ^ g)
}
// s at [sp] and [sp, #8], z at [sp, #16]. Returns sink(s) + 5z + (a | b | c | d | e | f | g | h).
@inline(never) public func whole(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                 _ s: String, _ z: Int) -> Int {
    sink(s) &+ z &* 5 &+ (a | b | c | d | e | f | g | h)
}
// i at [sp], s at [sp, #8] and [sp, #16], z at [sp, #24]. Returns sink(s) + 7z - i + (a & b & c & d & e & f & g & h).
@inline(never) public func deep(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ h: Int,
                                _ i: Int, _ s: String, _ z: Int) -> Int {
    sink(s) &+ z &* 7 &- i &+ (a & b & c & d & e & f & g & h)
}
// Control, placed before this sprint: s in x6 and x7, z at [sp]. Returns sink(s) + 9z + (a ^ b ^ c ^ d ^ e ^ f).
@inline(never) public func fits(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int,
                                _ s: String, _ z: Int) -> Int {
    sink(s) &+ z &* 9 &+ (a ^ b ^ c ^ d ^ e ^ f)
}

public enum Fault: Error { case low }
// Control: a typed throw changes what a footprint proves, and nothing past s is placed.
@inline(never) public func splitTyped(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                      _ s: String, _ z: Int) throws(Fault) -> Int {
    if z == 0 { throw .low }
    return sink(s) &+ z &* 11 &+ (a ^ b ^ c ^ d ^ e ^ f ^ g)
}
// Control: an Optional<Int> at the edge is a payload and a tag, not a String.
@inline(never) public func optionalAtEdge(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                          _ o: Int?, _ z: Int) -> Int {
    (o ?? 13) &+ z &* 13 &+ (a ^ b ^ c ^ d ^ e ^ f ^ g)
}
// Nine Doubles put y at [sp] before s reaches x7: s is x7 and [sp, #8], z is [sp, #16].
// Returns sink(s) + 17z + (a ^ … ^ g), after noteD(p + … + y).
@inline(never) public func afterSpilledDouble(
    _ p: Double, _ q: Double, _ r: Double, _ t: Double, _ u: Double, _ v: Double, _ w: Double, _ x: Double, _ y: Double,
    _ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int, _ s: String, _ z: Int
) -> Int {
    noteD(p + q + r + t + u + v + w + x + y)
    return sink(s) &+ z &* 17 &+ (a ^ b ^ c ^ d ^ e ^ f ^ g)
}

// Control, placed before this sprint: s in x1 and x2, z in x3. Returns sink(s) + 19z - a.
@inline(never) public func early(_ a: Int, _ s: String, _ z: Int) -> Int { sink(s) &+ z &* 19 &- a }

// Control: a method's formals are seeded whole or not at all, and one that
// reaches the stack seeds none. Returns sink(s) + 23z + (a ^ … ^ g) + bias.
public final class Holder {
    public var bias = 0
    public init() {}
    @inline(never) public func splitMethod(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ e: Int, _ f: Int, _ g: Int,
                                           _ s: String, _ z: Int) -> Int {
        sink(s) &+ z &* 23 &+ (a ^ b ^ c ^ d ^ e ^ f ^ g) &+ bias
    }
}

// A literal for s, k + 40 for z.
@inline(never) public func callSplit(_ k: Int) -> Int { split(1, 2, 3, 4, 5, 6, 7, "split", k &+ 40) }
// The caller's own String handed on, k for z.
@inline(never) public func passSplit(_ s: String, _ k: Int) -> Int { split(k, 2, 3, 4, 5, 6, 7, s, k &- 41) }
@inline(never) public func callWhole(_ k: Int) -> Int { whole(1, 2, 3, 4, 5, 6, 7, 8, "whole", k &+ 42) }
@inline(never) public func callDeep(_ k: Int) -> Int { deep(1, 2, 3, 4, 5, 6, 7, 8, 9, "deep", k &+ 43) }
@inline(never) public func callFits(_ k: Int) -> Int { fits(1, 2, 3, 4, 5, 6, "fits", k &+ 44) }
@inline(never) public func callOptional(_ k: Int) -> Int { optionalAtEdge(1, 2, 3, 4, 5, 6, 7, k, k &+ 45) }
@inline(never) public func callTyped(_ k: Int) -> Int { (try? splitTyped(1, 2, 3, 4, 5, 6, 7, "typed", k &+ 46)) ?? 0 }
