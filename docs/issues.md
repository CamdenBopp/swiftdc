# Open issues

Everything known to be wrong, missing or declined that nobody is working
on. An item moves to [in_flight.md](in_flight.md) when work starts and to
[fixed.md](fixed.md) when its commit lands. The procedure is in
[CLAUDE.md](../CLAUDE.md#tracking-files).

Every entry carries its id, where it came from, the evidence, and a
bracketed status with the date and commit it was last checked at. An entry
without a reproduction says so. Line numbers quoted from older reports are
stale: trust the symbol name.

The engineering record of each fix (mechanism, numbers, blast radius) stays
in [PRODUCTION-READINESS.md](PRODUCTION-READINESS.md). This file is the
list of what is left.

## The sprint queue

The sprints are not listed here. [ABI-SPRINTS.md](ABI-SPRINTS.md) is the
ordered queue and the only place a sprint's status is kept: read its
status column for what is open, partly done or declined, and take the
next sprint from there. This file holds what the queue does not: the
sweep triage and what was found in passing.

## Sweep triage of 2026-12-03

Twenty source sweeps (s01 to s20) rendered small Swift, C and Objective-C
programs at each optimization level and reported what read wrong. The
integrator's triage of them lived only in a session scratchpad until this
file. `R` means the integrator reproduced it then. Soundness items come
first, in the triage's ranked order where it gave one.

### Wrong output (soundness)

Ranked order from the triage, for the items still listed: s19-1, TASKPRIO, s15-2, s15-1, s10-1, s20-1, s08-1 (s03-2, s16-1, s09-1 and the OSIZEASYNC header are fixed, see fixed.md).

- receiver-other-imports (what s09-1 left): imported `String.hasSuffix`, `lowercased()` and `uppercased()` FIXED 2026-12-07 (see fixed.md). The in-image String extension method (`appending2`) is FIXED 2027-01-01 (b66e2c39: the dropped formal is marked `…`). `hasPrefix` is fixed (fixed.md, 2026-12-05). What is left is declined, not wrong: `Array.contains` reads `contains(self: ?, ?)` and an in-image two-word struct's receiver reads `(?, ?)`. Source: the s09-1 agent; the integrator saw `lowercased()` and the -Onone `(?, ?)` in stringreceiverlabel.swift. [rechecked 2027-01-01 at d75e17b7 with a probe of my own at -Onone, -O and -Osize: no wrong render left; the declines are reconstruction quality]
- s15-1 R: an indirect call's target register counted as argument 1 (`blr x0` after a resilient method lookup: `indirect_call(?, recovered_args: [method lookup function…])`); receiver x20 dropped. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2026-12-07 on 8340de5c with a probe of my own (scratchpad `tp/`, -Onone, -O, -Osize): `speakOf(_ a: Animal)` on a library-evolution class reads `dispatch thunk of Prov.Animal.speak(self: arg0)`, the receiver in x20, no target register as an argument. Wrong render not reproduced] [rechecked 2027-01-01 at b75b2c0e by a read-only agent with probes of its own at -Onone, -O and -Osize (scratchpad `q1/old/s15`, a resilient base class): `Dog.speak` reads `Prov.Animal.speak(self: self) + 1` with the looked-up target not an argument (lab `layout swift-signature(0)`), `Dog.feed` reads `feed(self: self, arg1, arg0)` as the listing moves them, and the static form declines. Wrong render not reproduced; not yet checked by the integrator]
- s15-2 R: class method / required init through `type(of: self)` rendered with instance `self` as receiver (`self.kind()`, `self.__allocating_init(legs:)`); lab knows x20=self-isa-snapshot. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2026-12-07 on 8340de5c with a probe of my own (scratchpad `tp/`, -Onone, -O, -Osize): `type(of: self).kind()` reads `kind(self: self[0x0])` (the isa), and `type(of: self).init(legs:)` reads `__allocating_init(legs:)(self: ?, …)`, declined rather than instance self. Wrong render not reproduced] [rechecked 2027-01-01 at b75b2c0e by a read-only agent with probes of its own at -Onone, -O and -Osize (scratchpad `q1/old/s15`): `type(of: self).kind()` declines or reads `dispatch thunk of static Prov.Animal.kind(self: self[0x0])`, and `type(of: self).init(legs:)` reads `type(of: self).__allocating_init(legs:)(…)`; no instance receiver. Wrong render not reproduced; not yet checked by the integrator]
- s10-1 R: closure-parameter call lists untouched entry registers beyond the closure's arity (`recovered_args: [arg1, ?, arg1, arg2, …]`); thick-function formal unseeded. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2026-12-07 on 8340de5c with a probe of my own (scratchpad `tp/`, -Onone, -O, -Osize): `f(x)` for a closure parameter reads `indirect_call(?, recovered_args: [arg1, …])`, with no registers past its arity. Wrong render not reproduced] [rechecked 2027-01-01 at b75b2c0e by a read-only agent with probes of its own at -Onone, -O and -Osize (scratchpad `q1/old/s10`): no entry register past the closure's arity is listed. A previous call's result still in x0 is listed (`zv(a, f, g) { f(); g() }` at -O: `indirect_call(?, recovered_args: [/* unresolved call @ 0x94c */ ?, …])`), which I checked: true as NOTATION.md defines the list ("what the argument registers held, not a proven argument list"). Wrong render not reproduced]
- s12-2: a register spilled into a cast/witness slot is not rendered, so the slot reads as one value reused (`local_50` in corpus packs g_O G.describe reads as Int appended to itself). Agent's account: stack stores are kind `frame` and never shown, even when the slot's address is passed, so two stores between the uses are missing; it is not specific to casts. [reproduced by an agent 2026-12-04 at -O only, not yet checked by the integrator] [rechecked 2027-01-01 at b75b2c0e by a read-only agent with probes of its own at -Onone, -O and -Osize (scratchpad `q1/old/s12`): `label(_ x: any Sized & Titled)` at -O and -Osize prints both stores between the uses of the slot, and a function with stores it does not show says so in its header. Wrong render not reproduced; not yet checked by the integrator]
- s01-2: resilient foreign getter (`TaskPriority.rawValue.getter`) laid out positionally with x0 instead of self-by-address in x20; SDKMetadataAccessors not consulted. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2027-01-01 at b66e2c39 with a probe of my own (scratchpad `q1/r`, -Onone, -O, -Osize): `TaskPriority.rawValue` reads `getter(self: ?)`. Wrong render not reproduced]
- s08-1 R: no-payload enum values print as bare tags in args, select arms, stores, ordered compares (`useDir(2)` for .south of `enum Dir: Int {north=1,…}` reads as raw value). [partly: call arguments (e2d9ba6b), returned selects (28c48728) and stores to a field of self (2026-12-05, see fixed.md) fixed. Stores through a class argument fixed 2026-12-07 (see fixed.md). Open, reproduced 2026-12-05 in `libEnumStore.O.dylib`, the global rechecked 2026-12-07 at 0f778654 (`mem8[0x8430] = 2`): a store to a global (`mem8[0x8238] = 2` in `setGlobalSouth`). Equality and ordered compares of enum tags fixed 2026-12-07 (see fixed.md); an ordered compare listing more than four cases keeps its number (the enum agent's fix-b1 and fix-b2)] [rechecked 2027-01-01 at b66e2c39 (same probe): `useDir(R.Dir.south)`, a returned select and `arg0.d = (!arg1 ? R.Dir.west : R.Dir.east)` print cases at all three levels. The global store and the long ordered compare were not rechecked]
- s08-3: raw register redefined by an unrendered load named like the formal (`x0 <= 0xa` after `ldr x0,[x0,#0x10]`). [raw-register form reproduced by an agent 2026-12-04 at -O and -Osize (true at each test, but the load between them is not shown); the `arg0` form not reproduced; not yet checked by the integrator]
- s19-1 R: subscript setter rendered returning a value (`self.x = arg0; return self.x` in a Void setter); its printed type `(Int) -> Int` is split as its own signature (setter ABI is `(newValue, indices…) -> ()`); modify coroutines seed x0 as arg0 (it is the frame buffer). Also subscript getters seed self in x20 (s19-3). [partly: the setter no longer returns a value; one of the sweep's setters still does, and conditions read raw registers] [rechecked 2026-12-06 on 25b4adbd with a probe of my own (`Grid` and class `Box` subscript setters and modify accessors, -Onone, -O, -Osize, scratchpad `s19/sub.swift`): no setter returns a value and no operand is wrong; newValue is `arg0`, but the index registers are unseeded and read raw (`if (x1 != 0)` for `i != 0`), and the modify resume calls the setter with `?` operands. Wrong render not reproduced; the remainder is completeness] [rechecked 2027-01-01 at b66e2c39 (same probe): no setter returns a value. A wrong render was found and fixed: a call to a setter printed a leftover register as an extra argument (`setter(self: arg0, 7, arg1, arg2)`), fixed in b75b2c0e (fixed.md). Left, completeness: the index registers inside a setter body read raw, and the modify resume calls the setter with `?` operands]
- OSIZEASYNC R (s04-1, s03-1): the false "no suspension point" header is fixed (fixed.md, 2026-12-05). Left: at -Osize the await in an outlined body still prints as a plain call and its resumes read "parent not recovered", because AsyncFuncletIndex does not follow OUTLINED_FUNCTION bodies (task_alloc, context fill, tail call, ResumeParent br). [open, reproduced 2026-12-04 at e034006e; header half fixed 2026-12-05]
- async-absence-proof-reach: the absence proof declines true leaves. 46 -Onone leaves reload the context from a stack slot before the ResumeParent load, and 35 optimized or assembly leaves sit behind the context-alias and stack-address guards (AsyncCallEffects 7, AsyncInteriorReach 4, AsyncIsolation nonsending 21, AsyncLeafAwait 1, NonsendingPrefix throwing 2). They read "suspension points, if any, were not recovered". Needs a spill-reload proof and a narrower alias rule, each with its own tests. Source: the census in the OSIZEASYNC delivery. [open, counted 2026-12-05]
- TASKPRIO R (s01-2, s02-1, s05-1; generalised): every getter of an imported resilient struct (Date.timeIntervalSince1970, URL.path, UUID.uuidString, TaskPriority.rawValue) takes leftover x0 as its argument; self is by address in x20. Disassembler ~12930-12960 falls to positional. `TaskPriority.rawValue.getter(arg0)`: resilient foreign self is indirect in x20; x0 is leftover. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2026-12-07 on 8340de5c with a probe of my own (scratchpad `tp/`, -Onone, -O, -Osize): `Date.timeIntervalSince1970`, `URL.path`, `UUID.uuidString` and `TaskPriority.rawValue` getters all read `getter(self: ?)`, never x0; naming self (by address in x20) is the completeness remainder. Wrong render not reproduced] [rechecked 2027-01-01 at b66e2c39 (scratchpad `q1/r`, three levels): the four getters still read `getter(self: ?)`. Wrong render not reproduced]
- s07-2: merged closure bodies rendered as a call to an unrelated symbol or to the function's own name. The own-name form FIXED 2026-12-07 (see fixed.md); the `Box.v.setter` form is what the merged binary does and is not a defect. Closed.
- s20-1 R: a two-word String argument to a generic protocol-extension method shown as two arguments (`joined(separator:)(self: local_38, ?, ?)`); positional(4) counts both words. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed] [rechecked 2026-12-07 on 8340de5c with a probe of my own (scratchpad `tp/`, -Onone, -O, -Osize): `xs.joined(separator: sep)` reads `joined(separator:)(self: local_38, ?)` at -O and -Osize, one `?` for the String; at -Onone `joined(separator:)(?)` drops self (completeness). Wrong render not reproduced] [rechecked 2027-01-01 at b75b2c0e by a read-only agent with probes of its own at -Onone, -O and -Osize (scratchpad `q1/old/s20`): `xs.joined(separator: sep)` reads `joined(separator:)(self: local_38, ?)`, one slot. A String formal of an in-image protocol-extension method does print as two slots (`tag(self: ?, ?, ?)`), every slot `?` or true: presentation. Its existential form is wrong another way: see existential-extension-call-scratch-register under "Found in passing"]
- ARC-1 R (assigned ARC agent): pass-through callee body-reads(0). [open, reproduced in the 2026-12-03 sweep]
- ARC-2 R (assigned ARC agent): no-formals rule drops method receiver. [open, reproduced in the 2026-12-03 sweep]

### Missing output (completeness)

- JOIN3 R (s18-1, s18-2, s09-3; top root cause): a join of 3+ predecessors resolves x0 only for an equality switch (`resolveDiamondSelects`: diamonds need preds.count == 2; >=3 needs every arm `X == k`). -Onone if/else-if/else and guard chains render the whole body as `return ?` (s18 p11-Onone b1, conditions gone too: the structurer drops arms holding only hidden stack stores); -O short-circuit `if a>3 && b>5 {return 1}; return 2` and switch-on-String lose their constants. [open, reproduced in the 2026-12-03 sweep]
- s18-3: -Onone loop bodies whose locals live in stack slots render empty (`while (x8 != 0) { }`), no early exit. [open, reported by a sweep, not reproduced by the integrator]
- s09-3: per-path return constants dropped at a shared epilogue (switch on String; p4 cls returns 10/20/30). Tracer joins x0 to unknown; structurer doesn't push return into predecessors. [open, reported by a sweep, not reproduced by the integrator]
- s09-4: first literal segment of -O/-Osize interpolation stored by `stp x8, x9, [sp, #..]` not rendered; result `return ?`. [open, reported by a sweep, not reproduced by the integrator]
- RECVX20 (s13-3, s20-2): x20 receiver dropped whenever any call sits between the x20 write and the method call (selfValue cleared on every call, ValueTracking ~2802/3507; exceptions cover only class members and dispatch thunks). Every -Onone unspecialised stdlib method loses its receiver. [open, reproduced in the 2026-12-03 sweep]
- s20-3: by-value receiver after the formals dropped for Array/Dictionary/Set members (`Array.subscript.getter(arg1)` with x1=arg0; swift-leading prints formals only). [open, reported by a sweep, not reproduced by the integrator]
- s20-4: closed-range sums print empty loop bodies (no early exit); likely loopRegisterUpdates skips loops the induction pass names but emits nothing for. [open, reported by a sweep, not reproduced by the integrator]
- s13-3 (old): mutating call receiver lost when x20 was set before an intervening call (-Onone localBig `twice(3)`). [open, reported by a sweep, not reproduced by the integrator]
- RESUMEPARENT (s04-2, s03-3, s02-3; top async root cause): the context's ResumeParent slot (+8, seeded ValueTracking ~1538) is cleared by any unknown store or a call given a context pointer (swift_beginAccess on x22+0x10, swift_allocError payload store, swift_dynamicCast), so the async return becomes `indirect_jump(?)` and sibling exits `machine_return()`. Header words +0/+8 are never written after entry. [open, reproduced in the 2026-12-03 sweep]
- WRITEBACK (s04-3, s03-4): `applyWriteback` (~8139) has no async-context case: -Onone `str x9,[x8,#0x10]!` loses the parent; every -Onone try-await resume loses both exits. [open, reported by a sweep, not reproduced by the integrator]
- s16-2: whole-image run drops the return of a signatureless C function whose result an in-image caller reads (`_tri` "no statement recovered" while `_lone`, identical, renders its return); Disassembler ~16383 resultEvidence gate. [open, reported by a sweep; reproduced by the sprint #129 agent 2026-12-08 on e0b11b39: `_t3` renders "no statement recovered" whole-image and `return // x0 = (arg0 - (arg2 * arg1))` with `-f`. Its mechanism: `CalleeRegisterSummary.resultReads` adds x21 at a caller's `ret` that never wrote it, so `callerProvenResults` proves nothing while `resultEvidence` is true and disables `unprovenResultEligible` (~18257). A caller that writes x21 first renders the return. Repros in the agent's `agents/sprint129/` libplain2/3 and `librec_O2` rec_f/rec_big]
- OSIZEASYNC-hop (s05-2): -Osize hop through an outlined `mov x1,#0; mov x2,#0; b swift_task_switch` helper fails the hop proof. [open, reported by a sweep, not reproduced by the integrator]
- ASYNCSTORE (s01-4, also regression agent's sumStream): async frame stores other than the narrow update shape are dropped as spills (`for await v in g { s &+= v }`, `last = v`, csel max); `asyncFrameUpdate` ~10114. [open, reported by a sweep, not reproduced by the integrator]
- s08-4: `self = next` in a mutating enum method drops the getter call (`mem8[self] = w8`). [partly: unchanged]
- ARC-3..12: see plan2/arc report (inout reads, derived refs, Tf4n_g seeds [ARC agent], retain models [ARC agent], deinit self, Unmanaged, dupG witness spill, defer+throw exit). [open, reported by a sweep, not reproduced by the integrator]

### Declined, with a wide root cause

- s20-5: specialised generic stdlib calls print `(…)` with every type concrete (unproven-generic-layout). [open, reported by a sweep, not reproduced by the integrator]
- s20-6: reads through Array storage always `?` (`sanitizeValue` ~11294 maps loadedFrom/loadedThrough to unknown). [open, reported by a sweep, not reproduced by the integrator]
- s11-3/s15-6/s02-7: every protocol witness thunk (TW) entry `none`, self x20 unseeded. [open, reported by a sweep, not reproduced by the integrator]
- s11-4/s15-7: constrained-extension members unseeded (wtable, metadata, self). [open, reported by a sweep, not reproduced by the integrator]
- s11-5: bound generic struct params and Tg5 methods entry `none`; callers `unproven-generic-layout(0)` drop literals. [open, reported by a sweep, not reproduced by the integrator]
- s11-6: witness calls through base-protocol / associated-type tables unnamed. [open, reported by a sweep, not reproduced by the integrator]
- s11-7/s15-4: vtable calls on classes with generic ancestry unresolved; lab mislabels a generic-arg metadata slot as self-vtable-method (latent). [open, reported by a sweep, not reproduced by the integrator]
- s11-8: values from value-witness tables / metadata field offsets `return ?` though lab knows them. [open, reported by a sweep, not reproduced by the integrator]
- s07-5/s10-1: closure-typed formals unseeded. [open, reported by a sweep, not reproduced by the integrator]
- s07-6: closure-making functions `return ?`; context metadata bare address. [open, reported by a sweep, not reproduced by the integrator]
- s07-7: -Onone closure captures (x1, x2 after formals) unseeded; drops receiver. [open, reported by a sweep, not reproduced by the integrator; since 7a9e8bf5 (2027-01-01) the header names the registers such a closure reads at entry, the body still does not seed them]
- s06-2: any `[x20` in a body reclassifies a by-value method as x20-self (`swiftValueTypeSelfFields` ~10345 guard). [open, reported by a sweep, not reproduced by the integrator]
- s06-3/s13-7: load through a class reference held in a struct argument field not a field read. [open, reported by a sweep, not reproduced by the integrator]
- s16-4: store with extended register offset (`str w2, [x0, w1, sxtw #2]`) not rendered. [open, reported by a sweep, not reproduced by the integrator]
- s16-5/s14-6/s18-6: `?` replaces part of an exit lab proves (render path). [open, reported by a sweep, not reproduced by the integrator]
- s16-6: function-pointer argument call target `?` though lab has arg0. [open, reported by a sweep, not reproduced by the integrator]
- s16-7/s19-5: in-image data symbols not used to name memory; writable-global loads unrendered. [open, reported by a sweep; seen by the sprint #129 agent 2026-12-08 on e0b11b39: `mem64[0x4010] = arg0` for `_zsink`, `mem64[0x4000 + 0x8]` for static `_ssink`]
- s05-5: await of a same-image generic through its AFP record unresolved. [open, reported by a sweep, not reproduced by the integrator]
- s17-3: stored properties of NSObject-subclass Swift classes never named (`Wvd` field-offset globals not mapped; register-indexed load `[x19, x20]`). [open, reported by a sweep, not reproduced by the integrator]
- s17-5: ObjC constant literals (__objc_arrayobj/intobj/dictobj/doubleobj) as raw addresses [open, reported by a sweep, not reproduced by the integrator]. A returned `@YES` reads `return ?` (`_flReturnYes` in `libObjCLiteralBoolean.Os.dylib`) [open, seen 2026-12-05]. Boxed BOOL arguments are fixed, see fixed.md.
- s17-6: fmadd/fmsub not modelled. [open, reported by a sweep, not reproduced by the integrator]
- s04-5/s02-6: await through an async function pointer record (`ldp w9,w0,[x8]`) unresolved though the record is statically decodable. [open, reported by a sweep, not reproduced by the integrator]
- s02-5: nonsending callee args read from x0 though callee entry proves x2 (risk of WRONG). [open, reported by a sweep, not reproduced by the integrator]
- s19-4/5/6/7: setters never seed newValue; static accessors unseeded; writable-global loads never rendered even with no intervening write; read-only constant tables with variable index. [open, reported by a sweep, not reproduced by the integrator]
- s05/s02-4: `isolated` actor parameter unseeds the entry. [open, reported by a sweep, not reproduced by the integrator]
- ENTRY family (largest): formals unseeded for String (s09-6), Optional (s10-3, s18-5), enums incl. indirect and Optional<enum> (s08-5), SIMD (s14-2), Int128 (s14-3), Concurrency types Task/Duration/continuations (s01-5), composition existentials and metatypes (s12-3, s15-4), throwing/async methods of final classes (s10-2: `selfTypeComponents`/`stripSignature` fails on `… throws` heads), witness thunks' self (s15-6), protocol-extension Self/wtable (s15-7). One unseeded formal kills every later one. [open, reported by a sweep, not reproduced by the integrator]
- RESULTS family: multi-register results never rendered (structs s13-5, HFA s14-4, payload enums s08-6, Optional s10-3, struct init in registers s15-8, Task s01-6). [open, reproduced in the 2026-12-03 sweep]
- s15-5: library-evolution vtable calls on a formal receiver unresolved; dispatch thunks `indirect_jump(?)`. [open, reported by a sweep, not reproduced by the integrator]
- s15-4: inherited vtable slots unresolved on subclass receivers. [open, reported by a sweep, not reproduced by the integrator]
- s12-4/s10-5: same-module type metadata printed as raw address (`0x4100` is `type metadata for P8.Col`). [open, reported by a sweep, not reproduced by the integrator]
- s12-5: cast output slot not carried (`as?` value lost). [open, reported by a sweep, not reproduced by the integrator]
- s14-5/s15-3: text-path conditions print raw registers where lab has the formal (`if (x1 == 0) { trap() }`). [open, reported by a sweep, not reproduced by the integrator]
- s13-5: multi-register struct results never rendered or projected (`makePt` return ?, caller `let r0 = makeTri(..)` then `(? + (? << 3))`). [open, reported by a sweep, not reproduced by the integrator]
- s13-6: struct arguments at call sites `?` even when forwarded untouched (`takePtInt(?, 5)`). [open, reported by a sweep, not reproduced by the integrator]
- s13-7: fields of large by-value struct params passed by address declined. [open, reported by a sweep, not reproduced by the integrator]
- s13-8: packed small-int structs (I2{Int32,Int32} in one register) declined. [open, reported by a sweep, not reproduced by the integrator]

### Needs a decision, not a fix

- leftover-call-result-at-return (from the wrong-scored rows of scores/2026-12-13: `alloca_after` in ten builds of the frames corpus; reproduced 2026-12-14 at de549e0b): `long alloca_after(long k) { …; sink(p, k); return use(k); }` renders `use(arg0)` then a bare `return`, scored WRONG because the truth returns `use(k)`. The machine code cannot say: `long f(long k) { char b[32]; sink(b, k); return use(k); }` and its `void` twin compile to the same instructions (checked with clang -O2 -fstack-protector-all, both render the same). The enrichment declines on purpose (`isLeftoverResult`: every function ending in a call leaves the call's result in x0). A bare `return` reads as void, which is a guess too. The options: keep it; or, where the callee is proven to return a value (an in-image callee whose own returns write x0, or a signature), print `return // x0 = r0`, which is true of x0 either way and is the form already used for a result no signature describes. The second changes every such function's last line. [decided 2026-12-14: the owner said to go ahead, taken as the second option, `return // x0 = r0` where the callee is proven to return a value; lab shows `exit x0=r@0x7b0`, so the value is there] [2026-12-14, b982c497: done for a callee whose printed Swift signature returns a word in x0, which is every `@_cdecl` entry that wraps such a function (557 returns on the fixtures). `alloca_after` does not change and stays scored WRONG: its `use` is an imported C symbol and nothing proves it returns a value. The other proof, an in-image callee whose callers read x0 (`callerProvenResults`), fired on no fixture and on neither of two reductions (a caller that returns right after the call also reads x21, which that analysis counts as a possible error), and was not kept. Open for: imported and unproven callees, by decision.]
- s17-side: a C function without a signature numbers argN by integer register (skipping a double), Swift by formal position; `[NSString stringWithFormat:@"%f %d %@", ?, arg0, arg1]` where arg0 is the second source parameter. [open, reported by a sweep, not reproduced by the integrator]
- s13-1: an unproved stored value renders as the storing register (`mem64[arg0 + 0x10] = x8` twice for two values, Disassembler.swift ~16735 `register ?? "?"`, deliberate). Reads as equal values; `?` would be safer. [open, reported by a sweep; seen by the sprint #129 agent 2026-12-08 on e0b11b39: an unbound `rec_pp(…)` result stored as `mem64[0x4000] = x0`] [2026-12-14: taken for floating-point and vector registers only, 33055ee5, because `d0` is also the only name an incoming argument has; general registers unchanged]
- s18-4: switch lowered to a lookup table in __TEXT,__const (`ldr x0, [x8, x0, lsl #3]`) renders `return ?`; values provable. [open, reported by a sweep, not reproduced by the integrator]
- s18-5: Optional<Int> formals unseeded. [open, reported by a sweep, not reproduced by the integrator]
- s18-6: render depth cap drops a subexpression lab has (`? >>ˢ 56`). [open, reported by a sweep, not reproduced by the integrator]
- s09-6: String formals never seeded (could be argumentField 0/8). [open, reported by a sweep, not reproduced by the integrator]
- s09-7: Character missing from twoWordStringTypes (~9547). [open, reported by a sweep, not reproduced by the integrator]
- s09-8: small-string literals raw in stores/untyped positions; StaticString printed as address, length and flags dropped. [open, reported by a sweep, not reproduced by the integrator]

## Found in passing

- **swift-source-sweep-2027-01-01** (soundness and completeness; 2027-01-01 at 815cc8dd): thirty read-only reviewers compared the tool with the Swift compiler source, one area each, with probes of their own. Their merged register is [research/swift-source-sweep-2027-01-01/REGISTER.md](research/swift-source-sweep-2027-01-01/REGISTER.md): 276 rows, 87 of them soundness (70 said to be reproduced), 154 completeness, 193 not tracked anywhere before. They are reviewers' reports, leads until checked: only three of the thirty wrote a full report, and the probes are in a scratchpad, not in the tree. Checked by the integrator so far: row 1 holds. `tupAny(_ n: Int, _ p: any P) -> (Int, any P)` at -O reads `outlined init with copy of P1.P(?, arg0, …)`; the listing is `mov x1, x0; mov x0, x2; bl`, so the destination is the result buffer that arrives in x0 ahead of the formals and the source is `p`: `arg0`, which the signature says is the Int, names the buffer. A second pass of 33 skeptical verifiers re-ran the 71 reproduced soundness rows on the build of 97d92acb, each told to refute ([VERDICTS.md](research/swift-source-sweep-2027-01-01/VERDICTS.md), with the render and the listing lines for every row; probe sources beside it): 50 confirmed wrong, 12 confirmed as an argument or receiver silently absent (decision 6), 6 decline only (rows 9, 47, 48, 53, 56, 67), 3 true as NOTATION.md defines the form (rows 18, 70, 71). The 62 confirmed rows are open soundness defects for gate Q1 until each is fixed or shown not to hold; each gets its own entry and fixture when it is taken up, in the register's order, and this entry stands for the ones not yet taken. The 16 soundness rows that were code-read or inferred, and the 154 completeness rows, have had no second pass. Status: open. Fixed so far, as of 419ccb73 (2027-01-02; fixed.md): rows 1 to 4 by 22e8fed8 and 823048b5, row 69 by 66521ae1, row 62 by 99ccaffc, row 63 by b2f2361a, row 64 by b749ae68, row 65 by 1ee63f4c, row 16 by 432b92f9 and 1b5c0a6b, row 42 by 5a261cb9, row 39 by f8edb9df, 74e1e5fa and 75b7acdc, row 40 by 1addab9f, row 58 by 2181065a, row 60 by 3249aff9, row 17 by c94fb0a0, row 35 by 1960f7e9, row 14 by 2f0f51b3, row 59 by 7c62d700, row 29 by 65434b22 and row 33 by 419ccb73. That is 21 of the 62 confirmed rows (1, 2, 3, 4, 14, 16, 17, 29, 33, 35, 39, 40, 42, 58, 59, 60, 62, 63, 64, 65 and 69), so 41 confirmed rows remain. 72e962de also changed how raw identifiers are read in a printed name; row 59 still reproduced after it and is fixed by 7c62d700. Row 1 leaves a remainder, witness-shape-call-result-buffers below; rows 39, 40 and 42 leave the six entries after it; rows 17 and 35 and 72e962de leave the five entries after those; rows 14, 59, 29 and 33 leave the four entries after those.
- **witness-shape-call-result-buffers** (soundness; the remainder of row 1 of the Swift source sweep, from the messages of 22e8fed8 and 823048b5 and the in-flight entry leading-result-buffers; filed 2027-01-01 at 1b5c0a6b): 22e8fed8 says under "Not fixed here": "a witness call named by its shape still prints the buffers as formals (to be filed)". 823048b5 declines the arguments only of "a call or branch whose callee's layout name satisfies mayTakeUncountedResultBuffers", and says nothing of the witness call. The in-flight entry carried it as "a witness call named by shape still prints the buffers as formals". Neither message names a fixture, a function or a render for it. Status: open, not yet reproduced by the integrator at HEAD (1b5c0a6b); no commit cites it as fixed.
- **stripped-override-accessor-owner-unread** (completeness; left by 5a261cb9, row 42 of the Swift source sweep; filed 2027-01-01 at 1addab9f): in a stripped image an override accessor of a nested class now declines its self type, so libNestedOverride's stripped `Shell.Inner` getters read `return // x0 = ?`. The unstripped build reads `return (self.more + (self.mine + (self.mine << 1)))`. The commit says: "Reading the owner off the label, which would give `self.mine`, is a later recovery." The label is `NestedOverride.Shell.Inner.getter`, and its owner would name `self.mine` and `self.more`. Status: open, completeness; the render is the one 5a261cb9 records, not started.
- **names-off-field-types-unkeyed** (completeness; left by 75b7acdc, row 39 of the Swift source sweep; filed 2027-01-01 at 1addab9f): with reflection names off (`-Xfrontend -disable-reflection-names`) no symbolic-typed field has a type, because the table from field name to printed type no longer takes a record with an empty name. libNoNames `layout` prints `+0x0 4B : ?`, `+0x8 8B : Sd`, `+0x10 4B : ?` for `P`, and `P.sum` reads `return ?` at all three levels; before 75b7acdc the -O and -Osize render was the true `return ((self[0x8] + Double((((self[0x0] & 0xffffffff) << 32) >>ˢ 32))) + Double((((self[0x10] & 0xffffffff) << 32) >>ˢ 32)))`. The commit says keying the table by record index or offset instead of by name would keep it, and touches every reader. Status: open, completeness; the render is the one 75b7acdc records, not started.
- **value-struct-fallback-self-seed-unproven** (soundness, latent: nothing false renders; seen after 75b7acdc, from the integration report; filed 2027-01-01 at 1addab9f): `swiftdc lab libNoNames.O.dylib -f NoNames.P.sum` reads `entry swift-instance self: P seeds: x20=self` while the function takes self in x0, x1 and d0 (`scvtf d1, w0`); before 75b7acdc lab read `swift-value-instance … seeds: x0=self[0] x1=self[16] v0=self[8]`. The render is `return ?`, so the seed reaches no line. Same family as row 61 of the sweep. Status: open, soundness, latent; seen at 75b7acdc, not started.
- **payload-word-counts-keyed-by-case-name** (soundness, latent; noted with f8edb9df, from its message and the integration report; filed 2027-01-01 at 1addab9f): `payloadWordCounts` in PayloadEnumCaseIndex.swift is keyed by case name, the shape 75b7acdc fixed for field types. f8edb9df says: "its payload word counts are keyed by case name, so with every name empty the payload cases also shared the last record's count". Since f8edb9df `resolve` returns nil for an enum with any empty case name, so the shared count is unreachable for empty names. No fixture, function or render shows a wrong count. Status: open, soundness, latent; not reproduced, a code read.
- **span-store-form-undocumented** (documentation; noted with 1addab9f, from the integration report; filed 2027-01-01 at 1addab9f): the form `self.{a, b} = 1`, a store that spans several fields printed with its number, has no NOTATION.md entry. libSpanCase `Two.setBoth()` renders it at -O and -Osize and `setPair()` renders `self.{a, b} = 258`. Status: open, documentation; not started.
- **layout-unnamed-field-blank** (diagnostics; noted with 75b7acdc, from the integration report; filed 2027-01-01 at 1addab9f): `layout` prints an unnamed field as `+0x10   1B  : ?` with a blank before the colon, and its JSON has `"name": ""`. Seen on libNoNames `Box`. Nothing says the name is absent and not empty. Status: open, diagnostics; not started.
- **executor-result-second-word-untracked** (completeness; left by c94fb0a0, row 17 of the Swift source sweep, from its message; filed 2027-01-01 at 72e962de): twelve oracle executables render `swift_job_run(r0, swift_task_getMainExecutor(), ?)`. The `?` is the second word of the executor the call before returned, and the listing carries it: in async-fp-control `c08: bl swift_task_getMainExecutor`, `c0c: mov x2, x0`, `c10: mov x3, x1`, `c14: mov x0, x19`, `c18: mov x1, x2`, `c1c: mov x2, x3`, `c20: bl swift_job_run`. The commit says: "a two-word result's second word is not tracked". Nothing false. Status: open, completeness; reported by an integration agent, the render is the one c94fb0a0 records, not yet reproduced by the integrator, not started.
- **will-throw-operand-lost-after-alloc-error** (completeness; left by 1960f7e9, row 35 of the Swift source sweep, from the integration report; filed 2027-01-01 at 72e962de): in libF3Errors.O the hook's x21 is the `swift_allocError` result from three instructions earlier (`3230: mov x19, x0`, `3238: mov x21, x19`, `323c: bl`) and the line still reads `swift_willThrow(?)`. 1960f7e9's message lists the site among those where "the tracer holds no value" for x21; it does not name the allocation. Nothing false. Status: open, completeness; reported by an integration agent, not yet reproduced by the integrator, not started.
- **rethrow-osize-return-unresolved** (completeness; seen with 1960f7e9, from the integration report; filed 2027-01-01 at 72e962de): libThrowSites `Vault.rethrowKept(_:)` at -Osize renders the throw and then only `machine_return() /* unresolved … */`; the `n + 29` return is not shown. The exit is declared unresolved, not false. 1960f7e9's message quotes the comment in full only for -Onone (`machine_return() /* unresolved Swift success/error exit */`) and does not show the -Osize lines. Status: open, completeness; reported by an integration agent, not yet reproduced by the integrator, not started.
- **raw-type-name-setter-raw-store** (completeness; seen with 72e962de, from its message; filed 2027-01-01 at 72e962de): a type whose own name is a raw identifier (a scratch build of ``struct `a.b(c` ``) has its calls name their callee, and renders its stored-property setter as `mem64[x20] = x0` where an ordinary type's, libLabelRaw's `R`, renders `self.s = …`. The commit says: "the field lookup does not find the type". Nothing false; no fixture. Status: open, completeness; reported by an integration agent from a scratch build, not yet reproduced by the integrator, not started.
- **error-edge-plan-items-unchecked** (soundness leads, not rechecked; from the plan of the g07 proposal, the error-edge group 1960f7e9 came from; filed 2027-01-01 at 72e962de): four shapes the plan lists and no commit covers: a getter's throw through an outlined tail at -Osize, an always-throwing getter returning a retain's result, a relayed getter error, and an untyped callee's result name on the error edge. No fixture, function or render is recorded for any of them; libThrowSites has four shapes around a throw and 1960f7e9 reads only `rethrowKept`. Status: open, soundness leads; reported by an integration agent, not reproduced by the integrator, not rechecked at 72e962de.
- **operator-name-non-ascii-first-character** (soundness lead, not built; left by 2f0f51b3, row 14 of the Swift source sweep, from its message; filed 2027-01-02 at 7b66e679): 2f0f51b3 starts an operator's name at any ASCII operator character straight after a qualifier's dot. The commit says: "an operator whose first character is outside ASCII and that has an angle after it (`≈>`) still nests". If it does, such an operator is expected to read as the operators with an inner angle did before the fix: no signature, so parameters numbered by register. No fixture, function or render is recorded. Status: open, soundness lead; reported by an integration agent, not built, not yet reproduced by the integrator, not started.
- **raw-identifier-context-stays-positional** (completeness; left by 7c62d700, row 59 of the Swift source sweep, from its message; filed 2027-01-02 at 7b66e679): a raw identifier as a type or module name in a callee's context (``M.`a type`.f``) still fails the spelling test of `swiftCallArgumentLayout` and the call stays positional. The test `onlyTheMemberMayBeRaw` pins it as declined. No fixture or render is recorded for such a call. Status: open, completeness; reported by an integration agent, not yet reproduced by the integrator, not started.
- **local-type-member-no-context** (diagnostics and completeness; left by 65434b22, row 29 of the Swift source sweep, from its message and the integration report; filed 2027-01-02 at 7b66e679): a local type's member prints as bare `init(q:)` with no context, so two local types' initializers read alike, and a static or generic member of a local type is not bounded, because its head is not one plain identifier. From the integration report, not in the commit message: on libLocalMember.Onone the local type's own members render `return ?` for `init(q:)`, `lm` and `q.getter`, and `mem64[x20] = x0` for `q.setter`. Nothing false. Status: open, diagnostics and completeness; reported by an integration agent, not yet reproduced by the integrator, not started.
- **will-throw-bound-mirror-conditions-untested** (tests; left by 419ccb73, row 33 of the Swift source sweep, from its message; filed 2027-01-02 at 7b66e679): the count that binds a call result given to `swift_willThrow` and thrown repeats the test of the render site, and two of its conditions have no fixture that tells them apart. The commit says: "The `willThrowErrors.contains` and `thrownType == nil` conditions are not mutated: they mirror the render site, and no fixture has an exit they alone exclude." A mutation of either is expected to survive. Status: open, tests; reported by an integration agent, not yet reproduced by the integrator, not started.
- **extension-self-after-formal-unlabeled** (correctness, presentation; found 2027-01-01 at d75e17b7 rechecking receiver-other-imports): a call to a method an extension adds to `Int` prints the receiver after the formal with no `self:` label: `a.plus(b)` reads `(extension in M):Swift.Int.plus(arg1, arg0)`. Both values are true and in register order (the formal in x0, self in x1); what is missing is the label that tells a reader the last one is the receiver. Seen in a probe of my own at all three levels; no fixture yet. Status: open, reproduced at d75e17b7, not started.
- **q10-two-runs-over-60s** (robustness; found 2027-01-01 in the Q10 campaign on the release build of f8262c96): container chunk libReconstruction seed 3024 ended `rc=1` with `crashes=0 timeouts=2` in 70,000 runs. The other 19 container chunks, four of them on the same file, have none. The harness counted the two runs and did not name them, so the mutant and the command are not yet known (the harness names them since 5b9600b8, which the running campaign's build predates). The host was loaded while the chunk ran (a suite, a blast radius and a 54-minute `xrefs` beside four fuzz workers), so a slow run pushed over the limit is as possible as a hang. Being found: the same 5,000 mutants regenerated from the seed with a 10 s limit, each slow one saved. The campaign cannot pass with this chunk as it is. Found 2027-01-01: mutant 2930 of the seed, with four bytes changed, and only one of them matters: byte 171 clears S_ATTR_PURE_INSTRUCTIONS on `__TEXT,__text`. `llvm-objdump -d --macho` then reads every symbol of the section as data and disassembles from each symbol to the end of the section: 2,507,538 lines and 97 MB for this 170 KB file, against 8,873 lines for the seed. swiftdc reads all of it and keeps one line per address, so the output is the seed's, but `disasm`, `disasm --cfg`, `disasm --json` and `analyze` each take 114G instructions and 1,248 MB (the seed: 5.5G), 22 s alone on the loaded host; `--pseudo` and `--structured` do not use llvm-objdump and take 0.5 s. The cost grows with functions times instructions, so a large image with the bit clear has no bound: a robustness defect, not load. Status: fixed in 815cc8dd (fixed.md); such an image is listed in process and llvm-objdump is not run on it (5.1G instructions, 22 MB). The campaign restarts from zero on the pushed build.
- **listing-names-symbol-by-address-with-second-code-section** (completeness; found 2027-01-01 at b75b2c0e while fixing objdump-repeats-unpure-text): the unfiltered listing and JSON of `libCodeSections.dylib` name the exported functions `_keep`, `_drive` and `_mix` `sub_378`, `sub_390` and `sub_3b0` ("unnamed function", JSON `source: address`), although llvm-objdump prints `_keep:` and the symbol table has them; the in-process decoder (`-f`, and the unpure copy `libRealtimeNotPure.dylib`) names all three. Also seen: on the unfiltered path an Objective-C method with a symbol reads `[recovered from Objective-C metadata]` with JSON `source: objc-metadata`, `symbol: sub_7d0` (libObjCAggregateArgs), where the in-process path gives the symbol. Mechanism not read yet; the image has `--section` arguments, so the label parse after them is the first place to look. Status: open, reproduced on the debug build of the working tree. Surveyed 2027-01-01 at b75b2c0e by a read-only agent over 1,423 fixture images and 77,211 functions (scratchpad `prep/names/`; its counts, not yet re-run by the integrator). Two causes. (A) `parseObjdump` takes a label only after a line ending in `) section`, and with `--section` arguments llvm-objdump prints no such line before `__text`: 6 functions in 2 fixtures. (B) `parseLabel` rejects a label with a space or `(`: 38 functions with a symbol read `sub_…` with source `address` in 13 fixtures (direct and late Objective-C IMPs, block invokes, assembler names; listing-names-block-invoke-sub below is one), and 14,686 Objective-C methods in 109 files have the right display name with JSON `symbol: sub_…` and `source: objc-metadata`. A filtered run names all of them from the symbol table. Plan: the unfiltered path takes its labels from the symbol table as the in-process path does; it changes `source` and `symbol` in the versioned JSON, so it lands before 1.0.
- **xrefs-no-memory-budget** (memory; found 2027-01-01 at d75e17b7 measuring Q14): `xrefs --unreferenced` has no refusal over the memory budget. It peaked at 1,172 MB on the 170 MB `lib_InternalSwiftScan.dylib` (27.5 million instructions) and 209 MB on libSwiftSyntax, about 41 bytes an instruction, so the default 4,096 MB is passed near 99 million instructions (395 MB of code). No image that large is in any corpus here. Status: open, measured, not started.
- **osize-async-chain-ends-at-outlined-await** (completeness; found 2026-12-31 at 6b883577 while fixing async-context-constant-store-hidden): at -Osize an await that goes through an outlined fragment ends the recovered funclet chain. In corpus act1 -Osize `sumStream`, funclets `TY2_` (0x1b30) and `TY3_` print "its parent async function was not recovered" and stand as orphans; the update of the running total in `TY2_` (`mem64[x22 + 0x40] = x8`, level `address`) is shown but not placed in the function. Fixture: `Fixtures/Sample/libAsyncSum.size.dylib`, `sumStream`. 763092f6 no longer depends on the chain to show the initial value. Status: open, reproduced at 763092f6, not started.
- **frame-constant-under-wide-store-shown** (soundness, narrow; found 2026-12-31 by reading 763092f6): `asyncFrameStoreIsOverwritten` recognises only a second 64-bit `str` to the same slot. A zero replaced by a hidden `stp` or by a store through a copy of x22 (`add x8, x22, #0x18; str x0, [x8]`) would still print as the slot's value. Not seen in any fixture or corpus render; no reproduction. Status: open, not reproduced.
- **protocol-extension-receiver-absent** (soundness under decision 6; what existential-extension-call-scratch-register left after 97d92acb, and lead 2 of the agent run, checked by the integrator 2027-01-01 at 815cc8dd): a call to a protocol extension's instance member can show no receiver. `useTagConcrete(_ t: T1, _ s: String, _ n: Int) { t.tag2(s, n) }` at -Onone (scratchpad `q1/old/s20`) reads `(extension in P):P.Tagger.tag2(?, ?, arg2, type metadata for P.T1, 0x4000)`: the listing sets x20 to the address of a copy of `t` (`add x20, sp, #8`), and the five listed values are the String, `n`, Self's metadata and the witness table, all true, with no `self:` and no `…`. At -O and -Osize `libExtCeiling` `useTagAny` reads `Tagger.tag(?, ?, ?, ?, …)` since 97d92acb: the `…` covers the receiver there, which is not proven because `tag` passes x20 on to a witness call without reading it. A protocol extension's instance member always takes `self` by address in x20 (its mangled name has the protocol and the extension marker); nothing in the layout uses that yet. Status: open, reproduced; no fixture for the -Onone form yet.
- **receiver-absent-no-marker-leads** (from an agent run, 2027-01-01 at b75b2c0e). (1) Checked by the integrator at 815cc8dd, true: `witnessTwice<T: Src>(_ t: T) { t.next() &+ T.base() }` reads `Q.Src requirement 1 (method, static) witness for A()`; the listing passes the metatype in x20 and the metadata and witness table in x0 and x1, which are hidden plumbing, and the callee's name carries the type (`witness for A`). (2) Confirmed: now protocol-extension-receiver-absent above. (3) Not yet checked: `useTag2` at -Osize reads `tag2(self: ?, OUTLINED_FUNCTION_2(arg0, ?, ?, arg2), …)`, the outlined call losing its fifth register with no `…` (`q1/old/s20`). Status: one lead left to check.
- **listing-names-block-invoke-sub** (diagnostics, views disagree; found 2026-12-30 at 47708f49 while writing a test): the plain listing, JSON and the whole-file array API name an ObjC block's invoke function `sub_920` (and print `block(sub_920)` at its use), where `--structured` and `--pseudo` name it by its local symbol, `___21-[WLSProbe weakPoker]_block_invoke`. `nm` has `0000000000000920 t ___21-[WLSProbe weakPoker]_block_invoke` and objdump labels it. Reproduce: `swiftdc disasm Fixtures/Sample/libWeakLoadStore.O0.dylib | grep sub_920` against the same command with `--structured`. Cause not looked for. Status: open, reproduced.

- **outlined-read-slot-store-unread** (completeness; third scoring pass 2026-12-30 at 47708f49, strings s5 -Osize): the store of an interpolated Int into the slot `description.getter` reads is neither printed nor counted (`only` `74c str x0, [sp, #0x8]`, `two` 0x6cc and 0x708, `merged escaped` 0x7d4, `longLead` 0x864). `swiftdc audit` classes each as `frame unread`, yet the slot is read through `add x20, sp, #0x8` set inside `OUTLINED_FUNCTION_0` / `OUTLINED_FUNCTION_3`. At -O the same store prints as `mem64[local_58] = arg0`. Reported by the scorer, not reproduced by the integrator. Status: open.
- **two-word-value-second-store-hidden** (completeness; third scoring pass 2026-12-30 at 47708f49, -Onone): a two-word value written to a passed slot by two `str` prints only its first word; the second is not printed, and not counted when the function reloads it (actors act2 -Onone `_createEmpty` `40a4 str x8, [sp, #0x28]` beside the printed `mem64[local_30] = 0`; strings s2 -Onone `switchOn` 0xe00, s5 -Onone `two` 0x6a0). Where it is not reloaded it is counted. The word above a passed address is the above-passed-address class (see receiver-words-above-address-counted). Reported by the scorer, not reproduced by the integrator. Status: open.

- **receiver-words-above-address-counted** (completeness; found 2026-12-30 with 47708f49): a receiver passed by a frame address has its later words stored above that address (`stp` at the address, `str` at +0x10 and up). 47708f49 counts them as unexplained where they were hidden as never read; they are not printed. The audit baseline rose 4,519 to 5,123, the largest rises libWitnessStack (1 to 86), libClassFulfill (3 to 62), libSignedSelfLoad.Onone (0 to 52). Printing a store above a passed address needs the callee's read extent, which is the open above-passed-address class in audit-findings-triage-2026-12-14. Also from the same commit: the four Go images restructure 72 lines where a block that now prints a store is no longer empty (Go is not a target; not read line by line). Status: open, checked 2026-12-30 at 47708f49.

- **upstream-machokit-aligned-loads** (robustness; found 2026-12-29 while returning MachOKit to upstream 0.57.100): upstream keeps aligned `load(as:)` in `FileHandle+.swift` (four reads from the start of a fresh buffer), `ThreadCommand.swift` (the flavor and count after a thread command) and MachOObjCSection's ivar offset read. Our fork made them unaligned. Not reproduced as a trap: an optimized ThreadSanitizer build ran 48 runs clean (44845d77). A thread command at an odd offset in a malformed image is the one place a debug build could trap, and nothing in swiftdc reads a thread command's flavor. Checked, not fixed; send upstream.
- **machokitextensions-fork-tests-not-in-gate** (validation; found 2026-12-29): the first draft of the fork's zero-fill commit trapped on a segment address past `Int.max`, and only the fork's own `swift test` showed it. swiftdc's suite and the fuzz streams did not. Nothing runs a fork's tests when its pin moves. Not started.

- **undecoded-word-not-said-in-views** (completeness; remainder of undecoded-word-carries-values, 2026-12-29): the decoder now keeps a word it cannot read when code runs into it, the listing shows it as `.long 0x…` and the tracer claims nothing across it. The two pseudocode views print nothing for it: `mov x0, #7; .long 0xffffffff; ret` reads `// no statement recovered from 3 instructions`, which does not say that one of the three was not read. Proposed: a header line naming how many words of the function were not decoded. Not started.

- **undecoded-word-at-jump-target** (soundness, latent; remainder of undecoded-word-carries-values, 2026-12-29): a word the decoder cannot read that sits after a return, a jump or a trap is still dropped, because that is where `__text` keeps literal pools, padding and jump tables. If a branch lands on such a word, the code after it is analysed as if the word were not there. No fixture, swift-syntax library or system image checked has one; it needs a hand-built body. Not started.

- **tenter-texit-fall-through** (soundness; found 2026-12-28 on Capstone 6.0.102): `tenter #imm` and `texit` decode with no control-flow group and are treated as sequential. `texit` is encoded beside `eret` and probably does not fall through. Neither occurs in this host's dyld or libobjc or in any fixture, and nothing models what they do. Not started: needs Arm's description of the two, not a guess.


- **fresh-frame-through-outlined-call** (completeness; remainder of fresh-allocation-store-forgets-self-fields, 2026-12-15): libF6Classes.Osize `Owner.back.modify` still renders `swift_unownedRetainStrong(?)` for `(self.back)`. Its `swift_coroFrameAlloc` result goes through `OUTLINED_FUNCTION_36`, so the store's base is not the call's result to the tracer. Not started.

- **select-of-results-names-them-after-their-branch** (presentation; seen 2026-12-15 in the blast radius of the store-base binding): a store after a join whose value or base is a select of bound results prints each result's name outside the branch that bound it: libF6Classes.O `makeShape`, `mem64[&result] = (((arg0 & 3) == 0) ? r0 : (((arg0 & 3) == 1) ? r1 : r2))` after an if/else that binds one of them per arm. True to the code and the fixtures had 35 such lines before; 12 more now. A phi name bound at the join would read better. Not started.

- **store-base-unproven-callee** (completeness; remainder of store-base-unbound-call-result, 2026-12-15): a store through the result of a callee nothing proves returns a pointer keeps the register or `?`: `complete_frame_return_self()` then `mem64[x0] = 99` (libCallerFrameAlias), `objc_allocWithZone`, `__swift_project_boxed_opaque_existential`, `swift_task_alloc` (hidden header stores), and a base that is a join of two results. 379 `mem[? …]` bases remain on the fixtures from all causes. Not started.

- **value-witness-call-metadata-hidden** (completeness; remainder of runtime-call-trailing-metadata-hidden, 2026-12-16): a value witness is a C function too, and its last formal is the type's metadata: `assignWithTake value witness for CompilerSwiftOperators.Operator(arg1, arg0, 0x18878)` reads `…(arg1, arg0)` now that the address has a name. The witness's own name carries the type, so little is lost. Also seen while testing: `asOptionalOf<A>` in libGenericMetatypeCast.O renders its `swift_dynamicCastMetatype(…)` as a bare call though the function returns its result. Not started.
- **metadata-address-not-named-stripped** (completeness; remainder of metadata-address-not-named, 2026-12-16): a stripped image has no `…N` symbol, so its accessors still print the raw address (libLocalTypesNamed.stripped). The accessor's own recovered name proves what the address it returns is. Local types of an unstripped image also stay raw where their metadata symbol is absent (`FreeLocal #1 in LocalTypes.freeMake()`, `return // x0 = 0x4190`). Not started.

- **tail-call-return-field-result** (completeness; remainder of tail-call-return-struct-result, 2026-12-16): a function returning a one-field struct that ends in a branch to a callee returning the field's type still renders the bare call. Seen 2026-12-14 on the packs corpus (g.swift at -O): `Store.init() -> Store` is `b variable initialization expression of Store.d : Dictionary<String, Any>`. The callee's value is the struct's field, not the struct, so the render needs the field named, as `make(arg0).d` does for a call. Not reproduced on a fixture. Not started.

- `_c_entry` (globals corpus, -Onone, 2 wrong-scored rows): a `@_cdecl` thunk `b SG.cEntry` renders `SG.cEntry(?)` with no return. The caller is a C symbol with no signature, so this is leftover-call-result-at-return (a decision, above), not the item before. [checked 2026-12-14 at f0bfbf8a]
- `makeShape(Int) -> some` (packs g, library evolution, 1 row): `b Sq.init(s:)` with the result written through x8. The bare call is what the code does; a `return` would need the indirect result modelled. [checked 2026-12-14 at f0bfbf8a, not started]


- **vector-store-value-unproven** (completeness; found 2026-12-14 in the blast radius of 33055ee5, classified the same day by what last wrote the register at each of the 1,862 changed fixture stores): a store of a vector register whose value the tracer does not hold prints `= ?`. 1,603 (86%) follow a load of that register (`ldp` 900, `ldr` 555, `ldur` 148): a copy, `ldp q0, q1, [x1]; stp q0, q1, [x0]`. 133 follow vector arithmetic or a lane move (`mov.d` 75, `add.2d` 45, `dup` 8, `fmov` 6), 95 scalar float code (`ldr d` 50, `fadd` 24, `fdiv` 21), 16 a call. Only 2 follow `movi`: zeroing is modelled already and prints 0, so 33055ee5's commit message is wrong to name zeroing among them. A copy cannot be spelled `mem128[arg0] = mem128[arg1]` at the store in general: the usual shape loads both halves and then stores both, and the second statement would read the source after the first store, which may overlap it. It needs the load bound to a name or a memory version, architecture plan phase 4. Not started.

- **audit-findings-triage-2026-12-14** (source: `Tools/audit-baseline.py` at e7d466a4, `docs/audit/fixtures.tsv`; architecture plan step 1.4, first pass): the 6,471 unexplained stores in 373 of 1,266 fixture dylibs sit in 1,802 functions. By what the store writes (llvm-objdump of each finding's address): 3,402 a 64-bit register into the frame above an address a call is given (`stur` 1,649, `str` 1,349, `stp` 404), 1,683 a zero (`-Onone` initialisation of a buffer that is then passed), 343 a byte or word (`sturb`/`strb`, Hasher state and small struct fields), 116 a float or vector register, 74 a callee-saved register above a passed address (a value the program keeps there, or a save the rule cannot tell apart), 848 `frame unclassified` (333 after the masked jump table fix of 2026-12-14, 5,956 findings in all; 4,553 after the 1,403 stores that start at a passed address became statements the same day, which leaves 4,219 above a passed address). By function kind: Swift 5,331, C 516, Objective-C 439, closures 142. The largest families: libGenExUse 596, libF4 519, libF6Classes 377, libF3Errors 357, libObjCStackBlocks 186, libClassParam 185, libCFA 175. Status: counted, not yet split into "the callee reads it" (escaped-stack-buffer-store, a dropped effect) and "another object in the same frame" (a rule too coarse); that split needs frame objects with extents, architecture plan phase 4.

- **jump-table-bounds-not-followed** (completeness; survey 2026-12-14 with the release build of 3363b132): of 215 `br` instructions in the fixtures that follow a table load (`ldrb`/`ldrh`/`ldrsw` indexed, within four instructions), 36 are recovered and 179 print `/* unresolved indirect branch */`. Nearly all are -Osize. By the ten instructions before the `br`: 27 `b sub lsr add strb adrp add adr ldrb add` (libCFA.Osize 0x3218), 26 a `b.hi` guard on another register than the index, with the index a `csel` chain (libCFA.Osize 0x31e4), 17 `cmp csel sub` (libAccessorKeys.Osize 0x1e10), 11 + 11 after a `strb`, 10 `cmp csinc cmp csel cbz`. Most are value-witness and enum-tag functions whose index is a small set chosen by `csel`/`csinc`, which needs a set-of-constants bound on the index; none is started. The masked index (`and xI, xS, #(2^n - 1)`, directly or through an adjacent spill and reload) was fixed 2026-12-14, see fixed.md: 15 of these. The -Onone tables still unresolved in libEnumFam.Onone (257 `frame unclassified` stores) are `E257`'s, checked 2026-12-14: the index is `and x8, x8, #0xffff` over a 257-entry table, so the code holds no bound. The bound is the enum's case count, a type invariant the compiler relies on; taking it from the metadata is a decision, not a fix.

- **inquest-lab-report-2026-12-13** (source: Inquest's ARM64 lab tools, write-up outside this repository, reported against 1357ced1; triaged the same day on the same code):
  1. *A bit-31 test read as a 64-bit sign test* (`Flow.iqSigned`, `tbnz w19, #0x1f`). **Not reproduced, and withdrawn by the reporter** (the lab read an unmarked `<` as unsigned). What is left is notation: signed shifts are marked (`>>ˢ`) and signed comparisons are not, only unsigned ones (`<ᵁ`). Built from the lab's fixture as a dylib at -O and -Osize, the listing, the structured view and `--json` all say `cond: (((arg0 << 32) >>ˢ 32) < 0)`, which is the 32-bit sign test. The reported `(arg0 < 0)` is not in swiftdc's output; it looks like the lab's own reading of the expression.
  2. *A loop-carried x0 through a call is lost* (`Flow.iqLoop`: `var t = x; for _ in 0..<(y & 7) { t = iqLeft(t) }; return t`). Completeness. **Reproduced 2026-12-13 on an executable build** (not a dylib, whose -Osize code differs). At -Osize the loop is `bl iqLeft; subs x19, x19, #1; b.ne` with t in x0 throughout, and renders `do { Flow.iqLeft(?) } while (x19 != 0)` then `return ?`: x0 at the header is arg0 on entry and the previous call's result on the back edge, a join nothing keeps, and the counter is a raw register. At -O, unrolled, the calls chain (`let r1 = Flow.iqLeft(r0)`) and the shared exit reads `return ?`, a seven-way join of arg0 and r0 to r5. Nothing false is printed. Both are ARCHITECTURE-PLAN.md phase 3 (step 4, a loop-carried register in a body that calls, and step 2, an N-way join) and this function is its first fixture candidate. The `OUTLINED_FUNCTION_1(?, arg1)` in the first report came from an October build. Open.
  3. *Signed narrow comparisons mask only the left operand* (`signed-8-<`). **Not a soundness defect.** The annotation was evaluated with 64-bit wrapping shifts against the true semantics on 44,521 pairs, the lab's counterexample (0, 128) included: no mismatch (both give 121). Both sides reduce to the sign-extended low byte. What is true: the left operand carries two redundant `& 0xffffffff` masks the right does not, which reads badly. Presentation, open.

- **escaped-stack-buffer-store** (soundness; from the wrong-scored rows of scores/2026-12-13, 22 function builds): a store into stack memory whose address a call was given is dropped. Reproduced 2026-12-13 at 09d893d7 on the scoring corpus's frames_O2 `protected`: `strncpy(buf, s, 63); buf[63] = 0; return strlen(buf) + 1` renders both calls and no `strb wzr, [sp, #0x47]`. Tried and parked the same day: showing every frame store at or above an address passed to a call, unless the function loads those bytes back, less saves of the caller's registers and anything above a slot the function loads. It fixed the repro (`mem8[local_58 + 0x3f] = 0`) but changed 11,160 structured lines in 412 fixture renders and failed 14 tests (25 issues), most of them -Onone argument copies and literal buffers: the buffer's extent is a guess. The principled form needs frame objects with proven extents, ARCHITECTURE-PLAN.md phase 4 step 2. The patch and fixture source are kept in the git-ignored `work/si/` (`escaped-store-wip.patch`, `escapedstore.c`). Status: open, reproduced, not fixed.

- **merged-receiver-nested-call** (soundness by decision 6, not seen; remainder of merged-specialization-call-arguments, 2026-12-28): a merged member's call that is an argument of another call renders through the nested path, which does not pass the callee body's reads to `receiverIsUnplaced`, so it would show no `self: ?`. No fixture and no swift-syntax dylib has such a call (the change at that site survived its mutation and was removed). Not reproduced.
- **merged-tail-call-own-self** (reconstruction quality; found 2026-12-28): `FieldVTable.Engine.start()` (libFieldVTable) ends `b <merged start>` with its own x20 untouched and renders `return merged ….start(self: ?, 1)`. The receiver is the function's `self`; the marker is true and less than could be proven. Not started.
- **no-formals-residual-stale-register** (soundness, found 2026-12-13 at 22fcb17b in the blast radius, libSwiftParser): `generic specialization <Parser.Lookahead> of TokenConsumer.(atFunctionDeclarationWithoutFuncKeyword)(self: local_5c8, r0)` keeps an `r0` although the method lists no formal; the call after it lost its stale `r1` to this commit's rule. Read 2026-12-13: the callee writes w0 (`mov w0, #0`) before any read and takes its receiver in x20, so x0 is not an input and the `r0` is false. The no-parameters rule must be declining on a summary count above zero, which can only come from a callee it calls with a register unwritten; that transitive read is the thing to check next. Measured 2026-12-13 at fa94a1c1 with a temporary print: the callee's summary at both sites is the claims-nothing one (`argumentCount` 8, no proven read, every float register a MAY read, opaque transfer), the site has its receiver and the name lists no formals. So the open question is narrower: whether a fully specialized callee with a known receiver may skip the body check altogether, as its signature leaves nothing but the receiver to pass. Two reductions did not reproduce a claims-nothing summary (a mutating method with a dense switch, and one that calls an imported `getpid` before writing a register: both got `no-parameters`), so what empties the parser callee's summary is still unknown and the rule is not widened on an unreproduced case. [open, not reproduced on a fixture]
- **untyped-load-through-argument** (completeness, found 2026-12-13 on libCxxLifeUse.O while checking sprints 235 and 236): a value loaded through a pointer argument with no known layout prints as its register where it is stored or returned. `Owned::Owned(Owned const&)` is `ldr x8, [x1]; str x8, [x0]` and renders `mem64[arg0] = x8`; `useOwned(Owned)` is `ldr x0, [x0]; ret` and renders `return ?`. The tracer has both (`swiftdc lab`: `x8=[arg1 + 0]`, `exit x0=[arg0 + 0]`). True, weaker than provable; the store's own side already prints `mem64[arg0]`. Read 2026-12-13: the store's value goes through `rendered(_:register:stored:)` (Disassembler.swift), where `renderValue` gives `?` for a load through an argument and the register name is the fallback. Naming the load is sound only where nothing between the load and its use can write that memory: in the move constructor the same `x8` is live across `mem64[arg1] = -1`, and `mem64[arg1]` printed after that store would be false. So the fix needs a no-intervening-write-or-call proof per use, and its own blast-radius pass over every C body. [open]
- **cxx-constructor-result-and-virtual-call** (completeness, sprints 233, 234 and 238, reproduced 2026-12-13 on libCxxLifeUse.O): (233) fixed 2026-12-13 (fixed.md, two commits): `construct` renders `return mem64[local_18]`. Left there: the word is not named as the field `n`, since the image has no layout for the imported type. (234) fixed in part 2026-12-13 (fixed.md): the call reads `makeOwned(result: local_28, arg0)`. Left: `makePair(arg0)` returns two registers and the caller's `adds x0, x0, x1` renders `return ?`, since nothing in the image says a C++ callee returns two words; and `owned` returns a word it loaded from the result before the destructor call, which also reads `return ?`. (238) fixed 2026-12-13 (fixed.md): `callSecond` renders `indirect_jump(virtual BaseB::second() const)`, and the thunk already showed the adjusted `this` (`Both::second((arg0 - 16))`). The `blr` form is `cxx-virtual-call-through-blr`.
- **cxx-cleanup-responsibility** (completeness, sprint 237's remainder, reproduced 2026-12-13 at 2d02e701, libCxxLifeUse.O): `CxxLifeUse.copyOwned` renders the construction, the copy, `useOwned(local_30)` and both destructor calls with their objects, but nothing says the caller owns the by-value copy it passes by address, or that `makeOwned`'s result arrives through x8 (`makeOwned(arg0)`, the destination not shown at the call). Also there: a tail call of `operator delete` from a deleting destructor reads `operator delete(?)`, since a C++ function has no entry convention to name `this` with. The declared count does not cover an unqualified nested name (`Counter::bump`, static or instance) or a base-object constructor (a VTT pointer may follow `this`); those keep what the body proves.
- **cxx-interop-remainder** (completeness, sprint 232's remainder, reproduced 2026-12-13 at 9581f791, libCxxMemberUse.O): (1) `CxxMemberUse.callMember(__C.Counter, Swift.Int)` has no entry convention (`swiftdc lab`: `entry none`), so the call reads `Counter::plus(local_18, ?)`. Checked: the image has no metadata for the imported `__C.Counter` (`swiftdc layout`: no Swift type with a field layout; `dump` does not name it), so how many registers it takes is not provable from this image. Declined, correctly, until an imported type's layout has a source. (2) The listing's `→` note and JSON's callee name keep the Itanium symbol. (3) No receiver role is given to a member call; a cv-qualified nested name (`_ZNK…`) proves a non-static member and could take one. (4) The C++ member body `__ZNK7Counter4plusEl` renders `return // x0 = ?` although the tracer has `([arg0 + 0] + arg1)`: the same declined return of a load through an argument as other C bodies, not a C++ matter.
- **exported-async-closure-block-call** (completeness, sprint 231's remainder, reproduced 2026-12-12 at 8aa77175): in libExportedAsync.O, `(1) await resume partial function for @objc closure #1 () async -> () in ExportedAsync.Exporter.load(Swift.Int) async throws -> Swift.String` calls the completion block as `ldr x0, [x23, #0x10]; ldr x8, [x0, #0x10]; blr x8` and renders `/* unresolved call @ 0x1388 */ indirect_call(?, recovered_args: […])`; the entry funclet renders `await indirect_call(?)` for the await of the native method through its async function pointer. Three things are missing, each behind its own proof. (1) The closure has no entry convention: its formals are the thunk's explicit arguments and then self, and which one is the block is in the thunk's type encoding, but nothing maps a closure to its thunk (no symbol-to-address lookup; the names differ by the `@objc closure #1 () async -> () in ` prefix, the symbols by `yyYacfU_To` for `To`). (2) The block is saved at entry in the closure's own frame (`str x1, [x22, #0x10]`) and read back in the resume, but `asyncChainSlots` carries a slot only through executor hops and awaits of leaf callees, and this await is of the native method, by a pointer the entry loads from a record. Tried 2026-12-12: seeding x0 to x2 at the closure's entry alone changes nothing at the call. (3) `blockInvokeObject` admits only a `_Block_copy` result in the same function. This toolchain emits no nil test of the handler before the call at -O, so the card's nil-handler path was not seen. Needs: the thunk lookup, then a slot rule for a frame the awaited callee provably cannot write.
- **zero-test-of-call-result-prints-register** (completeness, found in passing 2026-12-12 with sprint 230 step 2, last checked at ba201848): a `cbz`/`cbnz` on a call's result that the structurer does not inline prints the register although the result is bound on the line above: `let r0 = dispatch thunk of …resolve…` then `if (x0 == 0) {` in `static DistributedLocal.Greeter.resolve(id:using:)`, libDistributedLocal.O. `Facts.zeroTestOperand` is not set for a call result because the tracer's value can render as the call itself (`if (!swift_getFunctionReplacement(…))` in libDynReplAsync.Onone), beside the statement that already prints it. A debug survey of the fixture dylibs with the exclusion lifted changed about 40 lines in 20 images. Needs: the bound name only, never the call. Pinned as it is by aZeroTestKeepsItsRegisterWhereTheValueReadsWorseIfPresent.
- **entry-x8-named-result-without-a-signature** (soundness to check, found in passing 2026-12-12, not reproduced outside Go): `if (&result != 0)` in `_runtime.traceWriter.writeGoStatus`, goProgram, where x8 at entry is no indirect result (Go is not a target). Whether a signatureless C or Swift function's entry x8 is named `&result` without proof is unchecked.
- **dynamic-replacement-call-signature** (completeness, sprints 224 and 225 remainder, last checked 2026-12-12 at 0a285fd7): fixed for a plain free function on both sides (fixed.md): the entry's jump is `replacement of F(args)`, the thunk's `previous implementation of F(args)`, F named as the callee for its layout and `Facts.calleeRole` carrying what it is. Open: a method's entry and thunk (receiver in x20) and a throwing function's keep the raw lookup (`DynReplSame.Holder.get`, `risky`, their `…Replaced` thunks in libDynReplSame); the thunk's jump prints with no `return`; the call graph does not read the facts, so `xrefs` lists no edge; an async function's entry and thunk stay raw lookups, and its record's context size is not shown (sprint 226 associated the record with its code, libDynReplAsync); the runtime reads only the first list of `__swift5_replace`; the card's two separately linked replacements of one function are not built. Seen in passing in the same fixture: `readPlain` at -O renders `return ?` for `gPlain &+ 3`, and at -Onone the lookup's test reads `if (x0 == 0)` where -O reads `if (!r0)`. [open; fixture as named]
- **set-count-remainder** (completeness, sprint 221 remainder, 2026-12-12): the storage count is named only for a free function's `Swift.Set<E>` parameter with `E` in `ClassParameterFieldIndex.nativeArrayElements`. Image struct and enum elements were added on 2026-12-12 (fixed.md). Open: the native arm of a class-element set after the bridge-bit test (`setObjects` in setcount.swift), a method's or closure's parameter, and a local or returned set. The capacity was added on 2026-12-12 (fixed.md). [open; fixtures as named]
- **dictionary-count-remainder** (completeness, sprint 220 remainder, 2026-12-12): the storage count is named only for a free function's `Swift.Dictionary<K, V>` parameter whose key or value is in `ClassParameterFieldIndex.nativeArrayElements`. Image struct and enum keys and values were added on 2026-12-12 (fixed.md). Open: a key or value that is an array, a tuple or a function, the native arm of a class-keyed, class-valued dictionary after the bridge-bit test (`dictClassBoth` in dictcount.swift), a method's or closure's parameter, and a local or returned dictionary. The capacity was added on 2026-12-12 (fixed.md). [open; fixtures as named]
- **array-count-remainder** (completeness, sprint 219 remainder, 2026-12-12): the storage count is named only for a free function's `Swift.Array<E>` parameter with `E` in a fixed list of standard value types (`ClassParameterFieldIndex.nativeArrayElements`). Image struct and enum elements were added on 2026-12-12 (fixed.md). Open: a struct or enum of another module with no kind evidence in this image, a class element's native arm after the bridge-bit test (`countObjects` in arraycount.swift reads `return ?` there), a method's or closure's parameter, a local or returned array, `ContiguousArray`, and the capacity (`[x0 + 0x18] >> 1`, `capacityOf`). Seen in passing: `countOptional` and `countInout` at -Onone render `Swift.Array.count.getter(?)` with the argument unknown. [open; fixtures as named]
- **string-xrefs-remainder** (completeness, sprint 217 remainder, 2026-12-12): `xrefs --string` does not follow a Swift string literal built on the C string (the immortal-string bit pattern formed from its address minus 32), an address inside a string, a pointer loaded from a data slot and then used, a constant string object reached through a pointer slot (`gObject` in strxrefsobjc.m), or a UTF-16 constant string (`__ustring`). The report's footer says so. [open; `loadsObject` in libStrXrefs is the reproduction for the pointer-slot case]
- **selector-xrefs-remainder** (completeness, sprint 216 remainder, 2026-12-12): `xrefs --selector` does not list a selector formed by address as in a dyld shared-cache image (`SelectorTable.byStringAddress`), or a selector that reaches x1 through memory or a call's result. The report's footer says so. Super sends were added on 2026-12-12 (fixed.md). [open; no fixture has either shape]
- **forwarded-first-argument-unknown** (completeness, seen 2026-12-12 in libObjCDroppedResult, on the send receiver commit): `NSString *formatFirst(id o) { return [NSString stringWithFormat:@"%ld", firstValue(o)]; }` renders `firstValue(?, …)`. `firstValue` now proves it takes x0, but `formatFirst` has no entry: its own x0 is read only by the call it forwards to (and in `spanSend` only by `objc_retain`), which the summary counts as an unproved read. Before the commit both read `firstValue(…)`. The same shape prints `objc_msgSend(arg0)` for objcnilbuffer.s's local `_objc_msgSend_stret`, which forwards every register. [open; the render is true, the argument is missing]
- **fat-slice-list-names-x86-as-arm64e** (diagnostics, seen 2026-12-12): checked on 97a7fd22 and not a defect. Terminal.app's second slice is not x86_64: `lipo -archs` prints `arm64e arm64e.x1` too, and `lipo -detailed_info` shows an arm64 slice with a CPU subtype it does not name. `--arch arm64e` and `--arch arm64e.x1` select different slices (`+[TTWindowController initialize]` at 0x1000074a0 and 0x100007338, the second opening with `pacibsppc`). [checked, does not reproduce]

Filed 2026-12-11 by the gap inventory ([GAPS.md](GAPS.md)), on a3e63abf:

- **noreturn-unwinding-entries** (soundness, not reproduced; the remainder of c-noreturn-falls-through, whose two parts are in fixed.md, 2026-12-11): `objc_exception_throw`, `objc_exception_rethrow`, `__cxa_throw`, `__cxa_rethrow` and `_Unwind_Resume` are left out of `SDKCNeverReturns` until the landing-pad edge is modelled, so the block laid out after one still reads as its continuation. No fixture yet.
- **noreturn-arm-structuring** (presentation, 2026-12-11): an arm that ends in a no-return call puts the rest of the function in its `else` (`if (x8 != 0) { __stack_chk_fail() // no fall-through } else { … }`), and in the -O0 oracle programs' `main` six `break`s became `goto loc_…` with the `__assert_rtn` arms as labelled blocks at the end. True; a guard clause followed by the straight-line rest would read better. Since part 2, code a cut leaves unreachable prints under a label after the cut (`-[SDWidget init]` in sample.debug: `sample.Widget.init()`, `// no fall-through`, `loc_…: return ?`).
- **graded-wrong-rows-untracked** (soundness, from the 2026-12-08 scores, not re-rendered): eight causes of graded WRONG rows have no entry here. A store to an escaping stack local dropped (18 rows, frames and packs); a string buffer's initial value dropped (15, strings); switch arm bodies dropped (15, switch); `fcvtzs` missing from a stored value (14, frames; fixed 2026-12-14, see fixed.md, pending the re-score); an FP result reported as an x0 comment (8, frames: fixed by 852d82be, the rows are PARTIAL in the 2026-12-12 scores); `objc_setProperty_atomic` tail call read as an ivar store (4, objcrt); no yield in a `modify` ramp (4, wrappers; fb96c2b3 may cover it); a fabricated argument (3). Each needs one row re-rendered and reduced to a fixture.
- **absent-argument-class-review** (decided 2026-12-26: soundness): eight entries are filed as completeness but show an argument as absent with no `…`, the shape 9227fd24 and cec057a0 fixed as soundness: `setter-double-newvalue-dropped`, `outlined-read-arity`, `runtime-cast-target-stripped`, `willthrowtyped-third-argument`, part of `thin-clone-float-formal`, `s20-1` at -Onone, `s20-3`, RECVX20. Decision, 2026-12-26 (docs/STABLE-1.0.md, decision 6): the owner ruled that an argument or receiver silently absent from a call, with no `…` or `?`, is a soundness defect. Each of the eight entries is to be re-read under that rule and re-tagged when next touched; the scored corpus has 31 such builds, all Swift (Tools/ghidra-compare/scores/2026-12-16/WRONG-CAUSES.tsv).
- **value-generic-interface** (soundness, per ABI-SPRINTS row 184, 2026-12-09 on 6c526475; not re-rendered): `interface` prints `func vn<A>(_: vg.V<A>)` for `vn<let A: Int>`, a value generic shown as a type parameter. A MachOSwiftSection printer defect. Row 184 cited this id before the entry existed.
- **tally-phantom-rows** (validation, confirmed 2026-12-11): `Tools/ghidra-compare/tally.py` counts a totals-table header line (`| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |`) as a scored row, because its cells 2 to 5 are score words. `grep -c '^| tool | axis | CORRECT' scores/2026-12-08/*.md` finds 7 (globals twice); the inventory counted 8 phantom rows in all. Each adds one decline to the swiftdc body column: the real totals are 2,593 rows and 256 declined, with wrong, partial and correct unchanged. `Tools/readiness/measure.py` imports the same function, so every `graded:*` number carries them. Measured exactly 2026-12-26 by `Tools/ghidra-compare/by-level.py`, which lists and excludes them: 8 lines in scores/2026-12-13 and 2026-12-16, 7 counted as swiftdc interface wrong and body declined (and Ghidra interface correct, body partial), and the linker one as declined on both swiftdc axes (Ghidra interface partial, body wrong). So the published swiftdc interface-wrong counts are 7 too high, not only the declines. tally.py itself is unchanged: the published totals were made with it.
- **readiness-graded-revision-label** (validation): the readiness report labels its graded tables with the measured binary's revision though they were scored at 73a8eaaf. (The stale stripped numbers of the 2026-12-09 report are replaced by `docs/readiness/2026-12-11`: 20.0%, 1 wrong.)
- **stripped-metric-unavoidable-declines** (validation): the `stripped` metric counts a function no record names (a free function, a closure, a specialization) as a decline like any other, and `measure.py` records no example for a declined outcome. A 150-image replay put about half of the declines in that class. The metric needs a "no record names this function" outcome and decline examples.
- **single-yield-functions** (soundness risk and naming, upcoming ABI; not reproducible: Swift 6.4 rejects `-> yield borrow Int`, and the local compiler checkout has no `SingleYieldFunctions` feature; source: swiftlang/swift pull request 95325, open 2026-12-10): a plain function declared `func f() -> yield borrow T` (or `yield`, `yield inout`) is a callee-allocated `yield_once_2` coroutine. Two things swiftdc does today would be wrong for it. `isCoroutineRamp` (Disassembler.swift) knows a ramp only by an accessor suffix (`.read`, `.modify`, `.read2`, `.modify2`, `.yielding_borrow`, `.yielding_mutate`), so such a function's `ret` would render as a return, the defect fb96c2b3 fixed for accessors. And the pull request gives its method descriptor the kind `ReadCoroutine` or `ModifyCoroutine` with the callee-allocated bit, so `methodKindLabel` (MetadataSymbolizer.swift, SelfTypeIndex.swift) would label a stripped vtable or witness slot `read` or `modify`, an accessor name for a function. The ramp test should come from the entity (the descriptor's coroutine bit or the coro function pointer), not the printed name; the slot label should say coroutine, not accessor. Recheck when a toolchain ships the feature.
- **cache-index-retains-every-image** (memory, a lead, not measured; source: lynnswap/ABIBridge pull request 613, merged 2026-12-08): `CacheSymbols.init` walks `full.machOFiles()` and keeps each image's `MachOFile` in `images` for the reader's lifetime, the shape that pull request removed from its own shared-cache lookup (4,107 file objects retained for one Foundation capture; footprint growth 9.64 MiB before, 0.81 MiB after, their numbers). swiftdc needs the text range and base of every image, and the `MachOFile` only for an image something calls into. Measure the footprint of a dyld-cache `disasm` before changing anything.
- **sprint-fixtures-lost** (validation, 2026-12-11): the sprint and sweep agents' fixtures (`agents/sprintNNN/…`) were in a session scratchpad that no longer exists. Every entry that cites one keeps its finding as recorded, and re-checking it needs the fixture rebuilt from the entry's description. A reproduction worth keeping belongs in `Fixtures/Sample`.

- **formed-address-check-is-per-function** (soundness, latent, found 2026-12-12 while fixing bare-page-named-as-variable): a value is named `&g` when some `add` in the function forms g's address, not when this value came from that add. A function that forms `&g` with `adrp`+`add #0` and separately passes the bare page of the same page-aligned g would still name the page. Not reproduced in any fixture or real binary; needs the tracer to tell a page base from a formed address (a distinct abstract value for `adrp` results).
- **global-data-symbol-remainder** (completeness, sprint 215 remainder, 2026-12-11): a global variable's address is named only where it is exactly the variable's first byte (Fixtures/Sample/globaldata.c). Still raw or `?`: a load of the variable (`_readCounter` returns `?`; naming it needs proof no store or call intervened), an address inside a variable (`gPair[1]` is `mem64[0x4000 + 0x10]`, where `&gPair + 8` would be true), an indexed store, a Swift static stored property (`…vpZ`), a C function's static local (`_f.count`), a symbol in a section other than `__data`/`__bss`/`__common`, and, in `xrefs --data` (sprint 218), the same accesses: one inside a variable, through an index or through a pointer is not listed (the report's last line says so), a symbol outside `__data`/`__bss`/`__common` is not searched (`gCustom`, `kLimit`), an `adr`-formed address is not recorded (the assembler has no fixup to build a fixture with), and `xrefs -f _gCounter` still answers that no function matched without pointing at `--data`.
- **coroutine-record-dispatch-remainder** (completeness, sprint 210 remainder, 2026-12-11): a record dispatch is named only for a slot of self's class or of a class-typed argument's (Fixtures/Sample/corodesc.swift). Still unresolved: a receiver that is a field or a call's result, a witness-table slot holding a record (a protocol's `yielding` requirement), and at -Onone the completion after it (`bumpNode(_:)`: the frame and x23 are reloaded from the frame after a dynamic alloca, so neither is proven).
- **stripped-coroutine-label-reads-recursive** (reconstruction, found in passing 2026-12-11): in a stripped image two accessors of one class share the metadata label, so `CoroAccessors.Box.modify { … CoroAccessors.Box.modify(r0) … }` (libCoroAccessors.opt.stripped.dylib) reads as recursion where the unstripped image shows `Box.value.yielding_mutate` calling `Box.stored.yielding_mutate`. The label is true of both functions; the property name is not in the metadata. Same convention as any two same-kind members of a stripped class.
- **yielding-ramp-call-render** (reconstruction, found in passing 2026-12-11 on fd42f012): a call to a `yielding` accessor's ramp keeps its type in the callee and drops the frame argument at -O: `CoroFinish.Cell.value.yielding_mutate : Swift.Int(self: arg0)` (Fixtures/Sample/corofinish.swift, `bump(_:)`), where a legacy ramp reads `Cell.value.modify(self: arg0, …)`. True but untidy; the allocator in x23 (sprint 210) is not shown either.
- **coroutine-yield-scope** (completeness, sprint 211 remainder, 2026-12-11): between a `.modify` ramp call and its resume, the caller's x1 (the yielded address) is unknown, so the access renders with raw registers: `bump(_:)` in Fixtures/Sample/cororesume.swift reads `mem64[x1] = x9` where the truth is `*yield += 5`. Also unnamed: the `yielding` forms' resume (no abort flag, allocator in x23; sprint 213), and at -O the ramp call omits its buffer argument (`Cell.value.modify(self: arg0)`) while the resume proves it was passed.
- **multi-piece-yield-remainder** (completeness, sprint 209 remainder, 2026-12-11): a `_read` ramp's yield stays `yield ?` (Fixtures/Sample/multiyield.swift) for three or more integer pieces (x3 onward is not recorded at a return), a floating-point piece in d0 (`intAndReal`), a named struct whose pieces follow its field layout (`Mixed`: x1, d0, x2), and a yield passed by address (`Wide`: x1 is a buffer the ramp filled, whose stores render as `mem64[x21 + …] = self.a` beside it).
- **read-yield-struct-self** (completeness, sprint 208 remainder, 2026-12-11): a struct's `_read` ramp (Fixtures/Sample/readyield.swift, `Pair.borrowed.read`) takes the coroutine buffer in x0 and self in the argument registers after it, and yields `self.count` by passing a register through. No entry convention seeds a ramp's shifted arguments, so it renders `yield ?` (and at -Onone `mem64[x0] = x1` with raw registers). Also declined: narrow integers, floating-point yields in d0, multi-word yields (sprint 209), and `.read2` / `yielding borrow` ramps.
- **distributed-thunk-arguments** (completeness, sprint 207 remainder, 2026-12-11 on 6ebc715e): calls into and out of a distributed thunk (Fixtures/Sample/distributedlocal.swift) decline their arguments: `await distributed thunk Greeter.greet(?)` from outside, `Greeter.greet(?)` on the thunk's local path, `swift_distributed_actor_is_remote(?)`. In the implementation, `count += 1` through the modify coroutine reads `mem64[x1] = x9` with raw registers and an unresolved resume call.
- **exported-throws-onone-setter** (completeness, sprint 206 remainder, 2026-12-11 on 1bb9f31d): the -Onone @objc thunk of a throwing Swift method (Fixtures/Sample/exportedthrows.swift) stores its bridged error with a call, rendered `Foundation._convertErrorToNSError(error)` with its result unbound and `Swift.AutoreleasingUnsafeMutablePointer.pointee.setter(?)`. The -O thunk shows `mem64[arg1] = r1`. Also at both levels the object thunk's result is `return ?` (nil on failure, the boxed value on success), and the null test on the error parameter reads a raw register (`if (x19 == 0)`) where `arg1 == nil` is provable.
- **foreign-error-slot-value** (completeness, sprint 204 remainder, 2026-12-11 on 1d7ac222): in a caller of an Objective-C method imported as throwing (Fixtures/Sample/foreignerror.swift), the error the failure edge bridges is the value loaded from the stack slot whose address was the send's error argument (`str xzr, [sp]; mov x3, sp; bl …; ldr x0, [sp]`). It renders `_convertNSErrorToError(?)`. Naming it needs a value for "what a call stored through an escaped local's address", which the tracer does not have. At -O both edges share one `ret` (`mov x21, x19`, x19 being the entry x21 on success and the bridged error on failure), so the exit is the unresolved one rather than `throw r0` on the failure edge.
- **yield-many-caller** (completeness, sprint 214 remainder; checked 2026-12-13 at 26f2efb8): the card asks that a caller resuming a `yield_many` coroutine twice shows each resume using the continuation the last one returned, with one final cleanup. No fixture can be built: `begin_apply` of a `yield_many` function is rejected by the SIL parser ("expected SIL type to be a yield_once coroutine") and no source syntax produces one. A caller written in C would be an ordinary chain of indirect calls on call results. Also open on the coroutine side: a yield that is the ramp's own first argument stays unsaid (x1 untouched reads as no yield), and a multi-word yield shows only x1.
- **bound-swift-variable-address** (soundness, not reproduced; filed 2026-12-13 with the `bound-address-as-argument` fix): the address of an imported Swift global (`Module.global : Swift.Int`, a `…vp` symbol) loaded from a bound slot renders by its demangled name with no `&`, since only a symbol no demangler reads gets one. Needs a two-module fixture that takes the address of a resilient or imported global. Also unsaid: the value read through a bound C symbol (`return extValue`) renders `x0 = ?`, a completeness gap.
- **cxx-virtual-call-result** (completeness; remainder of `cxx-virtual-call-through-blr`, fixed 2026-12-13, fixed.md): `callSecondPlus(BaseB const*)` renders `indirect_call(virtual BaseB::second() const, recovered_args: […])` then `return // x0 = ?`. The member's declaration gives its parameter count, so the call could list `this` and bind its result (`second() + 1`); nothing does. Also declined by design: a member function's `this` where the name does not say static or not, a nested or template class, a pure-virtual slot.
- **raw-slot-read-at-exit** (completeness, a decision for the owner; measured 2026-12-13 at 00098456): a `ret` whose x0 was just loaded whole from a frame slot could render `return mem64[local_N]` wherever the tracer has no value for the slot, not only after a C++ constructor. Measured: 553 exits in 163 images, all true reads. It fails 16 tests (338 issues) that use `return ?` as their proof of a decline (StackLifetimeTests, UnknownCalleeStoreTests, FrameMayReachTests, CallerFrameAliasTests, FrameEscapeTests, FPCopyTests, PreserveCallsTests, VectorCallClobberTests, SelectedVectorLaneTests, ClassParameterFieldTests, ExistentialMetatypeLoweringTests, NativeConditionalTailEffectsTests, StackScalarTests, GenericResultTests, ValuelessReturnTests). The mechanism is in place (`frameWordExits`, limited by `constructedObject`). Open question: should those guards accept a raw slot read as a decline? Decision, 2026-12-26 (docs/STABLE-1.0.md, decision 6): deferred beyond 1.0. The guards keep `return ?`.
- **tail-call-of-a-reinterpreted-result** (completeness, seen 2026-12-13 on libTailValue.O, tailvalue.swift): `asUnsigned(Int) -> UInt` ending in `b scale` (an `Int`) and `labelOrNone(Int) -> String?` ending in `b label` (a `String`) render the call with no return. The bits are the callee's; the types differ, and the tail-return rule forwards only the same type or a same-width narrow integer. Naming the reinterpretation needs a rule per pair.
- **exit-fact-test-bad-file-descriptor** (tests, seen 2026-12-13 in the gate at 720e1913 and again 2026-12-28): `exitFactsMatchTheirAnnotationsOnTheFixturesIfPresent` failed with `NSPOSIXErrorDomain Code=9 "Bad file descriptor"` after 867 s in a full suite run. It passed alone (256 s) and in the full suite run of the same code an hour before. The test disassembles every fixture; which call returned EBADF is not known. Seen a second time on 2026-12-28 in a full suite run of the working tree on 45041d31, with two fuzz streams spawning processes beside it; it passed alone right after (360 s). The descriptor limit on this host is 1,048,576, so running out of descriptors is not the cause. Since 2026-12-28 the test names the fixture whose disassembly threw. Two sightings in about 40 suite runs: a flaky test by gate Q11 until the failing call is found. Not reproduced on demand.
- **overflow-check-other-forms** (completeness; remainder of overflow-guard-folded-silently, which landed 2026-12-27, fixed.md): the flat view lists `trap()` at the trap block with no condition and no word that it is an overflow check; a multiply's check (`smulh`/`umulh`, a compare and a branch to a trap) is not recognised by the fold and prints as its own `if (…) { trap() }`, which is true but reads as program logic; the 44 scored builds are to be re-scored. Not started.

- **swift-callee-tail-call-from-signatureless** (completeness, seen 2026-12-26 on the scoring corpus's sglob_Osize): `_c_entry`, the `@_cdecl` thunk of `cEntry(Int32) -> Int32`, is one `b` to the Swift function and renders `SG.cEntry(?)` with no exit. The caller has no signature and the callee is not an undeclared C symbol, so `resultMayBeAValue` says nothing. The callee's own signature returns a value; `return // x0 = ?` would be true. Not started.

- **stale-score-rows** (validation, found 2026-12-26): a scored row is re-read only when its render changes between two re-scores, so a row whose note was wrong at one re-score stays wrong. packs `Wrap.double` at g2 -O was scored wrong for a render 53f3cf30 removed on 2026-12-08, through three re-scores (corrected in scores/2026-12-16). How many other rows are stale is not known: the next re-score should re-render every row scored wrong, not only the changed ones.

- **void-tail-call-reads-as-unproven** (completeness; found 2026-12-16 by the same re-score): a void C function that ends in a tail call to a function in the same image whose body writes no result register (`passMut` ends `b _use`, and `_use` is a bare `ret`, cglob2_O2) ends `return // x0 = ?`. 36 scored builds moved from interface correct to declined. The callee's body cannot prove void by itself (a function that returns its argument also writes nothing), so this needs a caller that provably ignores x0, or DWARF. Not started; recorded so the decline is not mistaken for a regression to revert.

- **tail-call-float-result-names-x0** (completeness; split from tail-call-exit-in-pseudo-signature when it landed, 2026-12-27): after a tail call to an SDK function that returns a struct in float registers (`CGRectOffset`), both views say `return // x0 = ?`, which names a register the result is not in. Not started.
- **loop-decrement-dropped-in-own-entry-loop** (completeness, omission; found 2026-12-27 writing condtail.s): `_ct_again` (`subs x0, x0, #1; b.ne _ct_again; ret`, libCondTail) renders `do { } while (x0 != 0)` in the structured view and a bare `return // x0 = ?` in the flat view. The decrement that drives the loop is not printed and the condition reads a raw register. One instance of the "loop or switch-arm statement omitted" cause (21 scored builds). Reproduced at the working tree on d1475d09. Marked 2026-12-28 (5085b200): the loop now opens with `// carried between passes, updates not shown: x0`. The decrement itself is still not printed and the flat view is unchanged; the statement recovery stays open here.
- **conditional-branch-zero-test-has-no-condition** (completeness; found 2026-12-27 fixing conditional-tail-call-dropped): `cbz x0, _ct_high` out of the function prints `if (?) { ct_high(…) … }`: a `cbz`/`cbnz`/`tbz` branch carries no baked `cond:` fact, and the structurer's own condition text is only built for a block with two successors inside the function. The call is shown; its condition is declined. Not started.
- **float-result-callee-says-x0** (reconstruction quality; found 2026-12-28 fixing leftover-call-result-bare-return): a signatureless function that ends in a call or a tail call to a callee whose SDK prototype returns a floating-point value (`sqrt(…)`, `_named_foreign_sqrt_indirect_entry`, libNamedABIClient) says `return // x0 = ?`. True, and beside the point: the callee's result is in d0. Not started.
- **consumed-call-leaves-no-trace** (completeness, omission; Q7's call half, measured 2026-12-27 with `Tools/call-accounting.py` and the release build of bae82088 on 1,274 fixture dylibs): of 46,751 calls the render counts as rendered or folded, every one counted as rendered, or folded into its own exit or statement, has its line. Of those counted as consumed by another statement, 1,817 are hidden by a rule and 390 are not found by the callee's name. 340 of the 390 are idioms that print another way (119 array literals, 102 Objective-C `[super …]`, `[[X alloc] init]` and `[X new]`, 52 derived `==`, 47 getters printed as a property read, 20 `memcpy` of a result). The 27 named calls to `_swift_implicitisolationactor_to_executor_cast` are fixed (fixed.md 2026-12-28; 360 not found by name after it). Left, and real: the same helper in the stripped image (`sub_1460`, libAsyncIsolation.O.nonsending.stripped, `resume #1 of AsyncIsolation.inner`), which has no name to say its result is two words, so the hop prints `?` and the call is nowhere; 2 `OUTLINED_FUNCTION_34` calls in libF4.Osize (`t41_throwing`, `c07_directThrow`) counted as consumed with no line; 6 depth-capped calls that are marked (`/* unresolved call @ 0x10a4 */ ?`, not silent); about 12 operators and C++ names the tool's spelling does not match, not read one by one. Not started.
- **memory-budget-other-commands** (robustness; 2026-12-27, remainder of Q14): the built-in budget covers the commands that hold the instruction array (`disasm` listing, `--cfg`, `--json`; `analyze`). `xrefs`, `dump`, `layout`, `interface` and `objc` have other costs and no estimate; their peak footprint on the largest corpus app is not measured at HEAD. Measure each under `Tools/audit/guard.sh`, then bound or document it. Measured 2026-12-28 with the release build of 27200472 on the toolchain's libSwiftSyntax (12 MB, the largest image on the host; no app build is on disk), peak footprint: `xrefs --unreferenced` 231 MB, `interface` 135 MB, `dump` 80 MB, `layout` 61 MB, `objc` 19 MB, `audit` 205 MB, `analyze` 816 MB (inside the built-in budget). Left: the same on a large app, where the ratio to file size (19 MB per MB for `xrefs`) would matter.
- **loop-carried-flat-view** (completeness, omission; what is left of the loop note, 2026-12-28): the flat view has no loop to carry `// carried between passes, updates not shown: …`, so a loop's unshown register updates are said only in the structured view. Not started.
- **span-ends-in-call-after-padding** (completeness, not reproduced on a Swift or Objective-C fixture; 2026-12-28): a span whose last instruction is alignment `nop` after a final call (`bl runtime.throw; nop`, a Go shape) gets no `// no fall-through` in the flat view, because `endsInACall` reads the last instruction. Skipping the padding changed no fixture render, so it was not kept.
- **merged-local-getter-bare-return** (completeness, gate Q8; found 2026-12-28 scanning the toolchain's ten swift-syntax libraries with the release build of 27200472): `merged function signature specialization <Arg[0] = Stack Promoted from Box> of getter of previousTokenWillEndWithWhitespace #1 : Swift.Bool in BasicFormat.visit(TokenSyntax) -> TokenSyntax` (libSwiftBasicFormat) ends in a bare `return`. `signatureReturnsValue` reads a local variable's getter only where the name starts `getter of `, so the wrapped form has no known result. The one hit in 9,863 value-returning functions; a specialization can change what is returned, so the wrapper is not simply stripped. Not started.
- **score-rows-moved-by-tail-exit** (docs; 2026-12-27): packs `Store.init` at g -O and -Osize and `makeShape` at g evo now end `return ?` and should leave the wrong column at the next re-score; WRONG-CAUSES.tsv still lists them.
- **signatureless-helper-tail-call-return** (soundness, not reproduced; found fixing keypath-equality-tail-call-return, 2026-12-11): the structurer's `returnsValue` knows key path index operators return a value but not the other signatureless helpers (`valueWitnessReturnsAValue`, `isLazyWitnessTableAccessor`). One that ends an arm in a tail call would render a void `return`. No fixture has the shape. Also still accepted: a hash operator whose whole body is a tail call renders the call with no `return` (49648bcf).

- **setter-double-newvalue-dropped** (completeness, sprint #200 agent, not reproduced by the integrator): `Mix.callSet` (agents/sprint200 libMix 0x15c4) renders `R.subscript.setter(local_60)`, dropping the Double new value in d0 with no `…` (layout positional(1)).

- **folded-coroutine-ramp-return** (presentation, from the sprint #201 agent, not reproduced by the integrator): an identical-code fold whose every name is a coroutine ramp renders its `ret` as `return // x0 = <resume>` and omits x1 (libCoroAccessors.opt `sub_bbc`; agents/sprint201 libY.O `sub_94c`). Machine-true, but it reads as an end where every candidate yields.

- **yielding-mutate-field-yield** (completeness, 2026-12-09): the `yield &self.field` naming at a ramp's `ret` (`modifyProperty`, Disassembler.swift) matches only `.modify`, so a `yielding mutate` ramp yields `?` where a `_modify` ramp names the field.

- **block-invoke-and-thunk-declines** (completeness, from the sprint #199 agent, not reproduced by the integrator): a block invoke's result reads `/* unresolved call */ ?` (libRT.O `useBlk` 0xec4); block reabstraction thunk bodies decline a provable callee `[block+0x20]` (libRT.O 0xde4); constant arguments to closure-propagated specializations render `?` (libRT2.O `useGenBlock` 0x18bc); an Optional-block formal leaves later formals unseeded (libRT3.O `optBlk` 0x135c); an invoke whose x0 comes from an outlined helper is not recognized (libRT.Osize `takesBlockStr` 0xf5c). Fixtures in scratchpad agents/sprint199.

- **swifttail-bl-keeps-x20-x22** (latent, checked 2026-12-09 on a72d29aa, sprint #198): a call keeps x19 to x28 unless an in-image body summary says otherwise (ValueTracking.swift call clobbers, `calleeClobbers`), so a non-tail `bl` to an external async (swifttailcc) callee would keep x20 and x22. swiftc emits no such call at -Onone, -O or -Osize; only hand-written assembly reaches it. Not reproduced.

- **stripped-witness-named-method** (checked 2026-12-09 on dada0198, not a defect): a stripped witness renders as `T: P.method` or `P.method`, the conformance and requirement kind with the member name declined. It is partial, not wrong; Tools/readiness/measure.py grades it partial.

- **body-floor-float-and-stack-tail** (completeness): the body-floor layout now ends in `…` when the callee may read a further integer register (see fixed.md), but a callee that reads a floating-point or stack argument beyond the floor still gets an exact list. No Swift fixture reaching body-floor with only those was built; C callers take body-reads. Open, 2026-12-09.

- **outlined-read-arity** (completeness, reproduced by the integrator 2026-12-09 on 9df0a0c8): -Osize `sub_eac` (`b 0xe24`, a folded await-resume funclet) renders `sub_e24()`, but e24 reads x0 through `bl _OUTLINED_FUNCTION_3` (`mov x20, x0`), so the call takes x0 and should show at least `?` or `…`. The same shape at -O renders `sub_e20(?)`. Fixture: scratchpad agents/sprint189/gac.swift. Traced 2026-12-09: `sub_eac` is an unattributed identical-code fold of two resume funclets, so its entry convention is `none`, nothing is seeded, the tracer records no call or branch site at `b 0xe24` (`analysis.function` calls 0), and no layout runs; recording empty sites in `ValueTracer` (`branchSites`, `callSites`) did not change the render, so the site is dropped later. Not fixed.
- **overflow-trap-dropped-structured**: [2026-12-14: the owner accepted decision 2 (keep the fold, print a wrapping operation differently). Measured the same day: 48,703 fixture lines carry an operator and an expression has no record of the instruction that made it, so the notation waits for typed expressions (ARCHITECTURE-PLAN.md, "Decision 2, measured"). The scoring rule is unchanged until then.] Checked 2026-12-09 on 9df0a0c8, not a defect. `--structured` folds Swift's checked-arithmetic guard (`adds; cset vs; tbnz → brk`, Structurer.swift `overflowGuardContinuation`) on purpose: the rendered `+` is Swift's trapping add. Minimal repro `one(x, k) { x + k }` -Onone renders `return (arg0 + arg1)`. The flat `--pseudo` lists the trap blocks after the return, unconditioned, as every unstructured block is.
- **folded-funclet-one-owner** (completeness, not reproduced by the integrator): -O folded funclet `sub_e20` names only driver as its owner, though the specialized forwarder at 0xf14 also stores it as its resume. Same fixture. Open, 2026-12-09.

- **filtered-run-lacks-caller-evidence** (completeness, reproduced by the integrator 2026-12-09 on 9df0a0c8): a `-f` run decodes the selected functions and their callees, never their callers, so `callerProvenResults` has nothing to decide. ctl.c `_dup_local` (clang -O2, x0 still `strdup`'s result at `ret`) renders `return r0` unfiltered and a bare `return` with `-f _dup_local`; `_make_adder` likewise loses `return _Block_copy(…)`. The bare return follows the leftover-call-result rule (a call's result alone is no evidence), so it is not a fabrication, but a filtered and an unfiltered run disagree. Fixtures: scratchpad agents/sprint188/blk.c, agents/sprint190/ctl.c.
- **second-block-call-unresolved** (completeness, not reproduced by the integrator): -O0 `block_direct` resolves the first block invoke but leaves the identical second one (0x618) as `indirect_call`. Same fixture. Open, 2026-12-09, 9df0a0c8.
- **objc-block-helper-tail-calls-hidden** (completeness, not reproduced by the integrator): at -O2 an ObjC block's copy and destroy helpers render only "1 runtime call hidden"; their `b` to the retain and release stubs is their whole effect. blkobj.m. Open, 2026-12-09, 9df0a0c8.

- **async-callee-arguments-unshown** (sprint #182 agent; completeness):
  an async callee's arguments render `?` even in a register: -O `keepOne`
  enters `child` with `mov x0, x20` (x20 = x1), rendered `child(?)`.
  [open, `agents/sprint182/`]
- **callee-saved-arg-after-retain** (value-witness fix; completeness): -O
  `initializeWithCopy value witness for WitnessReturn.Tagged` returns
  `mov x0, x19` (x19 = arg0, kept across `bl swift_retain`) but renders
  `return // x0 = ?`. True, weaker than provable. [open]
- **async-child-entry-seeds** (sprint #179 agent; completeness): -Onone
  `Child.fetch` (an async throws override) seeds no `x0=arg0` at entry
  where -O does; the argument is stored at 0x12d0 and reloaded at
  0x1328, so `super.fetch` shows `?` for a provable arg0. [open,
  `agents/sprint179/`]
- **merged-tm-constant-arguments** (sprint #178 agent; completeness): -O
  `callers` calls a merged `Tm` body rendered `visitP(?, ?, ?, ?, …)`
  although w1 = 11 and w3 = 21 are constants at the call. [open,
  `agents/sprint178/`]
- **local-metadata-address-raw** (sprint #178 agent; completeness): the
  -O `zipPQ` specialization renders `swift_getTupleTypeMetadata2(0,
  0x4060, 0x4080, 0, 0)` where 0x4060/0x4080 are `$s6packsO1AVN` and
  `…1BVN`, type metadata this image names. [open, `agents/sprint178/`]
- **unresolved-error-exit-with-known-x21** (sprint #177 agent;
  completeness): -Onone `throwingModify`'s error exit renders
  `machine_return() /* unresolved */` although lab has x21 = call-error
  at 0x12bc. [open, `agents/sprint177/`]
- **register-named-retain-arity** (sprint #174 agent; presentation):
  iOS 18 `Node.deinit` renders `swift_release_x19` as `()` at some calls
  and `(?)` at 0x4494 (positional(1) with x0 from `swift_retain_n`); the
  callee reads x19, not x0. [open]
- **tail-branch-name-splicing** (sprint #176 agent; presentation): a tail
  branch's arguments go into the first `()` of the demangled target, so
  -O `resume partial function for WO.A.f(awaited1)` reads like a call to
  A.f, and -Osize B's merged witness funclet prints `protocol witness for
  WOsize.P.f(awaited1)` without `in conformance WOsize.A`. [open,
  `agents/sprint176/`]
- **closed-async-suspension-lost** (sprint #176 agent; completeness):
  -O `closedA` sets the resume at context+8 then `mov w0, #5; b helper`
  but renders no suspension and `helper(?)`; -Osize use/useAny/closedA/
  closedB lose the suspension through OUTLINED_FUNCTION calls. [open]

- **backdeploy-fallback-return-declined** (remainder of #166, 5c98a757,
  2026-12-08; completeness, not reproduced in a fixture): the sprint
  agent saw back-deployment fallback bodies (`…TwB`) render `return ?`.
  Calls to them are laid out since #166; the bodies' own results are
  not. [open]
- **nested-same-register-different-value** (sprint #172 agent,
  2026-12-08 on 511c464c; soundness of presentation, confirmed against
  the listing): -Onone `useCount` in `agents/sprint172/e11c/wrap-Onone.dylib`
  renders `if (x8 == 0) { if (x8 != 0) { __stack_chk_fail() …`. The
  outer x8 is the reloaded error slot (`b58 cbz x8`), the inner the
  canary difference (`b98 subs`, `b9c b.ne`); read literally the inner
  test contradicts the outer. [open]
- **addressor-no-entry-convention** (sprint #173 agent, 2026-12-08;
  completeness): `lab` on an `unsafeMutableAddressor` shows `entry none`,
  so its body renders `// no statement recovered`, its
  `swift_beginAccess` argument is `?`, and callers lose x20 after the
  first addressor call. The lab exit term re-reads `[r@0xcd4 + 0]` at the
  exit across a store and a call (latent: the render declines). [open]
- **sprint-169-declines** (sprint #169 and #171 agents, 2026-12-08;
  completeness, none wrong): no `return` after a tail branch to
  `swift_retain` (-O `callKeep`); struct-typed call arguments render `?`
  though lab proves them (`consumeBox(?)`, lab `x0=3`); values after
  `swift_beginAccess` are lost (`mem64[arg0.c + 0x10] = x8`, `return ?`
  where lab has the exit); a global store after an addressor and
  `swift_beginAccess` renders `mem64[x9] = 2`; `typeOfA()` reading
  `[isa, #0x50]` renders `return ?` even for plain classes; `if (cond !=)`
  for flags set inside an -Osize outlined helper. [open]

- **coroutine-ramp-return** (found 2026-12-08 by the sprint #158 agent;
  soundness): fixed in 73a8eaaf for every ramp that ends in `ret`.
  The remainder, an -Osize ramp that leaves by a tail branch to an
  outlined epilogue, FIXED 2026-12-30 in 2f616422 (fixed.md). Left: a ramp
  whose last branch goes to a callee a rule hides prints nothing for it,
  not reproduced. [open, the hidden-callee case not reproduced; last
  checked 2026-12-30 at 2f616422]
- **coroutine-resume-call-unresolved** (found 2026-12-08, sprint #158
  agent; completeness): a caller's `blr x8` into the ramp's continuation
  stays `indirect_call(?)`, though each path's continuation is a constant
  (the ramp's exit x0). [open]
- **willthrowtyped-third-argument** (found 2026-12-08, sprint #160 agent
  on 3b1f0317; completeness): -O and -Osize `TF.typed` render
  `swift_willThrowTypedImpl(local_30, 0x4080)` though the note and lab
  carry x2 (the conformance accessor's result) and the signature table
  says three arguments. [open; `agents/sprint160/typedfwd.swift`]
- **callee-saved-field-after-runtime-call** (found 2026-12-08, sprint
  #161 agent; completeness): -O `UU.W.readV` loads `self[16]` into x19
  before `swift_unownedRetainStrong`, and every later use (beginAccess
  address, release argument, return) renders `?`. [open;
  `agents/sprint160/unownedup.swift`]
- **icf-getter-hidden-retain** (found 2026-12-08, sprint #161 agent;
  completeness): an unowned(unsafe) getter folded with a method
  (`sub_bf0`, -O) tail-calls `swift_retain` and renders `// no statement
  recovered … 1 runtime call hidden`, with no return even as `?`. [open]
- **opaque-destroy-witness-unresolved** (found 2026-12-08, sprint #163
  agent; completeness): the destroy witness loaded from metadata that
  `swift_getOpaqueTypeMetadata2` returned stays an unresolved
  `indirect_call`; from `__swift_instantiateConcreteTypeFromMangledNameV2`
  it is named. The opaque metadata name also drops the caller's
  substitution (`<<opaque return type of Prov.make<A>(A) -> some>>.0` at
  Int). [open; `agents/sprint162/g06c`]
- **vtable-call-on-field-receiver** (found 2026-12-08, sprint #165
  agent; completeness): -O `f12ReadA` (`ldr x8,[x20]; ldr x8,[x8,#0x58];
  blr x8` on a field-loaded C) stays `indirect_call(?, …)`, while the same
  slot on arg0 names `F12O.C.v.getter`. [open; `agents/sprint164/f12`]
- **osize-outlined-field-store-hidden** (found 2026-12-08, sprint #165
  agent; completeness): -Osize `f12SetA` renders `OUTLINED_FUNCTION_10();
  OUTLINED_FUNCTION_16(…)`, so `swift_unownedRelease(arg0.a)` and
  `arg0.a = arg1` are missing; other helpers of the same kind are
  inlined. [open]
- **layout-objc-field-types-mangled** (found 2026-12-08, sprint #165
  agent; completeness, `layout` command): prints `o: So8NSObjectCXo` and
  `q: So8NSObjectCXu` where `interface` demangles them, and lists each
  class twice (`C` and `F12O.C`). [open]
- **unread-formal-stale-argument** (found 2026-12-08 by the sprint #155
  agent on 3b1f0317; soundness, reproduced): at -Osize `callers` renders
  `let r5 = emeta.km(r4, arg0)` where the source passes `K.self`. km's
  body is `add x0, x1, #7; ret` and never reads x0, so the caller leaves
  anym's result there (lab: `call x0=r@0xa90 x1=arg0`), and the layout
  from km's signature shows it as the metatype. The stale-register class
  of PRODUCTION-READINESS's `viaInout` entry: a formal the in-image
  callee provably never reads should render `?`. Also -Osize
  `ignoresMiddle(arg0, arg1, arg0)` where x1 is stale. DEAD END
  2026-12-08 on 9c35e451: blanking every word whose register km's
  `mayReadRegisters` excludes broke 153 test expectations and turned 377
  true structured lines into `?` in 50 fixtures. `mayReadRegisters`
  leaves out a register the callee hands back unread: `observe` is
  `ret`, so `observe(7)` returns 7 yet "never reads" x0. The fix needs a
  must-write fact (the callee writes the register on every path before
  any exit, call or read), which the summary does not have. The patch,
  fixture and test are parked in the session scratchpad. [open; fixture
  `agents/sprint155/emeta.swift`]

- **weak-init-returned-destination** (same agent, #157; completeness):
  `swift_unknownObjectWeakInit(&result, arg0)` returns its destination,
  so -O `makeWS`'s following `mem64[x0 + 0x8] = arg1` is `result.k =
  arg1`, the contract adea5765 gave the copy witness. `Box.deinit` also
  hides `outlined destroy of weak Swift.Optional<Swift.AnyObject>`, so
  one of three weak destroys is missing from the render. [open,
  `agents/sprint155/uweak.swift`]

- **weak-slot-declines** (found 2026-12-08 by the sprint #148-#153
  agent on 3b1f0317; completeness): `W.x.setter` at -O/-Osize reads
  `swift_weakAssign(&self.x, ?)` though newValue is x0; `S.x.getter`'s
  tail call `b swift_weakLoadStrong` renders without `return`; an
  outlined copy of a struct with a weak field takes `(?, …)`; the
  -Osize value witnesses lose x0/x1 across `OUTLINED_FUNCTION_9`, which
  keeps them; -Onone `destroy value witness for S` reads
  `swift_weakDestroy(?)`. [open, fixture `agents/sprint147/weakf.swift`]

- **select-after-catch-declines** (same source; completeness): -O
  `do { return try provider() } catch { return -1 }` (`cbz x21; …; mov
  x0, #-1; ret`) renders `return ?`, where -Onone recovers `(error !=
  nil) ? -1 : r0`. [open, `agents/sprint147/trapf.swift`]

- **simd-lane-declines** (found 2026-12-08 by the sprint #145 agent on
  3b1f0317; completeness): a callee's `ld1 {v8.d}[1], [x0]` (upper lane
  only) is not read as preserving d8, so `sinkD(?)` where -2.0 is
  provable; and the tracer drops the whole register on the caller's own
  lane insert (`fmov d8, #1.5; mov v8.d[1], x10; fmov d0, d8` reads
  `sinkD(?)`, ValueTracking.swift's `vectorIndex` clobber). A fix keeps
  the upper lane unknown and never restores zero upper bits. [open,
  fixtures `agents/sprint145/lane.s`, `upper.s`]

- **merged-body-type-names** (found 2026-12-08 while building sprint
  #142, on adea5765; soundness): a `merged` (`Tm`) body is named after
  the original LLVM kept, and every other original enters it too, yet
  names derived from its printed parameter types render as proven. In
  `m.swift` (`useP(any P)`, `useR(any R)`, identical bodies, -O),
  `useR` is `b useP`, `useP` is `b useP…Tm`, and the Tm body reads
  `return M.P requirement 0 (method) witness for arg0()`, false when
  entered from useR (it calls R.r). [fixed 2026-12-08, see fixed.md;
  thunk-target-type-names below stays open]

- **thunk-target-type-names** (same source; soundness question for the
  owner): a function LLVM turned into a one-instruction thunk to a body
  of another signature (`readB(B)` is `b readA`) renders `return
  Sh.readA(arg0)`, and readA's own render (`arg0.foo`, `arg0 ==
  Sh.EA.green`, `arg0.ab`) is true for readA but not for the readB
  entry. Each line is literally true of its own function; a thunk whose
  parameter types differ from its target's could say so instead of
  reading as a typed call. [open, `m142/sh.swift` at -O]

- **existential-destroy-helper-tails** (found 2026-12-08 by the sprint
  #146 agent on 3b1f0317; completeness): at -O and -Osize
  `___swift_destroy_boxed_opaque_existential_1`'s inline branch (`ldr x2,
  [vwt, #8]; br x2`) renders `indirect_jump(?)` where -Onone names the
  destroy value witness, and its boxed branch's tail call to
  `swift_release(box)` reads as a bare `return`. [open, fixture
  `agents/sprint146/ex.swift`]

- **catch-cast-target-unnamed** (found 2026-12-08 by the sprint #143
  agent on adea5765; completeness): a catch's `swift_dynamicCast` target
  loaded by `adrp/add x3` renders bare `0x4080`, though the symbol table
  names it (`_$s13catchdispatch1EON`, the metadata for
  `catchdispatch.E`); a target reached through an accessor is named.
  The sprint #146 agent saw the same for project-call arguments
  (`__swift_project_boxed_opaque_existential_1(local_78, 0x40d8)`, the
  exported `$s2ex5LargeVN`).
  [open, fixture `agents/sprint143/catchdispatch.swift`]

- **catch-case-untied** (same source; completeness): the case byte read
  back from the cast's destination renders as raw `w8` (`if (w8 == 1)`)
  instead of `E.b`, and -O's branchless typed dispatch (`cinc; csel`)
  renders one `mark(?)`. A rethrow at -O falls into a `ret` shared with
  success and shows no `throw`, while -Osize shows `throw ?`. [open]

- **existential-spec-witness-unnamed** (found 2026-12-08 by the sprint
  #140 agent on adea5765; completeness): at -O and -Osize an
  `Existential To Protocol Constrained Generic` specialization calls its
  witness (`mov x3, x2; ldr x8, [x3, #8]; blr x8`) and renders
  `indirect_call(?, recovered_args: [5, 6, …])`, while the plain generic
  `runG<T: P>` of the same shape names `wit.P requirement 0 (method)
  witness for A`. [open, fixture `agents/sprint140/wit.swift`, runQ spec
  at 0xb94]

- **filter-dependent-icf-render** (same source; determinism of output
  across filters): in wit-Osize the ICF-folded `sub_9a0` (`mov w0,
  #0xa; ret`) renders `return // x0 = 10` under `-f runG` and `return
  10` under `-f 'wit.run('` and unfiltered. Both are true, but the same
  function's render depends on the filter. [open, same fixture]

- **boxed-existential-project-metadata** (same source; completeness): at
  -Onone `__swift_project_boxed_opaque_existential_1` renders `args(arg0,
  ?)` though x1 is `[arg0 + 24]`, the existential's metadata. [open]

- **optional-two-register-return** (found 2026-12-08 by the sprint
  #139 agent on adea5765; completeness): a function returning `Int?`
  (payload in x0, tag in w1) renders `return ?` even when both edges are
  proven: -O `try? provider(x)` sets x0=0, w1=1 on the error edge and
  x0=result, w1=0 on the other, and `x < 0 ? nil : x` declines the same
  way. At -O a single-register `AnyObject?` merged from a call result
  and 0 also reads `exit (nothing known)`. [open, fixture
  `agents/sprint139/tryopt.swift`]

- **osize-outlined-epilogue-bare-return** (same source; diagnostics):
  at -Osize, an epilogue tail-called as `b _OUTLINED_FUNCTION_3` (only
  `ldp; add sp; ret`) renders as `OUTLINED_FUNCTION_3()` and a bare
  `return` in a function that returns `Int?`, which reads as a Void
  return where the sibling functions say `return ?`; `--pseudo` shows
  no return at all. `OUTLINED_FUNCTION_2` (`mov x0, x21; b
  swift_errorRelease`) is not read as the error release. [open, same
  fixture, tryPlain and tryFlat]

- **waitall-resume-error-branch** (found 2026-12-08 by the sprint #135
  agent on adea5765; completeness): in the OS libswift_Concurrency
  (dyld cache), `awaitAllRemainingTasks`' second resume (`str x20,
  [x22, #0x40]; cbz x20`) renders only `await hop_to_executor(generic)`,
  dropping the choice between the error and success continuations.
  [open, renders in the scratchpad `agents/sprint135/out/sys-*.txt`]

- **async-tail-call-join-no-await** (same source; completeness): at -O
  with a macOS 14 target, a tail call to `awaitAllRemainingTasks
  (bodyError:)` reached from two paths that store different resume
  parents (`throwingDiscard`, `b` at the join) carries no `await=` and
  renders as a plain call; the single-path site in the same image does
  get it. [open, fixture `agents/sprint135/gwa.swift`, gwa14-O]

- **lab-no-image-path** (same source; diagnostics): `swiftdc lab` takes
  no `--image-path`, so a dyld-cache image cannot be inspected per
  instruction. [open]

- **sprint-134-spilled-destination** (found 2026-12-08 by the sprint
  #134 agent on 17dbfc33; completeness): at -Onone a generic function
  that spills x8 before its copy witness loses the destination:
  `initializeWithCopy(?, buffer1)`, and a copy of a local into the
  result (`copyLocal`) ends `return ?`. Remainder of sprint #134.
  [open, agent probe `agents/sprint134/witcopy.swift`]

- **witness-tail-call-unresolved** (same source; completeness): at -O a
  tail call through a value witness (`br x9` after loading it from the
  value-witness table) renders as an unresolved indirect branch, and a
  closure's metadata argument in x2 is not seeded. [open, reported by
  the agent, not reduced]

- **passthrough-register-arity** (found 2026-12-08 by the sprint #137
  agent on 17dbfc33; completeness): at -O1/-O2 a C wrapper `my_log(fmt,
  ...)` that hands x0 unchanged to `vprintf` gets entry `none`,
  `body-reads(0)`, so its callers render `my_log(…)` and its own call
  `vprintf(?, sp)`. The register summary does not count a register the
  body passes on untouched to a callee of known arity. [open, reported
  by the agent, fixture `agents/sprint137/vtail.m`]

- **entry-v-registers-unseeded** (same source; completeness): a C
  function's entry seeds no v registers, so a double it forwards into a
  format tail (`snprintf`, `NSLog` storing d0 at sp+8) renders `?`.
  [open, reported by the agent]

- **objc-struct-argument-declines** (found 2026-12-08 by the sprint
  #133 agent on 8dd656eb; completeness): a struct argument of an ObjC
  send always renders `?` (`h:?`, `m:?`), even when both words are
  known constants (H = {8.5, 9.5} stored at [sp]). [open, reported by
  the agent]

- **c-return-line-inconsistent** (same source; diagnostics): C `_m7`
  (-O1) ends `return // d0 = ?`, while `_h7` and `_f6`, which also
  return 0.0 through `movi v0`, show no return line. Not wrong, but the
  same exit reads two ways. [open, reported by the agent]

- **icf-tail-reads-as-call** (found 2026-12-08 by the sprint #131 agent
  on 8dd656eb; diagnostics): a folded async funclet whose body is one
  `b` to another function's identical funclet renders as `(2) suspend
  resume partial function for GNO.forAwaitSum()`: `sub_20b0`, shared by
  `throwingNext` and `whileLetNext` TY1_, reads as a call into an
  unrelated third function. The target is true; the reading is not.
  [open, reported by the agent, fixture `agents/sprint131/groupnext.swift`]

- **funclet-ordinal-mismatch** (same source; diagnostics): a funclet's
  `(n)` ordinal disagrees with its `resume #m` comment: the outer
  `throwingNext` is headed "(3)" with "resume #2", and its closure's
  "(3)"@0x16f4 says "resume #4" and "(4)"@0x1754 "resume #3". [open,
  reported by the agent]

- **async-accumulator-stores-hidden** (same source; completeness): at
  -O, `forAwaitSum`'s `str x8, [x22, #0x88]` and `whileLetNext`'s `str
  x8, [x22, #0x38]` (the loop accumulators in the async context) and
  their `b.vs` traps do not appear in the structured render, so `s +=
  v` is missing; -Osize shows `mem64[x22 + 0x88] = x8`. Possibly the
  context-spill hiding. [open, reported by the agent, not reproduced]

- **osize-group-await-missing** (same source; completeness): at -Osize
  no funclet parent is recovered for the group functions, so the
  `next(isolation:)` calls render without `await`. [open, reported by
  the agent]

- **generic-params-dropped-in-where** (found 2026-12-08 during sprint
  #130, on 8dd656eb; correctness of names): a name whose generic context
  has two parameters and a where clause loses the parameter list. On
  condwitness.swift (-Onone, -O), `Pair<T, U>: P where T: Q, U: R`'s
  witness reads `conformance < where A: CondWitness.Q, B:
  CondWitness.R> CondWitness.Pair<A, B>` and its extension method
  `CondWitness.Pair< where A: …, B: …>.p()`; the one-parameter Wrap
  reads `<A where A: CondWitness.Q>`. `xcrun swift-demangle` prints the
  same names: the mangling (`…R_rlE`) leaves the parameter count out
  when the parameters are the extended type's, and the upstream printer
  then lists none. [checked 2026-12-08: upstream printing, no swiftdc
  defect; a readability gap only]

- **outlined-copy-other-storage** (remainder of sprint #112, 2026-12-07;
  completeness): an outlined copy renders as its assignment only from a
  field of self into the indirect result. Copies into a frame local,
  through an argument pointer, and the merged `Tm` helpers stay bare
  `outlined init with copy of T(…)` calls. A helper whose type is a
  field's first member (`First.C.firstE()` in outlinedcopy.swift) must
  keep declining. [open, reproduced by the sprint #112 agent on
  9ba98aab]

- **merged-spec-keypath-lost** (Ghidra re-score 2026-12-07 at
  f5d702d3; bisected with saved binaries to 9ac22ee2, "Seed a merged
  generic specialization from its first original"). In the corpus's
  wrappers obs_Osize.dylib, `merged generic specialization <Swift.Int,
  ()> of obs.Model.withMutation<A, B>(keyPath:_:)` (0xcbc) passed the
  key path as `ObservationRegistrar.withMutation(of:keyPath:_:)(local_48,
  arg0, ?)`, true by the assembly (`mov x24, x0` … `mov x1, x24`), and
  now passes `?`. A completeness regression, no wrong value. Status:
  open, reproduced at f5d702d3.
- **audit-invariants** (owner request 2026-12-07, idea from redec's
  `audit.rs`, github.com/Componentopierce/redec, MIT, x86 only). A
  whole-image self-check that counts violations of invariants true of
  every target, so a whole-app run catches silently dropped code without
  a fixture: each `bl`/`blr` site of a function appears as exactly one
  call in its rendered body (or is hidden by a named noise rule); every
  basic block is placed by the structurer; no branch is left as a raw
  conditional jump when its flags are modelled; switch tables bounded by
  a proven compare, not by their contents. Proposed as probe claims
  (`--probe-summary` already counts declines and limits), each with a
  fixture that breaks it. Completeness and diagnostics. Status: not
  started, not reproduced.
- **sprint-144-heap-release** (sprint #144 agent, 2026-12-08, 4a67aa26):
  a heap object's release stays hidden as bookkeeping even when it can
  be the last and run a side-effecting deinit: -Onone stackrelease.swift
  `scoped()` reads `note(1)`, `__allocating_init`, `touch(r0)`,
  `note(3)`, the deinit's `note(2)` hidden in a `swift_release`. The
  caller cannot prove the release is the last (the callee may retain).
  A missing effect, not a wrong one; any fix needs a rule for when a
  release can run a deinit. Status: open.
- **c-tail-call-return** (sprint #129 agent, 2026-12-08, e0b11b39): a
  Swift -O/-Osize tail call to a C function (`b stub`) renders `rec_f(…)`
  with no `return`, where -Onone's `bl; ret` renders `return rec_f(…)`;
  the same for SDK callees. `scalarTailReturnSites` (~8436) wants a Swift
  callee with a proven result type. An omission. Status: open.
- **cfstring-optional-entry-seeds** (sprint #129 agent, 2026-12-08,
  e0b11b39): `r1(_ s: CFString, _ x: Int) -> CFString?` and `swSub` get
  `entry none`, while `cfp(CFString, Int) -> Int` is seeded. Not root
  caused. Status: open. The sprint #202 agent reproduced it 2026-12-09
  on fb96c2b3 with a single plain CFStringRef parameter: cConsumeCF,
  cConsumeCFThenUse and uPassRetained get `entry none` at -Onone and -O,
  so the retain at libCaller.Onone 0xb3c reads `args(?)` (scratchpad
  agents/sprint202).
- **unknown-x0-diagnostics** (sprint #129 agent, 2026-12-08): an unknown
  x0 reads "no statement recovered" in one function and `return // x0 =
  ?` in another; `rec_m` (returns `long`) claims `d0 = ?`. Status: open.
- **evolution-setter-witness-value** (sprint #122 agent, 2026-12-08,
  e0b11b39): in a library-evolution build the named generic witness path
  drops a setter's new value. `setW` renders `R.w.setter witness for
  A(self: arg0, …)` although `mov w0, #9` precedes the `blr`; the
  index fallback shows the 9. Likely cause: the signature `R.w.setter :
  Swift.Int` has no parameter list. An omission, nothing invented.
  Reproduced on the agent's fixture only. Status: open.
- **witness-init-label** (sprint #122 agent, 2026-12-08, e0b11b39):
  cosmetic. The index fallback labels an init `R requirement 2 (init,
  static)` (its flags have the instance bit clear) while the named path
  prints `R.init(seed:)`. Accurate to the flags. Status: open.
- **coro-null-allocator-sp** (sprint #141 agent, 2026-12-08, 4a67aa26):
  with `-enable-arm64-corocc`, a coroutine ramp entered with x23 = 0
  returns without restoring sp (`cbz x23; …; ldp x29, x30, [x29];
  ret`); swiftdc models sp as unchanged across the call. The callers
  seen address locals through x29, so no wrong render was found. Not
  reproduced. Status: open.
- **sprint-116-onone** (sprint #116 agent, 2026-12-06, 90d98d45; seen
  again on my fixture at d52abb7e): at -Onone `either<T>` (two copy
  sites, one per branch) reads `return ?`; `afterCheck`'s error-edge
  ret is `machine_return() /* unresolved */` instead of `throw ?`; the
  agent's `make` exit after a `memcpy(&result, …)` is unresolved (x21
  reloaded from a spill across the call). At -Osize the copy is outlined
  and every exit stays unresolved. Declines. Status: open.
- **runtime-cast-target-stripped** (found 2026-12-06 on ee0a60b1 while
  fixing generic-metatype-cast-loses-arguments). A declined runtime cast
  loses its target argument in the rendered call: the display strip
  removes trailing metadata as generic plumbing even from a runtime
  function of fixed arity. `libCastTargets.dylib` renders
  `swift_dynamicCastClass(arg0)`, and `libGenericMetatypeCast.O.dylib`
  `swift_dynamicCastMetatype(arg0)`, where the listing holds the second
  argument. An omission, no wrong value. Status: open.
- **await-join-kept-bool** (sprint #111 remainder, 2026-12-06, on
  de35facb). A Bool kept across the first await of a join is
  spilled with `strb` into the own context, which the tracer does not
  seed as a slot, so `diamondBool`'s resumes in
  `libAwaitDiamond.opt.dylib` stay `return ?`. A decline. Status: open.
- **sprint-112-declines** (sprint #112 agent, 2026-12-06, 9ba98aab;
  the first reproduced by the agent in render and lab, none by me):
  an indirect formal is not seeded at entry (`Wrap<Int>` by value, a
  setter's new value, `Box.init`'s `e`), so an outlined copy's source
  reads `?`; -Osize `Box.init(e:fat:pay:)` ends in `sub_235c()`, an
  epilogue fragment at an address two `OUTLINED_FUNCTION` symbols
  share, with no `return self`; -Osize fragments that tail-call retain
  or release print as statements; `Ctl.W2.e.getter`, a branch to a
  folded address, renders `sub_d94(…)` with no return; lab lists
  `x8=self[16]` among the inputs of `outlined destroy` where x8 is a
  just-stored 7 (lab only). None proven wrong. In `agents/sprint112/`.
  Status: open.
- **sprint-113-declines** (sprint #113 agent, 2026-12-06, 9ba98aab):
  -Onone `callI32` prints `if (w8 == 0)` where w8 is the tag minus one
  (more data for `onone-optional-test-same-register-name`); -Osize
  `switchG`'s byte-offset jump table is an unresolved `indirect_jump(?)`;
  enum results are `return ?` beside the Optional ones; `ifLetRef` is
  `return ?` though its condition is `(arg0 == 0)`; `getEnumTag value
  witness for R113.E` prints `if (w8 == 0) { return } else { return }`.
  None proven wrong. Status: open.
- **metatype-argument-dropped-from-call** (sprint #114 agent,
  2026-12-06, 9ba98aab; reproduced by the agent): a call that passes an
  in-image generic type's metadata to a one-formal function prints
  `Repro.sink()`, and `sink(PlainS.self)` prints `sink(0x8780)` though
  the address has the symbol `type metadata for Repro.PlainS`. An
  argument shown as absent: check whether it should read `?`. Status:
  open.
- **sprint-114-declines** (sprint #114 agent, 2026-12-06, 9ba98aab):
  a signatureless accessor's `return` depends on the `-f` filter
  (`callerProvenResults`); `swift_dynamicCastClass(arg0)` loses its
  class operand to the same trailing strip; -O `isArr` renders the
  Array accessor's key `?` though x19 holds T across an outlined copy
  that restores it; -Onone and -O disagree on the `SPQ` accessor body.
  None wrong. Status: open.
- **shared-thunk-await-unmarked** (sprint #111 agent, 2026-12-06,
  eb8ed955): an await whose resume is a shared thunk prints as a plain
  call with no `await` and no binding (`subAB` resume #1: `second()`).
  Completeness. Status: open.
- **zero-check-register-beside-named-value** (sprint #111 agent,
  2026-12-06, eb8ed955): `divAB` at -O reads `if (x8 == 0)` while the
  next line names the same value `awaited2`. Completeness. Status:
  open.
- **metadata-accessor-bare-address** (sprint #110 agent, 2026-12-06,
  eb8ed955): a class metadata accessor (`adrp/add x0; bl objc_opt_self;
  mov x1, #0; ret`) renders the bare statement `0x81c0` with no
  `return`. Not wrong. Status: open.
- **onone-optional-test-same-register-name** (sprint #109 agent,
  2026-12-06, eb8ed955; reproduced by the agent, not by me): at -Onone a
  function that tests an Optional scalar's tag twice (`takeF32`,
  `takeF64`, `takeI64`, `takeH16` in `agents/sprint109/repro.swift`)
  renders `if (w8 == 0) { if (w8 != 0) { … } }`. Each `w8` is a
  different reloaded stack byte, so the nested conditions read as
  contradictory. No arm was proven wrong. Status: open, soundness of
  the reading to check.
- **merged-specialization-leading-arguments-dropped** (sprint #109
  agent, 2026-12-06, eb8ed955; reproduced by the agent): -O `callLate`
  calls a merged signature specialization with x0=1, x1=7, w2=0x3e00,
  x3=9 and renders `late(?, ?, 0x3e00, 9)`: the two known leading
  values are declined and the last two kept. Not wrong. Status: open,
  cause not looked at.
- **optional-scalar-result-declined** (sprint #109 agent, 2026-12-06,
  eb8ed955): no Optional scalar result renders (`constSomeF32`,
  `makeF32`: `return ?`). Completeness. Status: open.
- **shared-resume-funclet-header** (what the shared-resume-funclet-slots fix left; 2026-12-06, `libSharedResume.opt.dylib`). A resume funclet another function's thunk branches into still carries the header `entered when the await in 0x… returns` for its own chain alone, and its chain's last await still binds a name (`let awaited3 = await echo(?)`) nothing reads. Diagnostics: the header should name the other way in.
- **two-word-result-other-callees** (what the signatureless-two-word-result fix left; 2026-12-06, measured on the release build before it was narrowed). A stripped callee (`sub_…`), a Swift callee with no signature and an outlined fragment whose callers read x1 still print x0 as the whole call: `swift_unexpectedError(r0, …)` with `r0 = sub_3844(…)` in `libF3Errors.Osize.dylib`, where the callee returns a box in x0 and a value pointer in x1. Covering them all changed 631 structured lines in 37 inputs, some for the worse (a String getter's two words stopped pairing). Also open: a caller that passes x1 straight to its next call is not counted as reading it.
- **copy-returned-dest-alias** (soundness in hand-assembled bodies only; source: sprint #108 agent, reproduced by the agent, not by the integrator; 2026-12-06 on 48b85cbb). `initializeWithCopy` returns its destination, and the tracer holds that x0 as an opaque call result. A destroy handed it after a proved copy into the result leaves `return result` over a destroyed buffer (`copyRetAliasDestroy`, and through a helper or a saved register). swiftc passes the returned x0 on (`touched<A>` at -O) but no compiled function was found that destroys through it. Proposed `fix-alias.diff` in `agents/sprint108/`: x0 after a proved result copy is the result pointer.
- **sprint-108-declines** (source: sprint #108 agent, reproduced by the agent only; 2026-12-06 on 48b85cbb). Missing renders, none wrong in compiled code: a tail-called witness in straight-line code prints no return for a function returning `A`; a merged generic function's metadata argument is not seeded (`initializeWithCopy value witness for arg2(…)`); a copy into `&result` under a dynamic allocation is not recorded at -Onone (the #96 remainder); a hand-mutated generic tuple return names `result.0` after a destroy of it.
- **sprint-107-declines** (source: sprint #107 agent, reproduced by the agent only; 2026-12-06 on 48b85cbb). Missing renders, none wrong: an await whose tail call two paths share prints as a plain call with no condition (`diamond`, -O); an awaited callee's constant argument prints `?`; a return through ResumeParent after a store through an unknown pointer prints `indirect_jump(?)`; -Onone functions with no suspension read "suspension points, if any, were not recovered".
- **sprint-106-declines** (source: sprint #106 agent, reproduced by the agent only; 2026-12-06 on 48b85cbb). Missing renders, none wrong: a thick closure whose parameter list mentions a C pointer is not taken for thick, so later formals are declined (`thickTakingC`); `Optional<@convention(c) …>`, `@convention(block)` and `@convention(thin)` formals are one word and declined with what follows; `swiftdc lab` prints `layout swift-signature(3)` where all three slots are unplaced, and no `call` values for a tail `b` in a three-instruction function.
- **module-named-as-type-entry** (source: the generic-pair-first-word fixture, 2026-12-06 at 5596eddc; reproduced, consequence not checked). In a module that has a type of its own name, a free function is taken for a method of that type: `swiftdc lab` on `GenericPair.firstOfGenericPair(Swift.Int, Swift.Int) -> Swift.Int` (module `GenericPair`, struct `GenericPair`) prints `entry swift-instance self: GenericPair seeds: … x20=self`. No wrong render was seen in that function; a body that reads x20 was not tried.
- **generic-one-field-wide-argument** (source: the generic-pair-first-word fix, 2026-12-06 at 5596eddc; not reproduced). A specialization returning a generic struct of one field (`Wrap<A>`) keeps x0 as the whole call. That is right for a one-word argument and wrong when the argument is two words (`Wrap<(Int, Int)>`). Reading the specialization's substitutions would settle both this and the several-field case.
- **string-word-as-integer** (source: sprint #105 agent; reproduced by the agent only, contrived `unsafeBitCast` source). A String result's first word passed to an `Int` parameter prints as the whole call: `sink2(r0, arg1)` with `r0 = mkString(arg0)`.
- **sprint-105-declines** (source: sprint #105 agent, reproduced by the agent only; 2026-12-06 on 8bfe09ea). Missing renders, none wrong: a stray `?` after a String `self` at -Onone (`Swift.String.isEmpty.getter(mkString(arg0), ?)`); a `mkChar(arg0)` call with no statement at -O; a getter call site named `sub_a30` at -O; a return lost behind an outlined epilogue at -Osize (`OUTLINED_FUNCTION_2()`).
- **async-let-renders** (source: sprint #103 agent, reproduced by the agent only; 2026-12-06 on 5596eddc). Missing or odd, none wrong: `await swift_asyncLet_finish()` with no arguments and no x20 test at -O; resume headers numbered differently from their comments; a closure resume's name cut at `@Sendable ()`; a folded async function pointer printed as a raw address at -Osize; three arguments printed for a four-register get.
- **generic-method-witness-unnamed** (source: sprint #104 agent, reproduced by the agent only; 2026-12-06 on 51bfce40). A generic method of a non-generic class names no witness: `NG.put<A>(inout A, A)` at -O renders `indirect_call(?…)` for `destroy` and the tail `initializeWithCopy`.
- **thin-clone-float-formal** (source: sprint #94, remainder; 2026-12-05 at ed3d3fbe). `function signature specialization <Arg[1] = Owned To Guaranteed> of ThinSelf.Node.mixed(Swift.Double) -> Swift.Int` in `libThinSelf.O.dylib` has its self seeded in x0 and still ends `return ?` after the `Int(d)` range checks; true is `Int(d) &+ weight`. Reproduced: `disasm Fixtures/Sample/libThinSelf.O.dylib --structured`. The sprint's agent also reported that the call `Node.mixed(r0)` in `drive` omits its Double argument: not checked by the integrator. Completeness.

- **async-completion-osize-onone** (source: sprints #228 and #229, remainder; 2026-12-05 at 00f09eaf). The completion block of an imported-async send is named at -O (four sends in `libObjCAsyncCompletion.O.dylib`) and for two of them at -Onone, and never at -Osize; `run:completionHandler:` and `scale:completion:` keep `?` at every level. The `await` prefix is proven at -O only. Reproduced: `disasm Fixtures/Sample/libObjCAsyncCompletion.Osize.dylib --structured` prints `[? fetch:? completion:?]` with no `await`. Completeness, never a wrong render.

- pair-binding-unused: `-[FWBox localStoreBetween:]` in `libObjCPairForward.O1.dylib` (`stp x0, x1, [sp]; str x19, [x20, #0x20]; mov x2, sp; bl objc_msgSend$take:`) prints `let r0 = [self pairFrom:arg0]` and never uses `r0`: the stale second member in the stub send's `_cmd` slot counts as a use. Not wrong, but the binding promises a use. Source: the escaped-local fold-in, 2026-12-05, seen with the 4ee87465 binary. The local rule also declines there because any write ends its scan; an ivar write cannot change the local, so that decline is conservative. [open, reproduced]

- entry-snapshot-name: a by-value self's entry field prints as `entry_self_<offset>` (`let entry_self_8 = self.second`), where the field's own name would read better (`entry_second`). Source: the s06-1 fold-in, 2026-12-05. Evidence: `SnapshotLedger.total(_:)` in `libARCValueSelf.O.dylib`. Cosmetic; the value renderer has the offset and not the binding. [open, seen on the s06-1 commit]
- entry-snapshot-other-fields: only whole-word `Int`/`UInt` fields of a by-value self keep their entry value across a call. A `Double`, `Bool` or narrower field in its own register is still forgotten, so a method computing from one after a call reads `return ?`. Source: the s06-1 fold-in, 2026-12-05. [open, not reproduced: read from `wordIntegerFieldOffsetsInRegisters`]

Noticed while doing other work. Each says how it was found and whether it
was reproduced.

- super-init-arc-stack-arguments (what sprint #120 left): at ARC -O0 a super send with an argument is not adopted: `-[SISub initWithX:]` reads `let r0 = [super initWithX:?]`, a raw `mem64[x9 + 0x8] = arg0` and `return r0` (objc_super_local.m), and `initViaLocal:` the same. Codex reports the send passes a separate frame address, so its stack arguments are not proven safe; the integrator has not looked at the mechanism. `initWithObj:` also keeps a raw `objc_storeStrong((r0 + 16), arg0)` for the own-ivar store. [open, reproduced 2026-12-05 at 47c7ce3b plus the strong-store change]
- c-callee-unproven-tail: a call to a one-argument static C function that itself calls a variadic import prints an unproven tail: `consume(?, …)` for `consume(id)` whose body is `NSLog(@"%@", value)` (objc_super_local.m, MRC -O0, -O1 and -Os, ARC -O1 and -Os). The body writes NSLog's stack argument at its own `sp`, below its entry sp, so it takes no stack argument; the marker says the count is unproven, which is a lost proof and not a false argument. `mayTakeStackArguments` is the place to look (`frameReachPoints` closed over calls). Source: seen while integrating the super init patches. [fixed for the Foundation NSLog import on 2026-12-05, see fixed.md; open for any other variadic import (`printf`, `os_log` helpers), not reproduced for those]
- tuple-receiver-element (what sprint #93 left): a method on a struct with a tuple field does not name the tuple's elements in its receiver registers. `T.method(_ k: Int)` returns `pair.0 &+ k &+ 129` and reads `return ?` at -Onone, -O and -Osize (tuplefield.swift). The `.selfFieldValue` renderer names a field by its offset, so a register that is only `pair.0` would print `self.pair`; it needs an element path first. Source: the sprint #93 agent; the integrator saw the render. [open, reproduced 2026-12-05 at ae1f61d6]
- tuple-struct-first-six-registers: `sThenInts_WithTuple(_ p0: WithTuple, _ p1: Int, _ p2: Int, _ p3: Int)` in structfamily.swift still reads `return ?` at -O after sprint #93, while `intsThenS_WithTuple` (the struct last) reads its whole expression. The body starts `sxth x8, w0; add x8, x8, w0, sxth #1`. Source: the sprint #93 blast radius. [open, reproduced 2026-12-05 at ae1f61d6, cause not investigated]
- tuple-setter-byte-range: `T.pair.setter` prints `self.pair[0..<8] = …` for the store of `pair.0`. Source: the sprint #93 agent. [open, not reproduced by the integrator]
- osize-outlined-tail-no-return: `labelled(_ l: L, _ k: Int)` at -Osize ends `sub_1c20()` with no `return` (tuplefield.swift): the result comes from an outlined tail. Source: the sprint #93 agent; the integrator saw the render. [open, reproduced 2026-12-05 at ae1f61d6]

- typed-await-hop: a typed-throws await followed by an executor hop names its result nowhere. `libTypedThrowsAwait.opt.dylib`, `useCode`: the resume stores x0 to its context at +0x18 before `cbz x20`, hops, and both continuations read the slot, so they print `onValue(?)` and `onError(?)`. Needs a per-outcome proof of a context slot across the hop, which `asyncChainSlots` declines for a callee that is not a leaf. Sprint E09-a covered the no-hop shape only. [open, reproduced 2026-12-04 over c6cf40d4 with the E09-a change applied]
- typed-await-error-payload: on the thrown edge of a typed-throws await the error's word reads `?`: `onError(?)` for `onError(error.raw + 1000)`. Fixture typedawaitedge.swift, `useCode`, -Onone and -O. Naming it is sprint E03-c (row 241). [open, reproduced 2026-12-04 with the E09-a change applied]
- typed-await-osize: at -Osize the same fixture's entries lose their suspension to an outlined body, so every function reads "no suspension point" over an `OUTLINED_FUNCTION` call and its resume reads `if (x20 == 0)`. The header is fixed (fixed.md, 2026-12-05); the outlined await is the OSIZEASYNC item above. Fixture `libTypedAwaitEdge.Osize.dylib`. [open, reproduced 2026-12-04]
- await-shared-resume-name: when two awaits resume into one funclet neither result is named. In awaitselfresume.swift at -O, `sumLoop`'s entry prints `await AwaitSelfResume.g(?)` where it printed `let awaited1 = await …` before the s03-2 fix made the funclet's own await a second issuer. A decline, not a wrong render: both awaits call `g` with one result type, so a shared name could be proven. Source: the s03-2 blast radius. [open, reproduced 2026-12-04 on bb53f307]
- va-arg-body: the body of a C variadic loses its reads. `_vsum` in vastartcallee.c at -O2 (`for (i < n) s += va_arg(ap, int)`) renders `do { } while (w0 != 0)` and a bare `return`: the loads through the saved `va_list` pointer and the sum are not printed. Omitted code, no wrong value. Source: the s16-1 agent, checked by the integrator. [open, reproduced 2026-12-04 on 585e8219]
- va-stack-values: a variadic call's stacked arguments are not named (`vsum(3, …)` for `vsum(3, 10, 20, 30)`), though the call site holds 10, 20 and 30 at `[sp]`. A decline: the callee's `va_arg` loop does not prove how many words it takes. A note beside the call listing the outgoing stack words would be sound; positional arguments would not. Source: the s16-1 fix. [open, reproduced 2026-12-04 on 585e8219]
- escaped-local-store: a value stored to a local whose address is then passed on is not printed. `long v = x + 5; [self take:&v];` reads `[self take:local_18]` alone at -O0 and -O1, so the `x + 5` is omitted, and `long v = [self one:x]; [self take:&v];` prints the send and then `[self take:local_28]` with no link. The same for a two-word result (`local:` and `localSend:` in objcpairforward.m), which is what is left of sprint #245 once sprint #92 lands. Nothing wrong is printed. No store to a frame slot is printed today (`local_18` names the slot's address), so this is a new statement kind that would reach every Swift inout call, not a small remainder. Source: the sprint #245 agent, and a scratch probe by the integrator. First cut tried 2026-12-05 on 3ad66554 (patch kept in `work/esc/try1.patch`, not landed): a frame store that starts exactly at a slot some printed call argument names is shown as `mem64[local_18] = (arg0 + 5)`, and the pair as `mem128[local_30] = r0`. It works on the probe and on `localSend:` at -O1 and -Os, and changes 1,390 structured lines in 249 fixtures. About 1,220 are new store lines (56 store one local's address into another, about 150 store a raw register); about 170 are side effects in functions that gain their first statement (66 lose "no statement recovered", string interpolation internals appear, results get bound). At -O0 only the first word of a pair is at the slot, so the second store stays unprinted. Before it can land: decide whether a raw-register value is shown, keep the interpolation idiom intact, and account for each side effect. [open, reproduced 2026-12-05 at 73d0697f; first cut measured 2026-12-05] Part fixed 2026-12-05 (see fixed.md): a whole two-word send result stored by one `stp` at -O1 and -Os, in a body with no branch, when the very next call takes the slot. -O0 (two `str` in a row) followed the same day. Still open: one-word results, computed values, a C consumer, bodies with branches.
- enum-sign: `Mode.sign(_ d: Double) -> Int` (`self == .two && d < 0 ? 3 : 4`) reads `return ?` at -O and -Osize. Fixture enumself.swift. [open, reproduced 2026-12-04 at e034006e]
- enum-mutating-onone: a mutating enum method at -Onone stores through a raw register, `mem8[x9] = ((arg0 <= 0) ? 2 : 1)`, where -O prints `mem8[x20]`. Fixture enumself.swift, `Mode.advance`. [open, reproduced 2026-12-04 at e034006e]
- enum-setter-onone: a nonmutating setter at -Onone reads `mem64[x9] = x8`, both raw registers. Fixture enumself.swift, `Mode.level.setter`. [open, reproduced 2026-12-04 at e034006e]
- wordenum-constant: a one-word payload enum constant other than the null word prints as its raw word at a call site, and a payload enum result is `return ?`. Fixture wordenum.swift. [open, reproduced 2026-12-04 at 8b3a460f]
- lazywt-condition: the -Onone lazy witness accessor's condition reads `if (x8 == 0)`, a raw register, where the analysis knows `[cache] != 0`. [open, reproduced 2026-12-04 at e034006e; still there after the LAZYWT store fix]
- witness-table-ranges: `witnessTables` and `protocolDescriptorSymbols` build their symbol ranges without the `.sect` check `sectionAddress` applies, so an absolute symbol could truncate a table, and a `WP` table that is the last symbol is dropped. [open, read from code by an index agent 2026-12-04, not reproduced]
- funclet-rebuild-flag: `attachingAsyncFunclet` rebuilds a function without copying `callerProvenResult`, unlike the four other rebuild helpers. Harmless while every caller runs it before analysis. [latent, read from code 2026-12-04, not reproduced]
- streaming-s16-2-lead: the streaming whole-image path calls `CalleeRegisterFacts.finish` without `projecting:` while the array paths pass it. A possible cause of s16-2. [lead, read from code 2026-12-04, not reproduced]
- entry-prefix-lead: an index agent reported that a class method loses every formal after one unprovable formal. [checked 2026-12-04 at 28c48728: not reproduced, `Meter.lead` and `Meter.before` both seed arg0]
- specialization-substitution: a generic specialization's operands stay generic. `generic specialization <serialized, EnumStore.Level> of static (extension in Swift):Swift.Comparable.<= infix(A, A) -> Swift.Bool` in `libEnumStore.O.dylib` reads `return ?` over `cmp; cset`, because nothing substitutes `Level` for `A`; `Equatable.==` specializations decline the same way. Before the operator-name fix these three read `return ((arg1 & 255) >=ᵁ (arg0 & 255))`, true, from a body read by raw register with no signature at all. Source: the blast radius of the operator-name fix. [open, reproduced 2026-12-05]
- async-chain-short-onone: at -Onone the funclet chain stops at a continuation whose resume address is stored through a reloaded context: `loopFetch` in `libAsyncLoopCount.Onone.dylib` recovers 1 of 3 resume funclets, and the other two print as funclets whose parent was not recovered. The header no longer states a total there (fixed.md, 2026-12-05, async-header-undercount). The generator agents saw the same shape in 8 of 30 generated -Onone cases, all an ObjC completion await in a branch or loop. Overlaps sprints #228 and #229. [open, reproduced 2026-12-05]
- enum-tag-sign-extended: a one-byte enum's tag of 128 or more prints as a sign-extended immediate beside named cases: `self.e = (!arg0 ? 90 : 0xff80)` over `mov w8, #0xff80; strb w8`, and `return 0xffffff80` over `mov w0, #-0x80` at -Onone. No case is misnamed. Reported by the generator agent (cases swift-enum-7-10170, swift-enum-7-10747). [open, reported 2026-12-05 against 7536b471, not reproduced by the integrator]
- objc-pointer-argument-declined: a message send's pointer argument (the address of a local) renders `?` where a C callee's renders: `[r0 tag:? keep:?]` at -O1. Reported by the generator agent on 36 of 52 generated method renders; it also saw no render show the store to the escaped local in 120 (escaped-local-store). A decline, not a wrong render. [open, reported 2026-12-05 against 7536b471, not reproduced by the integrator]
- stripped-direct-call-name: in a `strip -x` image a direct call prints `sub_fd0()` although the callee keeps its exported symbol and the function itself is headed `En7x462.make() -> En7x462.Kind`; unstripped it reads `let r0 = En7x462.make()`. Reported by the checker agent on six generated swift-enum cases at -Onone, stripped (case swift-enum-7-462: `ff0: bl _$s7En7x4624makeAA4KindOyF`). A decline. [open, reported 2026-12-05 against 7536b471, not reproduced by the integrator]
- json-typed-facts: `disasm --json` carries `arguments` but not `Instruction.callee` or `Instruction.facts`, so an outside checker reads the callee from `lab` (one process per function) and returns, stores and conditions from the `statement` string. Source: the checker agent's report. [open, not checked by the integrator]
- onone-local-address-argument: at -Onone a call that takes the address of a local prints `(?)` where c7903f8 named the local: `Sequence.contains(local_39)` and `Collection.firstIndex(of:)(local_50)` in the collections corpus, `init(local_40)` in noncopyable `boxInt`, and the name, priority buffer, closure and context of four `Task.init` / `Task.detached` calls in actors (three of the four old lists were checked right against the disassembly by the scorer). No score moved. The commit that did it is not identified. Source: the Ghidra re-score of 2026-12-05 (`Tools/ghidra-compare/scores/2026-12-05`). [open, seen in the render diff 2026-12-05 between c7903f8 and efecd5db]
- nsstring-init-return: `@nonobjc NSString.init(string:)` at strings s3 -Onone ends `return ?` where c7903f8 read `return r0`, true. Outside the scored rows. Source: the same re-score. [open, reported 2026-12-05, not checked by the integrator]
- big3-stored-byte: `big3` at frames callers -O2 reads `mem8[local_11180 + x8] = ?` where c7903f8 read `= w1`, the argument untouched since entry (`strb w1, [x9, x8]`). Source: the same re-score. [open, reported 2026-12-05, not checked by the integrator]

- `onone-closure-address-as-argument` (found by the sprint #102 agent,
  2026-12-06, on 2d8786d2; not reproduced by the integrator): in its
  -Onone reduction a `closure #1` is seeded `x0=arg0` where x0 holds an
  address. Repro in `agents/sprint102/` in the session scratchpad.
  Checked by the integrator 2026-12-06 on 51bfce40: the seed is there,
  and no wrong value is shown. The closure of `use({ $0 &* k }, x)`
  (`ldr x8, [x0]; mul x8, x1, x8; str x8, [x9]`) renders
  `mem64[&result] = x8` and `return ?`: a raw register, not a named
  argument. Status: open as a decline; the seed is unproven but nothing
  renders from it here.
- `specialized-clone-omits-propagated-function` (same source and date;
  not reproduced by the integrator): the header comment of a -O clone
  with a closure-propagated function value omits that argument. Status:
  open, unverified.

- `frozen-struct-direct-result` (found while landing sprint #97,
  2026-12-06): `makeFixed(Swift.Int) -> FrozenKit.Fixed` in
  `libFrozenKit.O` returns `n + 7` in x0 and reads `return ?`. A
  decline. Status: open, reproduced on 8bfe09ea.
- **carried-list-names-loop-invariant** (soundness; the two-entry loop is FIXED 2026-12-30 in 462c08d0, see fixed.md: `rsum` and the three `_NativeSet` functions below no longer list a register written before the loop. Open: the milder cases at the end of this entry. Original report, re-score 2026-12-30 at ab6dbc69, checked against the listing by the integrator): `// carried between passes, updates not shown: x0, x8, x9, x10, x11` in `collO.rsum` (Tools/ghidra-compare corpus, collections coll-O) names x8 and x9, written only before the loop (`11bc ldr x9, [x8, #0x10]`, `11c4 add x8, x8, #0x20`; the loop is 0x11d0 to 0x1210 and writes x0, w10, x11, x12). NOTATION.md says a listed register is written in the loop, so the line states a change that does not happen. The row went partial to wrong. Same over-listing, unscored: coll2-Osize `_NativeSet.copy()` (x9, x19 to x22 written before 0x11b8), `copyAndResize(capacity:)`, `resize(capacity:)`; all are loops rendered as `loc_…: // loop header` with gotos. Milder: collections `build` at coll-Osize and switch `inloop` at csw3 list x1 to x7, which only a call in the loop clobbers; packs `packWrap` at g -Onone lists x0, written each pass and dead at the header. [the two-entry loop fixed; the milder cases decided 2027-01-01 at d75e17b7 and left as they are: each listed register is changed in the loop (the call clobbers x0 to x18) and is live into the header under the liveness rules in LoopCarriedRegisters.swift (a jump out of the function reads x0 to x8), so the line is true as NOTATION.md now defines it. Narrowing it by leaving call clobbers out would hide a result a Swift call returns in x1 to x3 and carries round the loop, an omission where this is only an over-listing. Reproduce: corpus collections coll-Osize `build`, `// carried between passes, updates not shown: x1, x2, x3, x4, x5, x6, x7, x22, x23`]
- **carried-list-incomplete** (completeness of a disclosure; re-score 2026-12-30): the carried list has no vector registers (frames sf_O `tempAlloc`: `8a8 add.2d v4, v4, v5` inside the loop 0x890 to 0x8b0, list `x9, x10`; also sf_asan, sf_cov, sf_prof and the specialized closure), and collections `dsum` at coll-O and coll-Osize has no carried line although the sum is updated at `loc_cb0` (`cd0 add x0, x13, x0`) with nothing shown. Reported by the scorers with the instructions; not re-read by the integrator. [open, reported]
- **stranded-block-leads** (completeness; found fixing stranded-return-not-shown, 2026-12-30 at 0207e88f): (1) FIXED 2027-01-01 in d75e17b7 (fixed.md): the flat view prints the return too. (2) A trap no edge enters (`cgRun`'s `brk #0x1` handler) is not printed in a function with an `indirect_jump(?)`, though the jump may reach it; printing every such trap would also print the padding after calls that do not return. (3) A stranded `mov w0, #k; ret` case arm prints `return // x0 = ?`: the block was never traced, so the constant it loads is not shown (71 arms in libSwiftParserDiagnostics.stripped). (4) At -O0 the handlers' stores are counted, not printed (`// 7 stores not shown`). [open, reproduced]
- **receiver-absent-without-marker** (soundness by decision 6; (1) FIXED 2026-12-30 in 793f05da and (2) in beaa9b78, see fixed.md: both corpus rows print `self: ?` now; (3) FIXED 2026-12-30 in 98ad25c7; (4) FIXED 2026-12-30 in 7ed563c9: the offset prints `default argument 0`. Open: (4) as first reported the dropped offset argument, (5) `reduce`, and a `read` accessor's ramp, whose buffer is counted as a receiver word the same way a `modify`'s was. Original report, re-score 2026-12-30, the first two checked against the listing by the integrator): calls that take a receiver in x20 and print neither it nor `self: ?`. (1) collections coll-Onone `setAt`: `Swift.Array.subscript.modify(local_58, arg1)`, a coroutine ramp, receiver set at `1a48 mov x20, x0`. (2) collections coll2-Osize `dput`: the second `__RawDictionaryStorage.find<…>(arg1)` (`918 ldr x20, [sp, #0x8]`, `920 bl`); the first call in the same function prints `self: ?`. Unscored coll2-O `_NativeDictionary.setValue(_:forKey:isUnique:)` has both `find` calls bare. (3) packs `describe` at g -O, -Osize, -Onone: `G.Named requirement 0 (getter) witness for arg0()` prints an empty list where the payload is in x20 (`2e34 mov x20, x0`, `blr x8`): the marker does not fire for a witness-table call. (4) noncopyable nc -Onone `readView`: `UnsafeRawPointer.load<A>(fromByteOffset:as:)(self: ?, Swift.UInt8.self)` drops the offset, the result of `default argument 0 of load`, a call that is not shown either. (5) collections coll-Onone `sumAbove`: `reduce<A>(?, implicit closure #1 …, 0, ?)` has no `self:` label where coll2 `evens` prints one. Rows (1) and (2) went partial to wrong. (5) checked 2026-12-30 at 98ad25c7 and left as it is: the fourth value is x3, a register the tracer lost (`ac4 ldr x3, [sp, #0x20]`, generic metadata reloaded from the frame), and by name alone a `?` past the formals cannot be told from a multi-word receiver passed by position, which `String.count.getter(?, ?)` is and which `aReceiverShownByPositionOrNotDeclaredGetsNoMarkerIfPresent` pins unmarked. Counting such a `?` as no receiver marked that getter too. The fix is tracking the reloaded slot, which decision 6 defers. Also open, found while fixing (4): `readView`'s receiver is in x2 and known, and still prints `self: ?`; its result is read back from the indirect buffer (`133c ldurb w0, [x29, #-9]`) and prints `return ?`; a default argument in a call inlined into a branch condition prints its generator's full call text. [open; (5) reproduced, name-level fix a dead end; last checked 2026-12-30 at 7ed563c9]
- **async-frame-store-hidden-uncounted** (completeness, guarantee 2 of STABLE-1.0.md; the optimized builds are FIXED 2026-12-30 in 8c7a6e7a, see fixed.md: act1_O and act1_Osize `groupSum` print the store and its `= 0`. `throwingGroup` at act2_O prints its store too. Open: the -Onone builds, which store through a copy of the context (`str x8, [x9, #0xd8]`), and the -Onone frame-slot cases at the end of this entry. Original report, re-score 2026-12-30, act1_O checked by the integrator): an accumulator's store into the async frame is not printed and not counted while its add is announced. actors act1_O `closure #1 in groupSum`, funclet 3: `// traps on overflow: (x21 + x8)` for `1468 adds x8, x21, x8`, and `1470 str x8, [x22, #0x90]` appears nowhere; `swiftdc audit` reports `unexplained 0` and classes it `frame-update`. Also act1_Onone (19b0, 19b4), act1_Osize (`11fc str xzr, [x22, #0x90]`), `closure #1 in throwingGroup` at act2_O (1890) and act2_Onone (25f0, 25f4), `sumStream` at act1_Onone (30f0, 30f4, 2fb8) and act1_Osize (1ad8). Seven scored bodies stay wrong for it. `sumStream` at -O does print the shape (`mem64[x22 + 0x40] = (…)`). Related, -Onone frame slots: packs `usePack` at c -O (`90c stp x9, x10, [sp, #0x20]`, a string pair whose slot address is then stored and passed, classed as reloaded), packs `sumAny` and switch `loopSwitch` at -Onone (the slots that carry the sum round the loop), collections coll2-Onone `incPairs` (the compare `afc subs; b00 b.ge` and the count increment `b0c` are not shown and no stores line appears). [open, act1_O reproduced 2026-12-30; the rest reported]
- **trap-line-operand-raw** (reconstruction quality; re-score 2026-12-30): the overflow line names a raw register where the statement under it names the value: `// traps on overflow: (x0 - 4)` over `return (arg0 - 4)` (actors `gaFunc` at three builds, `callGA`, `mainOnly` at -Onone; wrappers `Clamped.projectedValue.getter`: `(x2 - x1)` over `return (self.hi - self.lo)`; intmath `negTrap`). `adds x0, x0, #7` prints `arg0` and `subs x0, x0, #4` prints `x0`. intmath `i8sum`, `u8sum` at -Onone print the line with no operation. Seven rows lost a correct for it. [open, reported]
- **self-marker-on-registerless-receiver** (reconstruction quality; re-score 2026-12-30): `self: ?` on a call whose receiver no register carries: wrappers pw -Onone `callSum` (`Summer` is an empty struct; c7903f8 had removed this marker), packs s3 -Osize `useKC` (x20 never set, the callee is `add x0, x0, #2; ret`). True by NOTATION.md and less than could be proven. Also `return ?` after `b swift_getAtKeyPath` in wrappers `Wrap.subscript(dynamicMember:)`, whose result is indirect. Four rows lost a correct. [open, reported]
- **audit-counts-explained-stores** (diagnostics; re-score 2026-12-30): `swiftdc audit` lists as unexplained (a) a stack block's header words though the render names `block(…)` from them (objcrt rt5 `-[U weakBlock]`: 0xcc4 invoke, 0xcb4 flags, 0xcd0 descriptor) and (b) the stack-guard save of a realigned frame (frames `aligned64` at 22 builds, frames_O2 `718 str x8, [sp, #0x58]`, reloaded at 0x72c for the compare). Both inflate the "not shown and not explained" count. [open, reported]
- **filtered-run-drops-caller-evidence** (correctness across entry points; found 2026-12-30 at f62df494): a `-f` run summarizes only the selected functions, so what callers read after calling them is not seen. libCallerProven: `disasm --structured -f _leaf` prints `return // x0 = 7` where the whole-image run prints `return 7`, and `-f _pair` prints `return // x0 = 1` where the whole-image run offers nothing for x0 because its caller reads x1 too. libAsanResult.O1 `-f sanPair` prints `return // x0 = ?`, whole image `return`. The filtered text is a weaker or different claim about the same function. [open, reproduced]
- **two-word-result-bare-return** (completeness; found 2026-12-30 at f62df494): a signatureless function whose caller reads x0 and x1 ends in a bare `return` (libAsanResult.O1 `_sanPair`) or `// no statement recovered` (libCallerProven `_pair`): a void-looking exit for a function that returns two words. The note wants a two-register form. [open, reproduced]
- **score-table-prose-stale** (docs; 2026-12-30): the per-area totals tables and example paragraphs in Tools/ghidra-compare/scores area files describe earlier dates (intmath's "drops overflow traps, 11 rows", objcrt's `[… integerValue]` example, switch's "no compressed-table decoding in C"). tally.py is the source; the prose wants one pass. Joins `stale-score-rows`. [open]
