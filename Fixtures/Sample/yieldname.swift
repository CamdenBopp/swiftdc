// Names that end in `.read` or `.modify` and are not coroutine ramps, beside
// two that are.
//
// A `_read` or `_modify` accessor is a `yield_once` coroutine: its ramp's
// `ret` hands back the continuation in x0 and the yielded value after it, so
// that `ret` is a yield. Nothing else here is a coroutine, and each of the
// others returns (or tail-calls) in the ordinary way:
//
// - `variable initialization expression of YieldName.Ledger.read`: the
//   initial value of a stored property that happens to be named `read`.
//   -Onone: `bl seed; ret`, returning seed(41). -O and -Osize: `mov w0, #41;
//   b seed`, a tail call.
// - `variable initialization expression of YieldName.Ledger.modify`: the
//   same for a property named `modify`, returning seed(7).
// - `key path getter for YieldName.Note.read : YieldName.Note` and its
//   setter: the thunks of a key path to a computed property named `read`.
//   The getter calls `Note.read.getter` (or loads the bit, inlined) and
//   stores one byte through the result pointer, then `ret`.
// - `type metadata accessor for YieldName.modify`: returns the metadata
//   address of a struct named `modify` in x0 and 0 in x1.
// - `closure #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.scaled.modify`
//   (-Onone only; inlined away at -O and -Osize): returns arg &* 3 &+ hits.
// - `$defer #1 () -> () in YieldName.Ledger.value.modify` (-Onone only):
//   stores seed(hits) to hits and returns nothing.
// - `helper #1 (Swift.Int) -> Swift.Int in YieldName.Ledger.total.read`
//   (-Onone only): returns seed(arg).
//
// The controls, ramps at every level: `YieldName.Ledger.value.modify`
// yields &storage, and `YieldName.Ledger.total.read` yields a computed Int.
@inline(never) func seed(_ x: Int) -> Int { x &+ 1 }
@inline(never) func apply(_ f: (Int) -> Int, _ v: Int) -> Int { f(v) }

public final class Ledger {
    var storage: Int = 0
    var hits: Int = 0
    public var read: Int = seed(41)
    public var modify: Int = seed(7)

    public var value: Int {
        get { storage }
        _modify {
            defer { hits = seed(hits) }
            yield &storage
        }
    }
    public var scaled: Int {
        get { storage }
        _modify {
            storage = apply({ $0 &* 3 &+ self.hits }, storage)
            yield &storage
        }
    }
    public var total: Int {
        _read {
            func helper(_ x: Int) -> Int { seed(x) }
            yield helper(storage)
        }
    }
    public init() {}
}

public final class Note {
    var bits: Int = 0
    public var read: Bool {
        get { bits & 1 != 0 }
        set { bits = newValue ? bits | 1 : bits & ~1 }
    }
    public init() {}
}
public func readPath() -> ReferenceWritableKeyPath<Note, Bool> { \Note.read }

public struct modify { public var a: Int; public var b: [Int] }
public func modifyType() -> Any.Type { modify.self }
