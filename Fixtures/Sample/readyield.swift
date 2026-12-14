// A `_read` accessor's ramp returns the continuation in x0 and the value
// it yields after it (sprint 208, O07-a). For one integer word the yield
// is direct in x1:
//
//   bl  swift_beginAccess
//   ldr x1, [x20, #0x10]        <- self.count, the yielded value
//   adrp x0, …; add x0, x0, …   <- the continuation, not a value
//   ret
//
// True behaviour: Counter.borrowed yields self.count. Counter.scaled
// yields what `scale()` returns. Counter.ratio yields a Double (in d0,
// not x1). Counter.flag yields a Bool, less than a word. Pair.borrowed
// yields its struct's `count`, which arrives in an argument register,
// not through self in x20. Counter.label yields a String, two words.
// Counter.slot's modify yields the address `storage` holds and its read
// the Int at that address.
public final class Counter {
    var count = 3
    var weight = 1.5
    var on = true
    var name = "abc"
    var storage = UnsafeMutablePointer<Int>.allocate(capacity: 1)

    public var borrowed: Int { _read { yield count } }
    public var scaled: Int { _read { yield scale() } }
    public var ratio: Double { _read { yield weight } }
    public var flag: Bool { _read { yield on } }
    public var plain: Int { count }
    // Two words: x1 holds only the first.
    public var label: String { _read { yield name } }
    // The modify ramp yields the address held in `storage`, a pointer
    // loaded from self: a value in x1 that is not the Int it names.
    public var slot: Int {
        _read { yield storage.pointee }
        _modify { yield &storage.pointee }
    }

    @inline(never) func scale() -> Int { count &* 2 }
}

public struct Pair {
    public var count: Int
    public var other: Int
    public var borrowed: Int { _read { yield count } }
}
