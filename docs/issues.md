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

[ABI-SPRINTS.md](ABI-SPRINTS.md) is the ordered queue and keeps its own
status column. These are its rows that are not fixed, guarded or declined,
in queue order, as of 2026-12-04. The first plainly open sprint is #87.

- #17 L03-a: Preserve an FP barrier when counting integer pieces (soundness). Status: count fixed, unreachable until Float16 is laid out: see readiness
- #34 C01-a: Place an ordinary thick function argument as a pair (completeness). Status: placed as a two-register slot, the value itself still `?`: reproduced on compiled Swift, see readiness
- #35 E12-a: Retain exact runtime terminal attributes (soundness). Status: fact carried, nothing reads it yet, see readiness
- #38 C01-b: Preserve a thick function result's code/context pairing (completeness). Status: paired; the call's own arguments and result remain, see readiness
- #43 E10-c: Render a proved untyped error value without requiring its hook (completeness). Status: the exit is proven a throw by the error edge of `cbnz x21`, swiftc's usual layout (the edge straight into the shared epilogue) included sinc
- #46 C03-a: Type one concrete captured field from descriptor plus layout evidence (completeness). Status: first slice only: the card's `{ k }` with no formals now reads `context[0x10]`; no capture descriptor is read yet, so a capture has no type
- #50 C03-b: Forward one proven scalar capture through a partial-apply thunk (completeness). Status: delivered by sprint C02-a (a012e4e): the card's `{ $0 &+ k }` forwarder is `closure #1 (arg0, context[0x10])` at -Onone and `return (context
- #53 L01-e: Seed one typed pointer field in a direct struct (completeness). Status: the field already seeded (`arg0.p`), now guarded at three levels; the probe found a soundness defect instead, fixed: a pointer's metatype wa
- #67 E03-b: Map one direct typed-error payload from the combined schema (completeness). Status: the card's case (an enum error beside a float and an integer result) already named its case since E03-a and is now pinned at three levels; f
- #87 A05-e: Name a by-address awaited result after proven initialization (completeness). Status: open, with a guard: the buffer's address is a leading argument in x0 and the callee initializes it only on a normal return, but nothing swif
- #91 E09-a: Separate direct typed outcomes across an await (completeness). Status: open
- #92 F05-c: Recover struct-taking sends only when a call-site declaration becomes applicable (completeness). Status: open
- #93 L04-b: Flatten a tuple stored as one struct field (completeness). Status: open
- #94 C07-c: Place retained self after a method becomes thin (completeness). Status: open
- #95 E09-b: Carry an indirect typed error through await (completeness). Status: open
- #96 O05-a: Initialize destination storage through a proved copy witness (completeness). Status: open
- #97 L05-a: Admit a frozen cross-module value only with boundary evidence (completeness). Status: open
- #98 C07-d: Recover a merged specialization's body-proven appended operand (completeness). Status: open
- #99 A07-a: Read a successful Task.value result buffer (completeness). Status: open
- #100 O05-b: Expire source storage after a proved take (completeness). Status: open
- #101 L05-b: Place one ordinary indirect output beside a direct result (completeness). Status: open
- #102 C05-a: Prove both boundaries of one synchronous reabstraction thunk (completeness). Status: open
- #103 A07-b: Read an async-let get result (completeness). Status: open
- #104 O05-c: Replace live destination state through assign-with-copy (completeness). Status: open
- #105 L07-b: Keep two direct result projections tied to one call (completeness). Status: open
- #106 C04-a: Recover one C function-pointer formal without a context word (completeness). Status: open
- #107 A04-a: Preserve one owner slot across an exact ordinary awaited body (completeness). Status: open
- #108 O05-d: Expire storage and aliases after destroy (completeness). Status: open
- #109 L06-b: Place Optional<Float16> payload and tag (completeness). Status: open
- #110 C04-b: Recover a block invoke's implicit object argument (completeness). Status: open
- #111 A04-b: Join two ordinary-await results in order (completeness). Status: open
- #112 O05-e: Render a proved outlined copy as destination assignment (completeness). Status: open
- #113 L06-c: Decode one fixed single-payload enum's register tag (completeness). Status: open
- #114 G08-a: Decode a descriptor-backed metadata accessor's key operands (completeness). Status: open
- #115 A07-c: Consume an async-let result exactly once (completeness). Status: open
- #116 O05-f: Mark indirect result initialized only on its producing outcome (completeness). Status: open
- #117 L06-d: Decode one two-payload enum's proven common tag bits (completeness). Status: open
- #118 G08-b: Track metadata response state separately from its pointer (completeness). Status: open
- #119 A07-d: Preserve async-let finish cancellation and destruction (completeness). Status: open
- #120 F07-a: Prove initializer adoption through a private O0 ARC local (completeness). Status: open
- #121 L09-a: Place one Swift SIMD2<Float> without scalarizing it (completeness). Status: open
- #122 G03-a: Name a generic witness slot without a method-name descriptor (completeness). Status: open
- #123 A07-e: Recover immediate continuation completion (completeness). Status: open
- #124 F07-b: Prove adoption through an exact objc_storeStrong helper (completeness). Status: open
- #125 L09-b: Keep SIMD3 padding outside source value lanes (completeness). Status: open
- #126 G03-b: Follow one inherited protocol witness-table path (completeness). Status: open
- #127 A07-f: Join delayed continuation completion with the inline case (completeness). Status: open
- #128 F07-c: Preserve legacy Super's search-start distinction (completeness). Status: open
- #129 L10-a: Place one foreign small GP record with structured provenance (completeness). Status: open
- #130 G03-c: Follow one conditional conformance table identity (completeness). Status: open
- #131 A07-g: Distinguish group-next nil, value and error (completeness). Status: open
- #132 F07-d: Track class-method super search through metaclasses (completeness). Status: open
- #133 L10-b: Preserve foreign HFA whole-group exhaustion (completeness). Status: open
- #134 G04-b: Preserve initialized-copy witness destination identity (completeness). Status: open
- #135 A07-h: Model group wait-all completion without an invented value (completeness). Status: open
- #136 F04-b: Recover resilient super dispatch by method descriptor (completeness). Status: open
- #137 L11-a: Start Darwin unnamed arguments after named stack extent (completeness). Status: open
- #138 G04-c: Invalidate source initialization after a proved take witness (soundness). Status: open
- #139 E06-a: Recover try? optional outcomes (completeness). Status: open
- #140 F04-c: Keep witness declaration ABI independent of implementation identity (completeness). Status: open
- #141 M02-b: Give a proven coroutine role its own input reach (soundness). Status: open
- #142 G05-a: Select the correct table in a two-protocol existential (completeness). Status: open
- #143 E06-b: Preserve catch dispatch and error cleanup (completeness). Status: open
- #144 O02-b: Keep observable last-release ordering (soundness). Status: open
- #145 M03-a: Preserve a proved low SIMD slice across an upper-lane-only write (completeness). Status: open
- #146 G05-b: Preserve out-of-line existential payload identity (completeness). Status: open
- #147 E06-c: Distinguish forced-try trap from catch (completeness). Status: open
- #154 M05-a: Prove one additional complete framed forwarding shape (completeness). Status: open
- #155 G05-c: Place an existential metatype's metadata and tables (completeness). Status: open
- #156 E08-a: Forward an untyped throwing branch tail (completeness). Status: open
- #157 F12-a: Route unknown-object weak storage without interpreting its bits as native (completeness). Status: open
- #158 M06-a: Keep coroutine partial return distinct from function completion (soundness). Status: open
- #159 G06-b: Place a scalar following a proved resilient indirect formal (completeness). Status: open
- #160 E08-b: Forward typed errors without losing reabstraction (completeness). Status: open
- #161 O03-g: Preserve checked-unowned upgrade's possible trap (completeness). Status: open
- #162 M07-b: Require a matching authenticated return token (soundness). Status: open
- #163 G06-c: Preserve a generic opaque factory's result destination (completeness). Status: open
- #164 E11-a: Recover foreign integer-sentinel error policy (completeness). Status: open
- #165 F12-b: Keep unsafe unowned transport separate from checked storage (soundness). Status: open
- #166 M08-a: Intersect effects across a backdeployment alternative (soundness). Status: open
- #167 G08-c: Name one field selected by a dynamic field-offset vector (completeness). Status: open
- #168 E11-b: Recover foreign nil-result error policy (completeness). Status: open
- #169 O04-a: Preserve the decline for ownership distinctions erased before IRGen (soundness). Status: open
- #170 M08-b: Expire exact-body effects at a replacement chain (soundness). Status: open
- #171 G07-a: Recover a scalar class metadata argument after pack lengths (completeness). Status: open
- #172 E11-c: Recover foreign nonnil-error policy (completeness). Status: open
- #173 O04-b: Retain a dependent address's proved base lifetime (completeness). Status: open
- #174 M10-a: Select one target-dependent effect from artifact facts (soundness). Status: open
- #175 G07-b: Keep an invocation's pack shape separate from metadata-pack identity (completeness). Status: open
- #176 A06-a: Bind witness async code and context size to one descriptor (completeness). Status: open
- #177 O06-b: Pair a dynamic access token with its actual end (completeness). Status: open
- #178 G07-c: Resolve a witness-pack element using the matching shape and index (completeness). Status: open
- #179 A06-b: Bind an async class override descriptor (completeness). Status: open
- #180 O06-c: Preserve signed-access temporary writeback (completeness). Status: open
- #181 G07-d: Preserve value-pack element addresses as an address array (completeness). Status: open
- #182 A02-b: Admit byte-accurate scoped transport state (completeness). Status: open
- #183 F11-a: Identify a global block literal and its invoke target (completeness). Status: open
- #184 G07-e: Gate one generic value-parameter role by descriptor version (completeness). Status: open
- #185 A08-b: Establish one versioned switch-effect contract (completeness). Status: open
- #186 F11-b: Identify a stack block from reaching header stores (completeness). Status: open
- #187 C08-a: Restore one synchronous generic closure binding from its context (completeness). Status: open
- #188 F11-c: Recover one scalar block capture at its proved field offset (completeness). Status: open
- #189 C08-b: Associate a generic async forwarder's descriptor with its binding context (completeness). Status: open
- #190 F11-d: Model block heap copy as a new storage identity (completeness). Status: open
- #191 C10-b: Give a key-path getter its own boundary (completeness). Status: open
- #192 A07-i: Preserve cancellation callback write reach (completeness). Status: open
- #193 F11-e: Apply block invocation's hidden first operand and result schema (completeness). Status: open
- #194 C10-c: Give a key-path setter its own value/base boundary (completeness). Status: open
- #195 A07-j: Retire task-backed coroutine storage with through-dealloc (completeness). Status: open
- #196 F11-f: Keep C callback arguments independent of Swift closure context (completeness). Status: open
- #197 C10-d: Give key-path index equality its two-packet boundary (completeness). Status: open
- #198 A05-f: Select the SwiftTail call-preservation contract (completeness). Status: open
- #199 F11-g: Preserve argument/result conversion across a representation-changing thunk (completeness). Status: open
- #200 C10-e: Give key-path index hash its packet/size boundary (completeness). Status: open
- #201 A07-k: Recognize one SwiftCoro activation boundary (completeness). Status: open
- #202 F10-b: Retain foreign ownership attributes in the boundary fact (completeness). Status: open
- #203 C10-f: Resolve one serialized generic key-path binding (completeness). Status: open
- #204 F10-c: Correlate an imported NSError outcome with its actual out parameter (completeness). Status: open
- #205 C09-b: Preserve differentiable original/JVP/VJP component identity (completeness). Status: open
- #206 F10-d: Preserve exported Swift throws to Objective-C error translation (completeness). Status: open
- #207 C09-c: Distinguish a distributed local implementation from its thunk (completeness). Status: open
- #208 O07-a: Recover a scalar _read yield without treating the continuation as value (completeness). Status: open
- #209 O07-b: Recover one ordered multi-piece yield and its overflow (completeness). Status: open
- #210 O07-c: Decode a callee-allocated coroutine's entry descriptor and allocator role (completeness). Status: open
- #211 O08-a: Match a legacy coroutine activation's normal completion (completeness). Status: open
- #212 O08-b: Distinguish legacy abort from normal completion (completeness). Status: open
- #213 O08-c: Complete a new yielding accessor even when its caller throws (completeness). Status: open
- #214 O08-d: Replace the continuation across repeated YieldMany activations (completeness). Status: open
- #215 X01: Name a defined global data symbol without claiming its value (completeness). Status: open
- #216 X02: Index selector references independently of function names (completeness). Status: open
- #217 X03: Index exact string references as data references (completeness). Status: open
- #218 X04: Cross-reference data-symbol reads and writes (completeness). Status: open
- #219 X05: Recover a proved native Array storage count (completeness). Status: open
- #222 A03-a: Admit one complete local caller activation (completeness). Status: open
- #223 A03-b: Recover the first authentic closed scalar across a hop (completeness). Status: open
- #224 U01-a: Retain declared ABI while keeping replacement target effects open (completeness). Status: open
- #225 U01-b: Identify previous implementation separately from original definition (completeness). Status: open
- #226 U01-c: Preserve async replacement descriptor association (completeness). Status: open
- #227 U01-d: Preserve coroutine replacement's distinct descriptor category (completeness). Status: open
- #228 U02-a: Identify the declaration's completion-block slot (completeness). Status: open
- #229 U02-b: Associate a successful completion invocation with its Swift continuation (completeness). Status: open
- #230 U02-c: Choose foreign-async failure from the declared sentinel polarity (completeness). Status: open
- #231 U02-d: Preserve exported async-to-completion direction and optional handler (completeness). Status: open
- #232 F13-a: Represent a C++ member receiver separately from Swift Self (completeness). Status: open
- #233 F13-b: Identify constructor destination independently of ordinary result (completeness). Status: open
- #234 F13-c: Distinguish nontrivial indirect C++ result from register aggregate (completeness). Status: open
- #235 O09-a: Preserve nontrivial C++ copy-construction effects (completeness). Status: open
- #236 O09-b: Preserve nontrivial C++ move-construction source state (completeness). Status: open
- #237 O09-c: Preserve complete destructor and cleanup responsibility (completeness). Status: open
- #238 F13-d: Retain a proved virtual this adjustment (completeness). Status: open
- #239 A05-g: Place an awaited call's arguments behind a callee's proven nonsending prefix (completeness). Status: open: split from A05-b; `outer(a, b)` awaiting `inner(b, a)` is still `inner(?, ?)` where `inner`'s body proves its prefix
- #241 E03-c: Name a direct typed error that carries a payload (completeness). Status: open: split from E03-b; `throws(Code)` with `struct Code { var code: UInt64 }` beside a `(Double, UInt64)` result returns `{ double, i64 }`,
- #242 L08-e: Place a call's other-bank arguments past a spilled one (completeness). Status: open: split from L08-a; `nineIntsThenDouble(1, …, 9, x * 2)` renders its last argument `?`, and a call's layout declines whole at the first
- #243 E05-c: Render a value a catch selects on a typed call's flag (completeness). Status: open: split from E05-b; `catchTOne` (libF3Errors.O) ends in `ret` with x0 `(flag == 0) ? r0 : (arg1 * 373) - 379`-shaped selects and renders
- #244 G02-e: Name the address of an image's own type metadata (completeness). Status: open: split from G02-b; `add x1, x9, #0x10` past `…Mf` is `type metadata for M.Trio` and renders as a bare address, so a generic result boun
- #245 F08-e: Hand on or store a two-word message result as one value (completeness). Status: open: split from F08-a; `forward:` (libObjCPairResult), which returns `[self pairFrom:x + 6]`, renders the bare send with `return ?` at -O0
- #246 L08-f: Read a String argument wholly on the stack as its value (completeness). Status: open: split from L08-d; `callWhole` (libSplitString) renders `whole(1, …, 8, (0x656c6f6877, 0xe500000000000000), (arg0 + 42))` at -O, the tw
- #247 G02-f: Place the arguments of a call whose callee takes a tuple result buffer in x0 (completeness). Status: open: split from G02-c; `useSplit` (libTupleBuffer), which calls `split(k, k &+ 1)`, renders `TupleBuffer.split<A>(?, ?)` and `return ?`: th
- #252 X20-e: Prove a one-word member's receiver from its body in the defining library (completeness). Status: open: split from X20-d; `useOneBump` at -Onone holds `x20=arg2` at the call and renders `One.bump(self: ?, 3)`, because only the callee's bo

## Sweep triage of 2026-12-03

Twenty source sweeps (s01 to s20) rendered small Swift, C and Objective-C
programs at each optimization level and reported what read wrong. The
integrator's triage of them lived only in a session scratchpad until this
file. `R` means the integrator reproduced it then. Soundness items come
first, in the triage's ranked order where it gave one.

### Wrong output (soundness)

Ranked order from the triage, for the items still listed: s19-1, LAZYWT, TASKPRIO, s15-2, s15-1, s10-1, s20-1, s08-1, OSIZEASYNC with s03-2, then s16-1 and s09-1.

- s09-1 R: receiver of a String method printed unlabelled last when self is `?`/unknown, ambiguous with self-first convention: `String.hasPrefix(?, "prefix-literal-long")` (p5-O hpLit), `hasPrefix("pre", ?)` (corpus s2 prefixed). Cause: `self:` label only when receiver known. [open, reproduced in the 2026-12-03 sweep]
- s15-1 R: an indirect call's target register counted as argument 1 (`blr x0` after a resilient method lookup: `indirect_call(?, recovered_args: [method lookup function…])`); receiver x20 dropped. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
- s15-2 R: class method / required init through `type(of: self)` rendered with instance `self` as receiver (`self.kind()`, `self.__allocating_init(legs:)`); lab knows x20=self-isa-snapshot. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
- s10-1 R: closure-parameter call lists untouched entry registers beyond the closure's arity (`recovered_args: [arg1, ?, arg1, arg2, …]`); thick-function formal unseeded. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
- s12-2: a register spilled into a cast/witness slot is not rendered, so the slot reads as one value reused (`local_50` in corpus packs g_O G.describe reads as Int appended to itself). [open, reported by a sweep, not reproduced by the integrator]
- s01-2: resilient foreign getter (`TaskPriority.rawValue.getter`) laid out positionally with x0 instead of self-by-address in x20; SDKMetadataAccessors not consulted. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
- s08-1 R: no-payload enum values print as bare tags in args, select arms, stores, ordered compares (`useDir(2)` for .south of `enum Dir: Int {north=1,…}` reads as raw value). [partly: call arguments (e2d9ba6b) and returned selects (28c48728) fixed; stores and ordered compares open]
- s08-3: raw register redefined by an unrendered load named like the formal (`x0 <= 0xa` after `ldr x0,[x0,#0x10]`). [open, reported by a sweep, not reproduced by the integrator]
- s19-1 R: subscript setter rendered returning a value (`self.x = arg0; return self.x` in a Void setter); its printed type `(Int) -> Int` is split as its own signature (setter ABI is `(newValue, indices…) -> ()`); modify coroutines seed x0 as arg0 (it is the frame buffer). Also subscript getters seed self in x20 (s19-3). [partly: the setter no longer returns a value; one of the sweep's setters still does, and conditions read raw registers]
- LAZYWT R-by-3 (s19-2, s04-8, s02-2): lazy witness-table accessor `if (x0 == 0) { mem64[cache] = x0 }`: stored x0 is the hidden swift_getWitnessTable result; pseudo drops the branch. 20+ corpus files. [partly: -O fixed in 9eac4af9; -Onone in flight]
- OSIZEASYNC R (s04-1, s03-1): -Osize outlined async glue: header claims "no suspension point", await printed as a plain call, resumes "parent not recovered"; AsyncFuncletIndex doesn't follow OUTLINED_FUNCTION bodies (task_alloc / context fill / tail call / ResumeParent br). asyncHeaderLine should not claim "no suspension point" for an unrecovered chain. [partly: reproduced 2026-12-04 on e034006e: 16 functions in the s03 and s04 -Osize sweeps]
- s03-2: an await whose continuation is the same funclet (loop back-edge) renders as a sync call without `await`. [open, reported by a sweep, not reproduced by the integrator]
- TASKPRIO R (s01-2, s02-1, s05-1; generalised): every getter of an imported resilient struct (Date.timeIntervalSince1970, URL.path, UUID.uuidString, TaskPriority.rawValue) takes leftover x0 as its argument; self is by address in x20. Disassembler ~12930-12960 falls to positional. `TaskPriority.rawValue.getter(arg0)`: resilient foreign self is indirect in x20; x0 is leftover. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
- s16-1: in-image variadic call renders complete with only register args (`vsum(3)` for vsum(3,10,20,30)); `readsIncomingStack` misses va_start's address-taking; lab sees sp+0/8/16. [open, reported by a sweep, not reproduced by the integrator]
- s07-2: merged closure bodies rendered as a call to an unrelated symbol (`Box.v.setter(self: context, arg0)` for a heap box) or to a name equal to the function's own (reads as recursion). [open, reported by a sweep, not reproduced by the integrator]
- s20-1 R: a two-word String argument to a generic protocol-extension method shown as two arguments (`joined(separator:)(self: local_38, ?, ?)`); positional(4) counts both words. [symptom not seen on the sweep fixtures at e034006e, 2026-12-04; no commit cites it, so not confirmed fixed]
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
- s16-2: whole-image run drops the return of a signatureless C function whose result an in-image caller reads (`_tri` "no statement recovered" while `_lone`, identical, renders its return); Disassembler ~16383 resultEvidence gate. [open, reported by a sweep, not reproduced by the integrator]
- OSIZEASYNC-hop (s05-2): -Osize hop through an outlined `mov x1,#0; mov x2,#0; b swift_task_switch` helper fails the hop proof. [open, reported by a sweep, not reproduced by the integrator]
- ASYNCSTORE (s01-4, also regression agent's sumStream): async frame stores other than the narrow update shape are dropped as spills (`for await v in g { s &+= v }`, `last = v`, csel max); `asyncFrameUpdate` ~10114. [open, reported by a sweep, not reproduced by the integrator]
- s08-4: `self = next` in a mutating enum method drops the getter call (`mem8[self] = w8`). [partly: unchanged]
- s14-1: value witness return values dropped as bare `return` (getEnumTagSinglePayload). [open, reported by a sweep, not reproduced by the integrator]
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
- s07-7: -Onone closure captures (x1, x2 after formals) unseeded; drops receiver. [open, reported by a sweep, not reproduced by the integrator]
- s06-1: every non-retain call drops values built from a by-value self field (`invalidateSelfFieldAliases`, ValueTracking ~2572) -> consuming methods with a deinit `return ?`. [open, reported by a sweep, not reproduced by the integrator]
- s06-2: any `[x20` in a body reclassifies a by-value method as x20-self (`swiftValueTypeSelfFields` ~10345 guard). [open, reported by a sweep, not reproduced by the integrator]
- s06-3/s13-7: load through a class reference held in a struct argument field not a field read. [open, reported by a sweep, not reproduced by the integrator]
- s16-4: store with extended register offset (`str w2, [x0, w1, sxtw #2]`) not rendered. [open, reported by a sweep, not reproduced by the integrator]
- s16-5/s14-6/s18-6: `?` replaces part of an exit lab proves (render path). [open, reported by a sweep, not reproduced by the integrator]
- s16-6: function-pointer argument call target `?` though lab has arg0. [open, reported by a sweep, not reproduced by the integrator]
- s16-7/s19-5: in-image data symbols not used to name memory; writable-global loads unrendered. [open, reported by a sweep, not reproduced by the integrator]
- s05-5: await of a same-image generic through its AFP record unresolved. [open, reported by a sweep, not reproduced by the integrator]
- s17-3: stored properties of NSObject-subclass Swift classes never named (`Wvd` field-offset globals not mapped; register-indexed load `[x19, x20]`). [open, reported by a sweep, not reproduced by the integrator]
- s17-4: `[super sel]` result vetoed by SDK aggregate table though the superclass is proven from __objc_superrefs. [open, reported by a sweep, not reproduced by the integrator]
- s17-5: ObjC constant literals (__objc_arrayobj/intobj/dictobj/doubleobj) as raw addresses; `@YES` GOT bind `?`. [open, reported by a sweep, not reproduced by the integrator]
- s17-6: fmadd/fmsub not modelled. [open, reported by a sweep, not reproduced by the integrator]
- s04-5/s02-6: await through an async function pointer record (`ldp w9,w0,[x8]`) unresolved though the record is statically decodable. [open, reported by a sweep, not reproduced by the integrator]
- s02-5: nonsending callee args read from x0 though callee entry proves x2 (risk of WRONG). [open, reported by a sweep, not reproduced by the integrator]
- s19-4/5/6/7: setters never seed newValue; static accessors unseeded; writable-global loads never rendered even with no intervening write; read-only constant tables with variable index. [open, reported by a sweep, not reproduced by the integrator]
- s05/s02-4: `isolated` actor parameter unseeds the entry. [open, reported by a sweep, not reproduced by the integrator]
- ENTRY family (largest): formals unseeded for String (s09-6), Optional (s10-3, s18-5), enums incl. indirect and Optional<enum> (s08-5), SIMD (s14-2), Int128 (s14-3), Concurrency types Task/Duration/continuations (s01-5), composition existentials and metatypes (s12-3, s15-4), throwing/async methods of final classes (s10-2: `selfTypeComponents`/`stripSignature` fails on `… throws` heads), witness thunks' self (s15-6), protocol-extension Self/wtable (s15-7). One unseeded formal kills every later one. [open, reported by a sweep, not reproduced by the integrator]
- RESULTS family: multi-register results never rendered (structs s13-5, HFA s14-4, payload enums s08-6, Optional s10-3, struct init in registers s15-8, Task s01-6, value witnesses s14-1). [open, reproduced in the 2026-12-03 sweep]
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

- s17-side: a C function without a signature numbers argN by integer register (skipping a double), Swift by formal position; `[NSString stringWithFormat:@"%f %d %@", ?, arg0, arg1]` where arg0 is the second source parameter. [open, reported by a sweep, not reproduced by the integrator]
- s13-1: an unproved stored value renders as the storing register (`mem64[arg0 + 0x10] = x8` twice for two values, Disassembler.swift ~16735 `register ?? "?"`, deliberate). Reads as equal values; `?` would be safer. [open, reported by a sweep, not reproduced by the integrator]
- s18-4: switch lowered to a lookup table in __TEXT,__const (`ldr x0, [x8, x0, lsl #3]`) renders `return ?`; values provable. [open, reported by a sweep, not reproduced by the integrator]
- s18-5: Optional<Int> formals unseeded. [open, reported by a sweep, not reproduced by the integrator]
- s18-6: render depth cap drops a subexpression lab has (`? >>ˢ 56`). [open, reported by a sweep, not reproduced by the integrator]
- s09-6: String formals never seeded (could be argumentField 0/8). [open, reported by a sweep, not reproduced by the integrator]
- s09-7: Character missing from twoWordStringTypes (~9547). [open, reported by a sweep, not reproduced by the integrator]
- s09-8: small-string literals raw in stores/untyped positions; StaticString printed as address, length and flags dropped. [open, reported by a sweep, not reproduced by the integrator]

## Found in passing

Noticed while doing other work. Each says how it was found and whether it
was reproduced.

- enum-sign: `Mode.sign(_ d: Double) -> Int` (`self == .two && d < 0 ? 3 : 4`) reads `return ?` at -O and -Osize. Fixture enumself.swift. [open, reproduced 2026-12-04 at e034006e]
- enum-mutating-onone: a mutating enum method at -Onone stores through a raw register, `mem8[x9] = ((arg0 <= 0) ? 2 : 1)`, where -O prints `mem8[x20]`. Fixture enumself.swift, `Mode.advance`. [open, reproduced 2026-12-04 at e034006e]
- enum-setter-onone: a nonmutating setter at -Onone reads `mem64[x9] = x8`, both raw registers. Fixture enumself.swift, `Mode.level.setter`. [open, reproduced 2026-12-04 at e034006e]
- wordenum-constant: a one-word payload enum constant other than the null word prints as its raw word at a call site, and a payload enum result is `return ?`. Fixture wordenum.swift. [open, reproduced 2026-12-04 at 8b3a460f]
- lazywt-condition: the -Onone lazy witness accessor's condition reads `if (x8 == 0)`, a raw register, where the analysis knows `[cache] != 0`. [open, reproduced 2026-12-04 at e034006e]
- witness-table-ranges: `witnessTables` and `protocolDescriptorSymbols` build their symbol ranges without the `.sect` check `sectionAddress` applies, so an absolute symbol could truncate a table, and a `WP` table that is the last symbol is dropped. [open, read from code by an index agent 2026-12-04, not reproduced]
- funclet-rebuild-flag: `attachingAsyncFunclet` rebuilds a function without copying `callerProvenResult`, unlike the four other rebuild helpers. Harmless while every caller runs it before analysis. [latent, read from code 2026-12-04, not reproduced]
- streaming-s16-2-lead: the streaming whole-image path calls `CalleeRegisterFacts.finish` without `projecting:` while the array paths pass it. A possible cause of s16-2. [lead, read from code 2026-12-04, not reproduced]
- entry-prefix-lead: an index agent reported that a class method loses every formal after one unprovable formal. [checked 2026-12-04 at 28c48728: not reproduced, `Meter.lead` and `Meter.before` both seed arg0]
