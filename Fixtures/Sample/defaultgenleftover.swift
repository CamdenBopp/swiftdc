// A default-argument generator declares no parameter of its own: the list
// its name prints is the function's it supplies a default for
// (swift/lib/SIL/IR/TypeLowering.cpp, getDefaultArgGeneratorInterfaceType:
// `CanAnyFunctionType::get(sig, {}, result)`). `seed > 3` is no constant,
// so at -Onone, -O and -Osize the caller calls the generator:
//     bl scale            ; x0 = scale(n)
//     mov x20, x0
//     bl <default argument 2 of label(_:_:loud:)>
//     and w2, w0, #1
// The generator (`adrp; ldr x8, [seed]; cmp x8, #3; cset w0, gt`) reads no
// argument register. x0 at its call is only what scale left there.
//
// True behaviour:
//   useDefaults(n) = scale(n) &+ label(n, 4, loud: seed > 3).count
//   useMember(n, c) = c.bump(scale(n), loud: seed > 5)
//   useImported(n)  = scale(n) &+ <lib.scale's default for `by`>
//   useControl(n)   = scale(n) &+ seedPlusOne()
// `loud` is masked with `& 1`, so each Bool generator's call is spelled
// with its list. `bump` is a member, which only its generator's body
// proves takes nothing; `lib.scale`'s generator is another image's (bound
// by its mangled name, no body here), which only its name proves: a
// function at the top level of a module that is not generic.
// `seedPlusOne` reads `seed` as the generators do and lists no formal: the
// control for what the body rule already shows.
public var seed = 7
@inline(never) public func scale(_ n: Int) -> Int { n &* 3 }
@inline(never) public func seedPlusOne() -> Int { seed &+ 1 }
@inline(never) public func label(_ n: Int, _ m: Int, loud: Bool = seed > 3) -> String {
    loud ? "A" : String(n &+ m)
}
public final class Counter {
    public var v = 3
    public init() {}
    @inline(never) public func bump(_ n: Int, loud: Bool = seed > 5) -> Int { loud ? v &+ n : n }
}
@_silgen_name("$s3lib5scale_2byS2i_SitFfA0_") func libScaleDefault() -> Int

@inline(never) public func useDefaults(_ n: Int) -> Int { scale(n) &+ label(n, 4).count }
@inline(never) public func useMember(_ n: Int, _ c: Counter) -> Int { c.bump(scale(n)) }
@inline(never) public func useImported(_ n: Int) -> Int { scale(n) &+ libScaleDefault() }
@inline(never) public func useControl(_ n: Int) -> Int { scale(n) &+ seedPlusOne() }
