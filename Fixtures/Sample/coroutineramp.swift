// A `yield_once` accessor's ramp ends in `ret`, but that `ret` yields: x0 is
// the resume funclet and x1 the yielded value (or address). The accessor
// finishes only in a `.resume.N` continuation (sprint #158, M06-a).
// TRUE: `pick`'s _read bumps `hits`, yields `a` when `flag` is set and
// `b &* 7` otherwise, and adds 1000 to `hits` on resume; its _modify yields
// `&a` or `&b` and adds 2 on resume. `scaled`'s _modify yields the address
// of a stack temporary, not a stored field. `count`'s _modify yields
// `&self.count`. `plain` is an ordinary getter that returns.
public final class Pair {
    public var a: Int = 1
    public var b: Int = 2
    public var flag: Bool = false
    public var hits: Int = 0
    public var count: Int = 0
    public var pick: Int {
        _read {
            hits &+= 1
            if flag { yield a } else { yield b &* 7 }
            hits &+= 1000
        }
        _modify {
            if flag { yield &a } else { yield &b }
            hits &+= 2
        }
    }
    public var scaled: Int {
        get { count &* 3 }
        _modify {
            var temporary = count &* 3
            yield &temporary
            count = temporary / 3
        }
    }
    public var plain: Int { flag ? a : b &* 7 }
}
