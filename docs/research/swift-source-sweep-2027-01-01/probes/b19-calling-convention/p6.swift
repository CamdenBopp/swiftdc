// Probe 6: calls to imported Swift members whose callee has no body here, made while the caller's own
// formals are still in the argument registers. Each callee takes fewer registers than are live.
@inline(never) public func sink(_ a: Int, _ b: Int) -> Int { a &* 3 &+ b }

// Int.description.getter: self in x0, nothing else.
@inline(never) public func intDesc(_ a: Int, _ b: Int, _ c: Int) -> String { a.description }
// Double.description.getter: self in d0, no general register at all.
@inline(never) public func dblDesc(_ x: Double, _ b: Int, _ c: Int) -> String { x.description }
// String.lowercased(): self in x0, x1.
@inline(never) public func lower(_ s: String, _ b: Int, _ c: Int) -> String { s.lowercased() }
// String.hasPrefix(String): formal x0, x1; self x2, x3.
@inline(never) public func prefixed(_ s: String, _ p: String, _ b: Int, _ c: Int) -> Bool { s.hasPrefix(p) }
// Dictionary.subscript.getter: key address x0, self x1, K, V metadata and the Hashable table; result through x8.
@inline(never) public func lookup(_ d: [String: [Int]], _ k: String, _ b: Int, _ c: Int) -> [Int]? { d[k] }
// Array.subscript.getter at -Onone; Array.first is a Collection extension getter.
@inline(never) public func firstOf(_ xs: [String], _ b: Int, _ c: Int) -> String? { xs.first }
// Character.isNumber.getter: self in x0, x1.
@inline(never) public func isNum(_ ch: Character, _ b: Int, _ c: Int) -> Bool { ch.isNumber }
// Array.count.getter at -Onone: self x0, Element metadata x1.
@inline(never) public func countOf(_ xs: [String], _ b: Int, _ c: Int, _ d: Int) -> Int { xs.count &+ d }
// Optional.map is generic and inlined; Substring.init(String) takes two words.
@inline(never) public func sub(_ s: String, _ b: Int, _ c: Int) -> Substring { Substring(s) }
// Int.init(String): Optional<Int> result; formal x0, x1.
@inline(never) public func parse(_ s: String, _ b: Int, _ c: Int) -> Int { Int(s) ?? b }
// String.init(repeating:count:): two String words then the count.
@inline(never) public func rep(_ b: Int, _ s: String, _ c: Int, _ d: Int) -> String { String(repeating: s, count: b) }
