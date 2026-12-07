// A callee that tests an Optional scalar's tag and never reads its payload.
// At -O and -Osize LLVM's dead-argument pass makes every caller in the module
// pass poison for the payload, so the caller writes only the tag register
// (`mov w1, #0`) and the payload register keeps whatever was in it: an
// earlier call's result, or the caller's own formal.
//
// The true behaviour, at every level:
//   afterCall()      = mix(1234, 5) &+ present(77, 22)   the payload is 77
//   fromFormal(x)    = present(77, x &+ 1)
//   passedOn(x, y)   = present(y, x)
//   absent(x)        = present(nil, x)                   the tag alone says nil
//   readPayload(x)   = payloadRead(77, x)                this callee reads it
//   narrow(x)        = present32(77, x)                  payload and tag share x0
// At -Onone the payload is written and `present(77, 22)` is the true render.

@inline(never) public func mix(_ a: Int, _ b: Int) -> Int { a &* 31 &+ b }
@inline(never) public func present(_ o: Int?, _ k: Int) -> Int { o == nil ? k : k &+ 1 }
@inline(never) public func payloadRead(_ o: Int?, _ k: Int) -> Int { (o ?? 3) &+ k }
@inline(never) public func present32(_ o: Int32?, _ k: Int) -> Int { o == nil ? k : k &+ 1 }

@inline(never) public func afterCall() -> Int { let a = mix(1234, 5); return a &+ present(77, 22) }
@inline(never) public func fromFormal(_ x: Int) -> Int { present(77, x &+ 1) }
@inline(never) public func passedOn(_ x: Int, _ y: Int) -> Int { present(y, x) }
@inline(never) public func absent(_ x: Int) -> Int { present(nil, x) }
@inline(never) public func readPayload(_ x: Int) -> Int { payloadRead(77, x) }
@inline(never) public func narrow(_ x: Int) -> Int { present32(77, x) }
