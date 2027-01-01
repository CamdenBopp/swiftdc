# In flight

Work that has started and has not landed. One entry per item, newest
first. An entry is written when the work starts, updated when its state
changes, and removed when the commit lands and the item is in
[fixed.md](fixed.md). An entry that stalls goes back to
[issues.md](issues.md) with what was learned. The procedure is in
[CLAUDE.md](../CLAUDE.md#tracking-files).

Each entry says: the id and where it came from, when it started, what was
reproduced and on which binary, the change so far and the files it
touches, what has been verified, and what is left.

## dependency-upgrades (robustness, completeness, speed; M4), started 2026-12-28

Source: the owner, 2026-12-28. Four steps in this order, each tested
alone and landed only if it earns its place, with the 1.0 baseline
frozen until then:

1. **Capstone 6.0.102.** Landed (see [fixed.md](fixed.md)).
2. **swift-demangling 0.7.6.** Landed with step 4, which resolves it
   (see [fixed.md](fixed.md)). Alone on the old stack it dropped generic
   enums from `interface`.
3. **BitSet post-dominators.** Landed (see [fixed.md](fixed.md)).
4. **The Mach-O stack to MachOSwiftSection 0.30.0.** Landed (44845d77,
   see [fixed.md](fixed.md)), with the LIEF cross-check (292a15d2).

Step 4's fuzz: seed 4001 ran on the landed release build, 5,000 mutants
of libSample through ten commands: 50,000 runs, 0 crashes, 0 timeouts
(2026-12-30). typeref-byte-bus-error is closed on that and the crash
input (fixed.md). Seeds 4002 to 4005 stopped before they started: the
runner refuses under 3 GB of free disk and the host had 2.6. They and
the other three seed files (libAsyncFns, libObjCAggregateArgs,
libReconstruction) are owed to gate Q10 on this stack.

Also planned from the same message, after step 4: Isla (Arm's
machine-readable model) as a test-side cross-check of instruction
semantics, beside the Z3 checks and the Unicorn tests.

## architecture-plan phase 1 (validation), started 2026-12-13

Source: docs/ARCHITECTURE-PLAN.md, owner go-ahead 2026-12-13 for the
steps that change no output (phases 0 to 2). Decisions 1 (raw slot
reads) and 2 (overflow check) are not taken: the auditor names the
overflow fold as a hiding rule, which is today's behaviour.

Steps 1.1 (stores 2026-12-13, calls 2026-12-14), 1.2 (`swiftdc audit`)
and 1.3 (the gate's baseline, `docs/audit/fixtures.tsv`) landed
2026-12-14, see fixed.md. Next: triage of the 6,471 fixture findings
into issues.md by cause (1.4), then the emulator check of rendered
stores (1.5). Still to label: blocks the structured view never emits,
the idiom fold, a `result-consumed` call whose consumer is not
rendered, and `unread` frame stores split into dead stores and outgoing
stack arguments.

## #158, #170, #166 and unread-formal-stale-argument, started 2026-12-08

- #158 (M06-a): LANDED 2026-12-08 (see fixed.md).
- #170 (M08-b): LANDED 2026-12-08 (see fixed.md).
- same-type-extension-self-metadata: LANDED 2026-12-08 (see fixed.md).
- #166 (M08-a): LANDED 2026-12-08 (see fixed.md).
- unread-formal-stale-argument: back to issues.md 2026-12-08 (dead end recorded there).

## Sprints #135 to #157: reproduction agents, dispatched 2026-12-08

- Read-only agents on adea5765 or 3b1f0317 (binaries `s134/bin/new`,
  `s136/bin/new` in the scratchpad), outputs in `agents/sprint<N>/`.
- #135 (A07-h): NO TARGET in user code. #139 (E06-a), #140 (F04-c),
  #143 (E06-b), #146 (G05-b) and #148-#153 (O03-a..f): DECLINE ONLY.
  #145 (M03-a) and #147 (E06-c): NO TARGET.
- #154 (M05-a) and #156 (E08-a): DECLINE ONLY; #154 has a real target
  (see its ABI row).
- #155 (G05-c) and #157 (F12-a): DECLINE ONLY; a soundness side finding
  (unread-formal-stale-argument) goes after #142.
  The ABI rows carry the evidence and issues.md the side findings.
- #136 (F04-b): LANDED 2026-12-08 (see fixed.md).
- merged-body-type-names: LANDED 2026-12-08 (see fixed.md).
- #142 (G05-a): LANDED 2026-12-08 (see fixed.md).

## Sprints #174, #175 and #176: reproduction agents, dispatched 2026-12-08

- Read-only agents on 8065ce3c, fixtures in `agents/sprint174/` to
  `agents/sprint176/` in the scratchpad. All three reported 2026-12-08:
  DECLINE ONLY (ABI-SPRINTS rows; side findings in issues.md).

## Sprint #137 (L11-a): reproduction agent, dispatched 2026-12-08

- Read-only agent on 17dbfc33, fixtures and renders in
  `agents/sprint137/` in the scratchpad.
- #137, reported 2026-12-08: NO TARGET. The format family has at most
  five fixed parameters, all in registers, so the tail starts at sp+0,
  and every rendered value matches: `printf("%d %f %ld\n", arg0, 2.5,
  arg1)` at sp+0/8/16 (a stale x1 is not used), ten integers at
  sp+0…72, `NSLog(@"%ld %f %d", arg0, ?, 42)`. The card's case, nine
  named longs then `fmt, ...`, has no prototype and renders
  `collect(…)` at every level; va_list forwarding renders `vprintf(arg0,
  sp)` with the right `ap`. Side findings went to issues.md
  (passthrough-register-arity, entry-v-registers-unseeded).

## Sprint #131 (A07-g): reproduction agent, dispatched 2026-12-08

- Read-only agent on 8dd656eb (binary `agents/swiftdc-8dd656eb`),
  fixture and renders in `agents/sprint131/` in the scratchpad.
- #131, reported 2026-12-08: DECLINE ONLY. `next() ?? 7` twice renders
  `GNO.sinkInt(?)` (`ldrb w9, [x22, #0x18]; cmp w9, #1; csel`, no 31 or
  7 claimed); `while let` and `for await` test the tag with the right
  polarity at -O and -Onone; the throwing group's `cbz x20` error edge
  and `mark(2); return -2` are right, and its error funclet declines.
  Side findings went to issues.md (icf-tail-reads-as-call,
  funclet-ordinal-mismatch, async-accumulator-stores-hidden,
  osize-group-await-missing).

## Sprints #128 and #129: reproduction agents, dispatched 2026-12-08

- Read-only agents on e0b11b39, outputs in `agents/sprint128/` and
  `sprint129/` in the scratchpad.
- #128 (F07-c): fixed, see fixed.md.
- #129 (L10-a), reported 2026-12-08: DECLINE ONLY. Every value named at
  a small C record crossing matches the instructions (`rec_q` fields,
  `rec_callq`'s packed word, `rec_big`'s copy address); the rest is `?`,
  `…` or `(…)`. The target is real: 328 SDK C prototypes have a struct
  (`s`) parameter before others (mostly CFRange), and every parameter
  after it reads `?`. Fix sketch: the prototype generator codes a
  non-HFA record of at most 16 bytes by word count, and
  `cPrototypeLayout` gives it that many x registers (the
  `ObjCArgumentABI.placements` composite rule). Side findings went to
  issues.md (s16-2 reproduced, c-tail-call-return,
  cfstring-optional-entry-seeds, unknown-x0-diagnostics).

## Sprints #122, #123 and #125: reproduction agents, dispatched 2026-12-08

- Read-only agents on e0b11b39 (binary `agents/swiftdc` in the
  scratchpad), outputs in `agents/sprint122/`, `sprint123/` and
  `sprint125/`.
- #122 (G03-a), reported 2026-12-08: NO TARGET. It shipped in 3fcd31d5.
  Every rendered requirement index equals the loaded word minus one
  (`callB` `[x3,#0x18]` requirement 2, `setW` `[x2,#0x28]` requirement
  4, `staticGet` requirement 6) at three levels; inherited slots (#126),
  superclass, @objc or Hashable tables ahead, associated conformances
  and -Osize outlined calls decline. Two side findings went to
  issues.md (evolution-setter-witness-value, witness-init-label).
- #123 (A07-e), reported 2026-12-08: DECLINE ONLY. Immediate
  `withChecked/UnsafeContinuation` resumes at three levels: the
  post-await funclet renders `sink(?)` and `return ?` (the result
  buffer load is not claimed), the stored-continuation case renders
  alike, and `swift_continuation_init/resume/await` and the throwing
  resume and error paths render on the right sides of their branches.
- #125 (L09-b), reported 2026-12-08: DECLINE ONLY on e0b11b39. A
  SIMD3<Float> was `.unknown`, so nothing after it was placed; the
  FieldMap declines past it (`typeDescriptorNotFound("Swift.SIMD3")`),
  and the raw offsets use the true 16-byte stride (`V.k` at +0x10, `U.b`
  at +0x20, a class `k` at +0x20). No padding lane is ever named. The
  one-register SIMD extension (fixed.md) places the formals after it.
- #127 (A07-f), checked 2026-12-08 from the #123 agent's `storeLater`:
  DECLINE ONLY. A continuation stored in a global and resumed later
  renders the same `sink(?)` and `return ?` as the inline case, and
  the inline case claims no result, so there is no result to join.

## Sprints #118, #119 and #121: reproduction agents, dispatched 2026-12-08

- Read-only agents on 8fa51a43 (binary `agents/swiftdc` in the
  scratchpad), outputs in `agents/sprint118/`, `sprint119/` and
  `sprint121/`.
- #118 (G08-b), reported 2026-12-08: DECLINE ONLY. A completion
  function's `swift_checkMetadataState(319, ?)` binds only x0; the state
  in x1 is never a value, argument or pointer. In passing: issues.md
  hidden-accessor-state-x1, LANDED 2026-12-08 (see fixed.md).
- #119 (A07-d), reported 2026-12-08: DECLINE ONLY. In the fixture
  `agents/sprint119/f.swift` (an unawaited async let of a class with a
  side-effecting deinit, awaited, thrown out early) the caller does no
  cancel, release or destroy: all are inside `swift_asyncLet_finish`,
  which renders after the work before it at three levels, re-rendered
  for `unawaited` at -O. Its arguments read `?` (no declared signature
  for get and finish; `positional(3)` drops x3); at -Osize finish hides
  behind an OUTLINED_FUNCTION without `await`, as #115 noted.
- #121 (L09-a), reported 2026-12-08: DECLINE ONLY, then started. Every
  SIMD formal declined and took the formals after it. The change adds
  `SwiftLowering.oneVector` for `SIMD2<Float>`: one floating-point
  register, no value seeded, `?` at a call (Disassembler.swift entry
  layout and `swiftArgumentLayout`). Fixture simdtwo.swift, tests
  SIMDTwoTests.swift. LANDED 2026-12-08 (see fixed.md).

## Sprints #138, #141 and #144: reproduction agents, dispatched 2026-12-08

- Read-only agents on 4a67aa26 (binary `agents/swiftdc` in the
  scratchpad), outputs in `agents/sprint138/`, `sprint141/` and
  `sprint144/`. The three soundness cards (G04-c, M02-b, O02-b) jump
  the queue.
- #138 (G04-c), reported 2026-12-08: NO TARGET. Fixture
  `agents/sprint138/repro138.swift` (moveInitialize, moveUpdate,
  reinitialize after a take, `consume` of a generic, a field swap) at
  three levels: no moved-from source is read as a value. A frame
  address passed to a witness escapes (`forgetEscapedFrame`,
  ValueTracking.swift), and `copyWitnessInitializesResult` records only
  an opaque result. -Onone `consumeGeneric`'s `initializeWithCopy(?,
  buffer1)` is the lost spilled x8 destination, #134's gap. Checked by
  re-rendering `consumeGeneric` and `swapFields`.
- #141 (M02-b), reported 2026-12-08: NO TARGET. Fixtures in
  `agents/sprint141/` (`yielding borrow`/`mutate`, `_read`/`_modify`, an
  async caller), three levels, with and without
  `-enable-arm64-corocc`: 12 images. The coroutine allocator rides in
  x23 and holds only a global allocator record, null or the incoming
  x23, as GenCoro.cpp's `emitYieldOnce2CoroutineAllocator` returns;
  never a frame address, so leaving x23 out of `callInputs`
  (CalleeRegisterSummary.swift) drops no alias. Every caller renders
  `return ?`. Found in passing, not reproduced as a wrong render: with
  corocc a ramp entered with x23 = 0 returns without restoring sp.
- #144 (O02-b), reported 2026-12-08: REPRODUCED at -O and -Osize. A
  stack-promoted object's last `swift_release` runs its deinit, and the
  release was hidden as bookkeeping: `use()` read `log(1)`, `consume`,
  `log(3)`, the deinit's `log(2)` gone. The change keeps a release of
  a bound `swift_initStackObject` result as a statement, bound as
  `swift_release(r0)` (Disassembler.swift `stackObjectReleaseSites`,
  `releasesStackObject`; Pseudo.swift `isRuntimeNoise`). Fixtures
  stackrelease.swift and stackreleaseclient.c (with a same-named fake
  provider). LANDED 2026-12-08 (see fixed.md); the heap release is
  issues.md sprint-144-heap-release.

## Sprints #115, #116 and #117: reproduction agents, dispatched 2026-12-06

- Read-only agents on 90d98d45 (binary `agents/swiftdc`), outputs in
  `agents/sprint115/`, `sprint116/` and `sprint117/`.
- #115 (A07-c), reported 2026-12-06 on b3751ba2: NOT REPRODUCED, and no
  target. `await x` lowers to `swift_asyncLet_get` and a copy out of
  the buffer, the scope end to `swift_asyncLet_finish`; nothing in
  ~/swift/lib or the Concurrency Swift sources emits
  `swift_asyncLet_consume` (checked by grep: only the runtime header and
  AsyncLet.cpp). Every read of a child result renders `?`; begin, get
  and finish are in disassembly order at three levels. Constraints for
  #103's fix: `readTwice` must read one token for both gets, and a load
  after finish stays `?`. In passing: at -Osize begin hides inside an
  `OUTLINED_FUNCTION` and `swift_asyncLet_get(OUTLINED_FUNCTION_8())`
  prints a register-setting helper as an argument (missing, not
  wrong). Material in `agents/sprint115/`.
- #117 (L06-d), reported 2026-12-06 on 90d98d45: PARTLY. No wrong case,
  payload or formal at three levels; the gap REPRODUCED. A two-payload
  enum of word scalars (`Pair { a(Int); b(Int); empty }`) lowers to
  `(i64, i8)` like the #113 shape (IR checked, GenEnum.cpp's
  multi-payload schema is integer chunks then an extra tag byte; a
  Double payload also rides in x0), but has no footprint: `sw`'s
  `.empty` arm reads `mix(?, 3)` for `mix(arg1, 3)`, `fwd` reads
  `sw(?, ?)` for `sw(?, arg1 + 100)`. Proposed, uncompiled: `fix.diff`
  (two lines on top of #113: any number of payload cases, each a word
  scalar, nine bytes). Tag-test naming is a second behaviour after
  #113's case-naming steps. The footprint LANDED 2026-12-06 and the
  tag naming 2026-12-08 (see fixed.md).
  Material in `agents/sprint117/`.
- #116 (O05-f), reported 2026-12-06 on 90d98d45: PARTLY. No path that
  never writes the buffer renders `return result` at any level (joins
  intersect, Optional<T> results never render). The gap REPRODUCED at
  -O: when the success and throw paths share one epilogue `ret`,
  `pickOrThrow`, `checked` and `afterCheck` read `return ?` after
  `initializeWithCopy … (&result, arg0)`; the truth is `return result`.
  The per-predecessor replay of a shared ret records x0/x21/v0 but not
  the result buffer, and the merged-throw rewrite in `analyzeFunction`
  never rewrites `exitIndirectResults`. Proposed, uncompiled: `fix.diff`
  (record the buffer per predecessor; adopt it when every normal path
  agrees). Expected blast: up to 19 throwing functions in the fixtures
  (TypedThrowTail.wideTail, TypedSelectForward.pickBig, …). In passing:
  -Onone `choose<T>` (two copy sites) reads `return ?`; -Onone `make`'s
  exit after a memcpy and `afterCheck`'s error ret are unresolved. Not
  started. Material in `agents/sprint116/`. LANDED 2026-12-06 (see
  fixed.md); the -Onone leads stay in issues.md (`sprint-116-onone`).

## Sprints #112, #113 and #114: reproduction agents, dispatched 2026-12-06

- #113 (L06-c), reported 2026-12-06 on 9ba98aab: no wrong render in the
  card's shape at three levels; the gap REPRODUCED. A nine-byte
  single-payload enum (`E { value(UInt64); absent }`, lowered `i64, i8`
  like `Int?`) has no footprint: `EnumCaseIndex` proves only eight-byte
  payload enums, so `cardE(?, ?)` hides 7 and 8 and `passOnE` loses
  `arg1 + 100`. Where a footprint is known neither register is seeded,
  so a tag test prints `(w1 & 0xff) != 1` for Optional and enum alike.
  Proposed, uncompiled: `fix.diff` (92 lines: a `wordAndTagPayloadEnums`
  set and a two-register footprint), with four later steps listed
  (name a constant case, render the tag test, name the payload under
  its case, the one-register shapes). Not started. In
  `agents/sprint113/`. The footprint LANDED 2026-12-06 and the tag
  naming 2026-12-08 (see fixed.md).
- #114 (G08-a), reported 2026-12-06 on 9ba98aab: PARTLY. Request values,
  key order, witness tables and the four-key pointer are right in the
  tracer at 45 forwarded call sites. Declined: every call of an
  in-image generic accessor renders `args(…)` under `layout
  body-reads(0)` (the accessor body is a thunk that reads no register),
  and accessor bodies show `?` operands. One wrong render beside the
  card is in issues.md (`generic-metatype-cast-loses-arguments`).
  Proposed, uncompiled: `fix.diff` (the soundness item) then
  `fix-2-card.diff` (descriptor key counts by accessor address, unsafe
  without the first). In `agents/sprint114/` (REPORT.md). The first
  LANDED 2026-12-06 (90d98d45, fixed.md), its string-fold half
  2026-12-07 (45fec9a5). The card's layout LANDED 2026-12-07 (see
  fixed.md). The structured `sink()` is issues.md
  `metatype-argument-dropped-from-call`.
- #112 (O05-e), reported 2026-12-06 on 9ba98aab: PARTLY. No wrong
  value, operand or order for an outlined copy at three levels (helper
  sites against rendered statements: -Onone 27 and 27, -O 23 and 23,
  -Osize 22 and 23, the extra one a fragment printed as its own
  function). The gap REPRODUCED: every outlined `init`/`assign` `with
  copy`/`with take` is still a bare call. The card's own fixture
  (`put<T>`) uses value witnesses, never an outlined helper. Proposed,
  uncompiled: `fix.diff` (150 lines), narrow on purpose: an assignment
  only between a field of self and the result, both of the helper's own
  type (`result = self.e`), because `&self.w` is also the address of
  its first member (`First.C.firstE()`, Ctl `C.rebuilt()`), where a
  naive `result = self.w` would be wrong. Argument pointers, frame
  locals and merged helpers stay calls. Not started. In
  `agents/sprint112/` (the report is the agent's hand-back; no
  REPORT.md). LANDED 2026-12-07 (see fixed.md); the remaining
  copy shapes are in issues.md (`outlined-copy-other-storage`).

## Sprints #109, #110 and #111: reproduction agents, dispatched 2026-12-06

- #109 (L06-b): LANDED 2026-12-06 (see fixed.md). The agent's material
  is in `agents/sprint109/`.
- #110 (C04-b), reported 2026-12-06 on eb8ed955: no wrong render in the
  card's shape at three levels; the gap REPRODUCED. A copied block's
  invoke (`bl _Block_copy; ldr x8, [x0, #0x10]; blr x8`) reads
  `indirect_call(?, recovered_args: [r0, …])` although the tracer holds
  `x8=[r + 16]` with x0 the same result, and a `@convention(block)`
  formal has no footprint, so `callBlock(?, ?, ?)` hides 5 and 99.
  Proposed, uncompiled: `fix.diff` (a `blockInvokeTarget` fact and an
  `invoke=` note for a plain `blr` through +0x10 of a bound
  `_Block_copy` result that is also x0) and `fix-2-footprint.diff` (a
  block formal is one integer register; at -Osize the outlined
  `mov x20, x1; b _Block_copy` must be pinned). In `agents/sprint110/`.
  The footprint half LANDED 2026-12-06 (see fixed.md). The invoke name LANDED 2026-12-06 too.
  Nothing in flight.
- #111 (A04-b), reported 2026-12-06 on eb8ed955: PARTLY. No swapped,
  misnumbered or doubled await result in 43 functions (three levels,
  checked against the disassembly and native runs); plain two-await
  joins already render at -O. Declined at -O: a diamond that keeps
  anything besides the first result across the first await
  (`diamondInt` resumes: `return ?`, true `((awaited1 - awaited2) +
  202)`). `AsyncContextEscapes.lowestOffset` sees `stp x22, x0, [x20,
  #0x10]` (the child context spilled into the own context) as
  `stored-context-pointer` and the whole chain loses its slot seeds.
  Proposed, uncompiled: `fix.diff` (exempt a store the tracer proves is
  the callee context into the own context). A Bool kept across the
  await (`strb`) needs tracer work first: held. In
  `agents/sprint111/`. LANDED 2026-12-06 (see fixed.md); the Bool
  kept across the await is in issues.md (`await-join-kept-bool`).
  Nothing in flight.

## Sprints #106, #107 and #108: reproduction agents, dispatched 2026-12-06

- #106 (C04-a), reported 2026-12-06 on 48b85cbb: no wrong render; the
  gap REPRODUCED at -Onone, -O and -Osize. A `@convention(c)` formal has
  no footprint in `integerRegisterFootprint(ofParameterType:)`, so it
  and every formal after it are declined: `applyC(f, x, sentinel)` seeds
  nothing at its entry and a call to it reads `applyC(?, ?, ?)` with 5
  and 99 in w1 and x2; `forwardC` in `libThickFunction*.dylib` reads
  `applyC(arg0, ?, ?)`. Proposed, uncompiled: `fix.diff` (one integer
  register for a type that starts `@convention(c) `), then
  `fix-2-seed-pointer.diff` (the pointer's register is the parameter).
  Two existing tests in `ThickFunctionArgumentTests.swift` pin today's
  render and change with it. In `agents/sprint106/`. Part 1 (`fix.diff`) LANDED 2026-12-06 (see
  fixed.md). Part 2 (`fix-2-seed-pointer.diff`) LANDED
  2026-12-06 (see fixed.md). Nothing in flight.
- #107 (A04-a), reported 2026-12-06 on 48b85cbb: PARTLY. The card's own
  shape already renders at -O (`sink((awaited1 + awaited2))`; c7903f84
  and 17214319, guarded by `AsyncLeafAwaitTests`), with no wrong value in
  28 functions at three levels. -Onone declines at three gates and
  -Osize does not recover the chain (the open OSIZEASYNC item). The -O
  gap left: a callee that hops to the generic executor and then only
  reads memory is two funclets, and `isLeafAsyncCallee` takes one, so
  `keepAcrossReadTwo` reads `return ?`. `fix.diff` (79 lines,
  uncompiled) admits an entry hop plus one leaf continuation. In
  `agents/sprint107/`. Not started. Its side finding, the shared
  resume funclet, is fixed (fixed.md).
- #108 (O05-d), reported 2026-12-06 on 48b85cbb: PARTLY. No value read
  after its destroy renders as live in 23 compiled functions at three
  levels or in 28 hand-assembled bodies, each with a no-destroy control.
  One alias is not followed, hand-assembled only: the x0 that
  `initializeWithCopy` returns is its destination, and a destroy through
  it leaves `return result` (`copy-returned-dest-alias` in issues.md;
  `fix-alias.diff`, uncompiled). Completeness: `reinitBesideEarly<A>(A,
  A) -> A` at -O and -Osize ends `return ?` for `return result`, behind
  three poisons of which the destroy is the second; `fix.diff` (a
  destroy model, uncompiled) recovers no compiled function alone and the
  agent recommends holding it. In `agents/sprint108/`. Not started.

## Sprints #103, #104 and #105: reproduction agents, dispatched 2026-12-06

- #105 (L07-b), reported 2026-12-06 on 5596eddc: the card's soundness
  question NOT REPRODUCED, its completeness gap REPRODUCED. Across 83
  Swift functions and 3 C callers at -Onone, -O and -Osize the second
  word of a two-word result is never a stale value, an argument or the
  first word, and no render pairs words of two calls. Every projection
  of a two-word struct or tuple result reads `?` (`useIPairSecond`:
  `return ?` for `makeIPair(n).b + m`). Proposed `fix.diff`
  (uncompiled): a non-generic struct of this image with two 8-byte
  integer fields gives x0 and x1 the `.resultField` form the ObjC
  two-word path uses, then tuples, `{UInt64, Double}`, `Int?`, x2 and x3
  as later behaviours. In `agents/sprint105/`. Its side findings are in
  issues.md; one of them, the generic struct of two fields, is fixed
  (fixed.md). Not started by the
  integrator.
- #104 (O05-c), reported 2026-12-06 on 51bfce40: PARTLY. Soundness NOT
  REPRODUCED: no old value renders after `assignWithCopy` in 15 compiled
  functions at three levels and 14 hand-assembled bodies; a control
  build without the assign proves the tracer knew each old value. The
  one decline is a hand-assembled `initializeWithCopy(&result, x)` then
  `assignWithCopy(&result, y)`, which swiftc did not emit (-Onone
  assigns into a local, -O and -Osize split the assign into `destroy`
  and `initializeWithCopy`). `fix.diff` (uncompiled) models it; the
  agent recommends landing only the old-value pins. In
  `agents/sprint104/`. Not started by the integrator: no compiled
  function gains a render.
- #103 (A07-b), reported 2026-12-06 on 5596eddc: REPRODUCED as a decline
  at all three levels, no wrong render. `useAsyncLet` in
  `libAwaitResults.{opt,onone}.dylib` prints `sink(?)` in resume #3
  where the truth is `ldr x8, [x22, #0x2b8]; add x0, x8, #7`.
  `asyncChainSlots` declines the chain at three gates (the unbounded
  write at the begin call, each `add xN, x22, #K` as an escape, the get
  and finish as unproved transfers), and the read is after an executor
  hop, so a seed at the get's resume alone changes nothing. `fix.diff`
  (372 lines, uncompiled) covers -O, one binding, a one-word integer:
  the seed, then the carry over the hop. In `agents/sprint103/`. Not
  started by the integrator: same family as #87 and #99.

## Sprints #100, #101 and #102: reproduction agents, dispatched 2026-12-06

- #102 (C05-a), reported 2026-12-06 on 2d8786d2: PARTLY, missing renders
  only. A reabstraction thunk survives only at -Onone; at -O and -Osize
  it is inlined into a specialization. At -Onone the thunk
  `$sS2iIgyd_S2iIegnr_TR` has no entry convention and renders an
  unresolved indirect call and `return ?`, and its forwarder's callee
  name is cut inside the `from` type by `strippedCallee` (Pseudo.swift),
  so every thunk reads `reabstraction thunk helper from
  @callee_guaranteed (?, ?, ?)`. Proposed: the name cut (`fix.diff`,
  uncompiled), then the forwarder's context and the thunk's entry
  convention (no diff). Report and repro in `agents/sprint102/` in the
  session scratchpad. The name cut landed 2026-12-07 from Codex's
  `objc-literals/sprint102` delivery (see [fixed](fixed.md)); the
  forwarder's context and the thunk's entry convention stay on the
  sprint row.
- #101 (L05-b), reported 2026-12-06 on 2d8786d2: PARTLY, no wrong render
  at any level. The entry half already landed (d98fd71c, 1f6e08cb):
  `split<T>(T, Int) -> (T, Int)` reads `return (result.0, (arg1 + 23))`
  at -Onone, -O and -Osize. The call half is declined, `Prov.split<A>(?,
  ?)` and `return ?`, by the `declared-count` layout, and is the same
  work as sprint #247 (G02-f). Proposed `fix.diff` (uncompiled): lay the
  formals out from x1 for a one-buffer callee; the return must stay `?`.
  Landed 2026-12-07 from Codex's `objc-literals/sprint101` delivery (see
  [fixed](fixed.md)).
- #100 (O05-b), reported 2026-12-06 on 2d8786d2: PARTLY. Soundness not
  reproduced: no stale source value renders after a take at any level,
  nor in hand-assembled bodies (a taken slot reloaded reads `return ?`).
  The tracer has no take model; a take witness is an ordinary call whose
  source escapes. Completeness reproduced at -Onone only:
  `initializeWithTake value witness for A(&result, …)` ends `return ?`
  where the copy form ends `return result`. `fix.diff` (uncompiled)
  accepts slot 0x20 and the take's name, but real -Onone shapes stay
  declined by three other things (two take sites meeting at a join, a
  spilled result pointer lost under a dynamic allocation, no witness
  call named for a `~Copyable` parameter), so it changes only a
  hand-assembled body. In `agents/sprint100/`. Not started by the
  integrator: low value before those three.

## Handed to Codex

- Inventory 2026-12-06, rechecked against history at 21dc0774:
  `objc-async/v2` 02 and 03 had already landed (21f3d7ee, 00f09eaf), as
  had `return-yes` and `arc-snapshot-other-fields` 01-02. Not yet
  integrated: none. The `readiness-harness` tooling landed
  2026-12-07 as `Tools/readiness`; the earlier `readiness` delivery
  (base dcaa0809, the Objective-C area only) wrote the same
  `score.py` and is superseded by it. Sprint #101 was delivered twice with the
  same source change; the `objc-literals` copy (newer base, gates on
  `thrownType == nil`) is the one to take, and the `control-flow-lab`
  copies of #101 and #102 are superseded. `tuple-receiver` is the owner's
  hand delivery and waits on its own.
- Finished Codex deliveries the integrator has not looked at yet: `compiler-objc-async` (`work/objc-async/rebased`), `compiler-objc-behavior`. `compiler-objc-blocks` is still being worked on.
- 2026-12-05: tuple-receiver-element (issues.md), delivery expected in its worktree under `work/control-flow-lab/tuple-receiver/`. The task reached Codex on 2026-12-06, delivered by hand by the owner (base 2c51b820 or later); a Codex subagent is working it beside the ARC goal. Do not work it here.

## Agent investigations, dispatched 2026-12-04

Seven read-only agents each reproduced one finding and proposed a diff in the session scratchpad (`agents/<name>/`, with `REPORT.md` or `INTEGRATOR-NOTES.md`). None of the diffs has been compiled. All seven reported on 2026-12-04; the integrator has checked only s03-2 so far. Each lands as its own item, built, tested and mutated by the integrator, in this order (soundness first):

1. s03-2: landed 2026-12-04, see fixed.md.
2. s16-1: landed 2026-12-04, see fixed.md.
3. OSIZEASYNC: the header landed 2026-12-05, see fixed.md; the outlined await is in issues.md.
4. s09-1: landed 2026-12-05, see fixed.md.
5. s08-1 remainder: enum tags in stores (`self.dir = 2`) and in field and ordered compares. Three diffs, stores first.
6. Sprint #92, F05-c: landed 2026-12-05, see fixed.md.
7. Sprint #93, L04-b: landed 2026-12-05, see fixed.md; the receiver remainder is in issues.md.

Verdicts only (in issues.md): s12-2, s08-3, s07-2.

### Dropped send: landed 2026-12-04, see fixed.md.

### Objective-C batch, dispatched 2026-12-04 at the owner's request

Six more read-only agents, same rules, on the Objective-C backlog. All six reported on 2026-12-04; each has notes in `agents/<name>/INTEGRATOR-NOTES.md`, and none of their diffs is compiled or checked by the integrator. Sprint #245 lands first of these when it is verified.

- Sprint #245, F08-e: landed 2026-12-04, see fixed.md, with the ivar store at -O0, the pointer store and sprint #92. Left, in issues.md: escaped-local-store.
- Sprints #120 and #124, F07-a and F07-b: `super init` adoption through an ARC local and through `objc_storeStrong`. REPORTED: a decline at -O0 only (ARC and non-ARC), never a false `self =`; -O1 and above adopt. Three diffs in `agents/super-init/`: a prerequisite the cards do not name (the `objc_super` header's address must not escape at a bound `objc_msgSendSuper2`, Codex disassembled this host's runtime on 2026-12-04 (libobjcMsgSend.dylib in the arm64e shared cache, macOS 27.2: `ldp x0, x17, [x0]` at entry replaces x0 with the receiver, and no path stores the header's address or writes through it; report in its worktree under `work/control-flow-lab/super2/`, read by the integrator, who disassembled the entry and the miss path again with `dyld_info -disassemble` and got the same instructions; all 36 loaded libobjcMsgSend images were compared by Codex; no plain arm64 slice or objc4 source was available, so a non-PAC runtime build is unchecked); wide at -O0), then #120 (narrow), then #124 (wide at ARC -O0). A non-nullary super send with `&self` spilled stays declined.
- Sprint #183, F11-a: landed 2026-12-05, see fixed.md. Sprint #186, F11-b, stack blocks: a reproduction only, no patch.
- Delivered by Codex on 2026-12-05, in its worktree under `work/objc-async/v2/`: `super-scale` (s17-4) landed 2026-12-05, see fixed.md. `nslog-tail` landed 2026-12-05, see fixed.md. Its `pointer-arg` and `superinit-args` investigations ended with no patch.
- Sprints #228 and #229, U02-a and U02-b: landed 2026-12-05, see fixed.md. Left, in issues.md: async-completion-osize-onone.
- s17-5: ObjC constant literals printed as addresses (a lead, reproduction first).
- s17-3: stored properties of a Swift subclass of NSObject not named (a lead, reproduction first).

## Sprints #94, #95 and #96: reproduction agents, dispatched 2026-12-05

- Source: ABI-SPRINTS rows 94 (C07-c, retained self after a method becomes thin), 95 (E09-b, an indirect typed error through await) and 96 (O05-a, destination storage through a proved copy witness).
- Three read-only agents, one per card, against a release build of cbeca137. Each checks first whether the card still reproduces at -Onone, -O and -Osize, then reports a mechanism and an uncompiled diff.
- #95: part 1 of 3 landed 2026-12-05, see fixed.md. Left, not started: the error's fields on the thrown edge (seed them from the buffer's context slot), then the by-address success result (with #87). The agent's designs are in the session scratchpad under `agents/sprint95/REPORT.md`.
- #94: landed 2026-12-05, see fixed.md. Left, in issues.md: thin-clone-float-formal.
- #96: landed 2026-12-06, see fixed.md.

## Sprints #97, #98 and #99: reproduction agents, dispatched 2026-12-05

- Source: ABI-SPRINTS rows 97 (L05-a, a frozen cross-module value), 98 (C07-d, a merged specialization's appended operand) and 99 (A07-a, a Task.value result buffer).
- Three read-only agents against a release build of ed3d3fbe, same rules as #94 to #96. Nothing reproduced or changed by the integrator yet.
- #98: both parts landed 2026-12-06, see fixed.md.
- #99, reported by its agent, not yet checked by the integrator: reproduces at all three levels (`sink(?)` in resume #2 of `useTaskValue`, `libAwaitResults`; a decline). The card's lowering is wrong for `Task<Int, Never>`: the caller awaits the stdlib's `value.getter` with a by-address result in its own context slot and then hops, which is #87 plus a slot carried over a hop. Only `Task<Int, Error>.value` at -O and -Osize inlines to `swift_task_future_wait_throwing`; an uncompiled diff for that narrow shape is under `agents/sprint99/`. Decision pending: land the narrow shape, or leave #99 open behind #87.
- #97: landed 2026-12-06, see fixed.md.

## stable-1.0 M1: measure before fixing, started 2026-12-26

- Source: docs/STABLE-1.0.md, whose eight decisions the owner accepted on 2026-12-26. Base: dev at c74153a1. The first 28 commits were pushed through the gate at 2fc5e4fa on 2026-12-27, when the owner lifted the local-only hold.
- Done and committed (55c250df): `Tools/ghidra-compare/by-level.py` (split by language and level; exits 0 and reconciles with tally.py on scores/2026-12-13 and 2026-12-16; lists the 8 phantom rows) and `Tools/ghidra-compare/wrong-causes.py` (cause per wrong row from its note; 162 builds, none unclassified). scores/2026-12-16 gained WRONG-CAUSES.tsv, a corrected `Wrap.double` row and a correction section in SUMMARY.md. docs/STABLE-1.0.md records the decisions and the measured baselines.
- Evidence used: the corpus rebuilt with corpus/build.sh into the session scratchpad (check.sh: 173 dylibs, 0 not matching), and a release build of c74153a1.
- Findings filed in issues.md: `overflow-guard-folded-silently` (44 Swift builds, reproduced, needs a notation decision), `swift-callee-tail-call-from-signatureless`, `stale-score-rows`.
- First fix landed 2026-12-27: tail-call-exit-in-pseudo-signature (fixed.md). Next: `overflow-guard-folded-silently`, owner-approved notation (`+` checked, `&+` wrapping); first step is a count of fold sites and unguarded arithmetic on the fixtures.
- Q9 measured 2026-12-27 with `Tools/determinism-matrix.py` (d1475d09) at df0b7b52: 1,414 inputs, 38,178 processes, 0 cells differ. Not yet covered: the other commands, the swift-syntax dylibs, the corpus apps.
- Second fix landed 2026-12-27: unplaced-receiver-printed-absent (fixed.md).
- Third fix landed 2026-12-27: conditional-tail-call-dropped (fixed.md). Next: the bare `return` of a signatureless function whose result is unknown (22 C builds), then the overflow notation once the owner chooses.
- Fourth fix landed 2026-12-27: unexplained-store-marker (Q7 by decision 5; fixed.md).
- Q10, 2026-12-27: the gate has a bounded fuzz step (189cd604), first run inside the gate at 2fc5e4fa (116 s, 1,480 runs, clean). The first campaign (4 x 25,000 container mutants, release build of 6ea51071) found a trap in the listing path, 19 crashes in the two runs that finished, all one defect: objdump-listing-repeats-trap, fixed (fixed.md). The restart on that build ended three runs clean (675,000 runs) and found a second trap in the fourth, wide-section-address-trap, fixed in d555b839. The campaign restarts from zero again on that build; metadata mutants follow.
- Q14 landed 2026-12-27 (fixed.md).
- Left in M1: re-render every row scored wrong and confirm or correct its cause; held-out corpus; fuzz in the gate; absolute time and footprint baselines.

## q10-fuzz-campaign-0.30.0-stack, prepared 2026-12-31

- Source: gate Q10 of [STABLE-1.0.md](STABLE-1.0.md). Every count on record was measured on the old Mach-O stack except 50,000 metadata runs on libSample (44845d77). The campaign is owed from zero on the current stack, and the owner cleared the disk for it on 2026-12-31.
- Harness tightened before the long run (owner's review, 2026-12-31; `Tools/fuzz.swift`, sequence `splitmix64-swift/2`): the time limit is 60 s for metadata mutants too, where it was 180 s against the contract's 60; both kinds of mutant go through the same 14 commands, adding `disasm --cfg`, `disasm --json` and `audit`, and `analyze` and `swift-version` for the kind that lacked each; every mutant differs from its seed file, where an edit could write the byte already there and still be counted. `audit`'s documented exit 2 counts as a refusal. Checked on the build of b2e0142f: 120 container and 40 metadata mutants of libSample, 2,240 runs, 0 crashes, 0 over the limit; a binary that dies of SIGSEGV is reported on all 14 commands, and one that exits 2 on 13 of them (all but `audit`).
- Shape: 100,000 container mutants and 100,000 metadata mutants, 25,000 of each from libSample, libReconstruction, libAsyncFns and libObjCAggregateArgs, 14 commands each: 2.8 million runs. Each file's 25,000 are five chunks of 5,000 with their own seed (container 3011 to 3045, metadata 4011 to 4045), so an interruption costs one chunk and a rerun skips the finished ones. Four chunks run at a time.
- Binary: one release build, frozen for the whole campaign: the gate's own build of the commit on origin/dev when the campaign starts. Its SHA-256 is written beside the logs. A robustness fix restarts the campaign from zero on the new build.
- Pass: all 40 chunks end `rc=0` (0 crashes, 0 runs over 60 s). Then Q10's row in STABLE-1.0.md and its evidence table are rewritten with the counts.
- Status: running since 2026-12-31 on the gate's release build of f8262c96 (origin/dev; SHA-256 04d05b4330002620436fe84ecf680a714df52036c58da17ff1d56749d5a26ad1), four chunks at a time under `caffeinate`. A first start on b2e0142f with the old harness ran 20 minutes and was stopped for the tightening above; none of it counts. No robustness change lands on the build under test until the campaign ends; one that must restarts it from zero. 2027-01-01 07:50: 20 of 40 chunks done, 19 clean; container libReconstruction 3024 ended `rc=1` with 2 runs over 60 s and no crash (issues.md, q10-two-runs-over-60s). The campaign keeps running so the metadata chunks still report, and cannot pass as it stands: once the two runs are found, either a fix restarts it from zero or, if they are slow only on a loaded host, the chunk is run again on a quiet one and the record says so. 2027-01-01 12:40: the two runs were one mutant and a real defect, fixed in 815cc8dd (fixed.md). 22 of 40 chunks are done; the run on f8262c96 is left going so its metadata chunks can still report, and none of it counts. The campaign starts again from zero on the gate's build once 815cc8dd and the fixes queued behind it are pushed. 2027-01-01 14:20: stopped by hand at 24 of 40 chunks (23 clean, the one failure above; the four libSample metadata chunks clean, the libReconstruction metadata chunks unfinished). None of it counts toward Q10. It is not restarted yet, on purpose: a review against the Swift compiler source the same day left 62 confirmed soundness rows (issues.md, swift-source-sweep-2027-01-01), each fix needs the full suite, and four fuzz workers beside a suite take it from 13 minutes to 40. The campaign runs from zero on the release candidate's build, when the build has stopped changing; the gate's bounded fuzz step still runs on every push.

## leading-result-buffers (sweep rows 1 to 4), started 2027-01-01

- Source: issues.md swift-source-sweep-2027-01-01, rows 1 to 4 of research/swift-source-sweep-2027-01-01/VERDICTS.md; row 1 checked by the integrator. Soundness: the result buffers of a tuple with an address-only element arrive in x0 (x1) ahead of the formals, and the entry and the call were laid out from x0.
- Reproduced at 97d92acb (release, fixture `libLeadingBuffers`, three levels): `anyInt(Int, Int) -> (Any, Int)` reads `sink(arg1)` and `mem64[arg0] = arg1` for `sink(k)` and the store of k through the buffer.
- Two commits, from an agent's proposal (scratchpad `prep/fixes/g01-result-buffers`, backed up in `.build/prep-2027-01-01.tgz`), each applied, built and verified by the integrator. (1) Entry: `mayTakeUncountedResultBuffers` (a tuple result with an element not proven loadable); such an entry keeps x20 and the float bank and seeds no general register. Renders `sink(?)`, `mem64[x21] = x20`. Tests `LeadingResultBufferEntryTests` (7) pass on the debug build. (2) Call: a call to such a callee places no argument and ends in `…`. Not applied yet.
- (1) landed as 22e8fed8 (fixed.md). Left: (2), with its suite run in CI from a draft pull request (Tools/verify-pr.sh). Known remainder to file: a witness call named by shape still prints the buffers as formals.

