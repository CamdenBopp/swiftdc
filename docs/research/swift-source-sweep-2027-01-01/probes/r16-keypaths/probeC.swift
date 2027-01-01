// r16 probe C: method key paths (SE-0479, experimental feature KeyPathWithMethodMembers).
// Thunk helpers: `key path applied method` (TkMA, returns the call's result) and
// `key path unapplied method` (Tkmu, returns the method as a function value).
public struct S {
    public var a: Int
    public func twice(_ n: Int, _ m: Int) -> Int { n &* 2 &+ m &+ a }
}
@inline(never) public func kpApplied(_ z: Int) -> KeyPath<S, Int> { \S.twice(21, z) }
@inline(never) public func kpUnapplied() -> KeyPath<S, (Int, Int) -> Int> { \S.twice }
