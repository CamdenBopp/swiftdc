// The last release of a stack-promoted object runs its deinit. The
// compiler promotes an object to the stack (`swift_initStackObject`) only
// when it does not escape; when the deinit is not inlined, its effects
// happen inside the `swift_release` that ends the object's life.
//
// TRUE:
//   scoped() prints 1, then the deinit's 2, then 3: at -O and -Osize the
//            release of the stack object sits between `touch` and `note(3)`
//   heapField(h) = `h.r = nil; note(6)`: the release of a field's old value
//            is not a stack object's, its deinit is unknown here: hidden

@inline(never) public func note(_ n: Int) { print(n) }
@inline(never) public func touch(_ o: AnyObject) { _ = o }
public var deinits = 0

public final class Resource {
    public var id = 0
    public init() {}
    deinit { note(2); deinits += 1 }
}

public func scoped() {
    note(1)
    do { let r = Resource(); touch(r) }
    note(3)
}

public final class Owner { public var r: Resource? = Resource() }
public func heapField(_ h: Owner) {
    h.r = nil
    note(6)
}
