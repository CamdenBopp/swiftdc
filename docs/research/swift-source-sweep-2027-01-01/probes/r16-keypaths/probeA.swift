// r16 probe A: key path patterns of every component kind.
public struct Inner { public var x: Int; public var y: Int }
public struct S {
    public var a: Int
    public let b: Int
    public var opt: Inner?
    public var tup: (Int, String)
    public var name: String
    public var comp: Int { a &+ 1 }
    public var cset: Int { get { a } set { a = newValue } }
    public subscript(i: Int) -> Int { get { a &+ i } set { a = newValue &- i } }
    public subscript(i: Int, s: String) -> Int { a &+ i &+ s.count }
    public func twice(_ n: Int) -> Int { n &* 2 }
}
public class C {
    public var n: Int = 0
    public final var f: Int = 1
    public var comp: Int { get { n } set { n = newValue } }
}
public protocol P { var req: Int { get } }

@inline(never) public func kpStored() -> KeyPath<S, Int> { \S.a }
@inline(never) public func kpLet() -> KeyPath<S, Int> { \S.b }
@inline(never) public func kpNested() -> KeyPath<S, Int?> { \S.opt?.y }
@inline(never) public func kpForce() -> KeyPath<S, Int> { \S.opt!.y }
@inline(never) public func kpTuple() -> KeyPath<S, String> { \S.tup.1 }
@inline(never) public func kpComputed() -> KeyPath<S, Int> { \S.comp }
@inline(never) public func kpSettable() -> WritableKeyPath<S, Int> { \S.cset }
@inline(never) public func kpClassStored() -> ReferenceWritableKeyPath<C, Int> { \C.n }
@inline(never) public func kpClassFinal() -> ReferenceWritableKeyPath<C, Int> { \C.f }
@inline(never) public func kpClassComputed() -> ReferenceWritableKeyPath<C, Int> { \C.comp }
@inline(never) public func kpSub(_ i: Int, _ z: Int) -> KeyPath<S, Int> { \S.[i] }
@inline(never) public func kpSub2(_ i: Int, _ s: String) -> KeyPath<S, Int> { \S.[i, s] }
@inline(never) public func kpGeneric<T: P>(_: T.Type) -> KeyPath<T, Int> { \T.req }
@inline(never) public func kpExternal() -> KeyPath<String, Int> { \String.count }
@inline(never) public func kpExternalGeneric() -> KeyPath<[Int], Int?> { \[Int].first }
@inline(never) public func kpIdentity() -> KeyPath<S, S> { \S.self }

@inline(never) public func getPartial(_ s: S, _ k: PartialKeyPath<S>, _ z: Int) -> Any { s[keyPath: k] }
@inline(never) public func getAny(_ s: S, _ k: AnyKeyPath, _ z: Int) -> Any? { s[keyPath: k] }
@inline(never) public func modify(_ s: inout S, _ k: WritableKeyPath<S, Int>, _ z: Int) -> Int { s[keyPath: k] &+= 5; return z }
@inline(never) public func modifyRef(_ c: C, _ k: ReferenceWritableKeyPath<C, Int>, _ z: Int) -> Int { c[keyPath: k] &+= 5; return z }
@inline(never) public func readStr(_ s: S, _ k: KeyPath<S, String>, _ z: Int) -> Int { s[keyPath: k].count &+ z }
@inline(never) public func mapped(_ xs: [S]) -> [Int] { xs.map(\.a) }
@inline(never) public func applied(_ s: S) -> Int { s[keyPath: \S.comp] }
@inline(never) public func appended(_ k: KeyPath<S, Inner>) -> KeyPath<S, Int> { k.appending(path: \Inner.y) }
