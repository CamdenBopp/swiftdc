// A dynamic async function and its replacement in one image. The record's
// replacement field points at the replacement's async function pointer
// (`…Tu`: relative code, context size), not at code.
// True behaviour: fetch(x) is x + 1 after one suspension; fetchReplaced is
// the previous fetch plus 40.
@inline(never) func pause() async { await Task.yield() }
public dynamic func fetch(_ x: Int) async -> Int { await pause(); return x &+ 1 }
@_dynamicReplacement(for: fetch(_:))
public func fetchReplaced(_ x: Int) async -> Int { await fetch(x) &+ 40 }
public struct Box {
    public var stored: Int
    public dynamic var slot: Int {
        _read { yield stored }
        _modify { yield &stored }
    }
}
extension Box {
    @_dynamicReplacement(for: slot)
    public var slotReplaced: Int {
        _read { yield stored &+ 1 }
        _modify { var t = stored &+ 1; yield &t; stored = t }
    }
}
