// A parameter read after two executor hops, in a function whose middle
// funclet opens a frame.
//
// callGA: `await gaFunc(x)`, where gaFunc is isolated to a global actor
// and returns x - 4. The entry stores x to the context and hops to the
// generic executor. The first resume funclet calls swift_once for the
// actor's shared instance, so it opens the async frame record and saves
// x22 in it (`str x22, [sp, #8]`), then hops to the actor. The second
// resume funclet returns x - 4 from the context slot.
@globalActor public actor GA { public static let shared = GA() }
@GA func gaFunc(_ x: Int) -> Int { x - 4 }
public func callGA(_ x: Int) async -> Int { await gaFunc(x) }
