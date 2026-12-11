# Capability and soundness gaps

Compiled 2026-12-11 on dev at a3e63abf.
This is the one place that reads the five sources together:
[issues.md](issues.md), [ABI-SPRINTS.md](ABI-SPRINTS.md),
[PRODUCTION-READINESS.md](PRODUCTION-READINESS.md), the graded scores
(`Tools/ghidra-compare/scores/2026-12-08`) and the readiness report
(`docs/readiness/2026-12-09`).

It is an index, not a second tracker. An item with an issues.md id or a
sprint number is tracked there and only summarised here. The research
that bears on each family is in
[research/literature-2026-12.md](research/literature-2026-12.md); the
last section maps one to the other.

How to read a status:

- **reproduced** means rendered on this build during this pass, with the
  command given.
- **per record** means the tracking file says open and nothing later
  contradicts it. It was not re-rendered.
- **fixture lost** means the reproduction lived in a session scratchpad
  (`agents/sprintNNN/`) that no longer exists. The finding stands as
  recorded; re-checking it needs the fixture rebuilt from the entry's
  description.

Sizes, so the totals reconcile:

| Source | Count | How to recount |
|---|---|---|
| issues.md entries | 214 bullets, about 280 distinct gaps once the bundled entries are split | `grep -c '^- ' docs/issues.md` |
| ABI-SPRINTS rows not finished | 40 open (32 plain `open`, 7 `open: split`, #87 guarded), 1 in flight (#99) | the status column |
| ABI-SPRINTS rows checked as decline only | 56 rows covering 61 sprints, 20 with a named real target | the status column |
| `**OPEN` markers in PRODUCTION-READINESS.md | 257, about 70 read in full this pass | `grep -c '\*\*OPEN' docs/PRODUCTION-READINESS.md` |
| Graded rows | 2,593 real rows: 982 correct, 1,124 partial, 231 wrong, 256 declined | `tally.py`, less the 8 phantom rows below |
| Probe events | 42: 12 decline, 6 limit | `ProbeEvents.swift` |

## The ten gaps that most limit production use

Ordered by the priority list in CLAUDE.md: soundness first, then by how
often the gap fires.

1. **A result that is not returned** (78 graded WRONG rows). A tail call
   whose value is the function's result renders as a statement followed
   by a bare `return`, and a value-returning C function can end the same
   way. The reader sees a Void function. See S-1.
2. **A statement silently dropped** (67 graded WRONG rows). A store to an
   escaping local, a string buffer's initial value, a switch arm's body
   or a loop accumulator is absent with no `…` or `?` in its place. No
   check today would notice: the proposed whole-image invariant audit
   (issues.md `audit-invariants`) is not started. See S-2.
3. **A no-return callee falls through.** `abort()` and the `.cold`
   functions clang outlines are not known to end the path, so one arm
   renders as running the next arm's code. Reproduced this pass. See S-3.
4. **A stale register shown as an argument.** A formal the callee never
   reads prints whatever the caller left in that register. The general
   fix needs a must-write fact the callee summary does not have; the one
   attempt cost 377 true lines. See S-4.
5. **Two values under one register name.** `if (x8 == 0) { if (x8 != 0)`
   is machine-true line by line and false as written. It comes from the
   raw-register condition path, which has no value identity. See S-5 and
   the design limits D-2 and D-3.
6. **Stripped Swift names: 19% recovered.** About half of the declines
   cannot be named from anything in the binary, so the real gap is
   smaller than the metric says and is concentrated in accessors,
   initializers, deinits and members. See C-1.
7. **Values lost at joins, calls and awaits.** `return ?` is the largest
   single cause in the graded table (532 partial and 117 declined rows),
   then elided call arguments (450) and raw registers (440). The causes
   are the missing phi, the missing frame memory model and no value
   transport across funclets. See D-1 to D-4 and C-2.
8. **-Onone and -Osize trail -O.** 22 of the 25 dropped-receiver WRONG
   rows are -Onone; outlined -Osize code loses awaits and returns. The
   scores are not split by level, so the size of the gap is not measured.
   See C-3 and M-4.
9. **Four capabilities have no oracle, and five have a weak one.** ObjC
   metadata, Swift metadata, instruction decoding and witness dispatch
   are unmeasured. Control flow is measured only by switch fixtures. No
   whole app is in any metric. See M-1 to M-6.
10. **Scale cliffs.** The array modes hold about 1 KB per instruction, and
    a function past the tracer's state budget or fixpoint cap loses all
    value analysis with no marker in the text. See P-1 and P-2.

## Soundness

### Wrong renders that are open

| Id | What the render says that is false | Evidence | Status |
|---|---|---|---|
| S-1a | A tail call's Bool result is discarded: `_stringCompareWithSmolCheck(…)(?, ?, 0)` then a bare `return`, beside the other arm's `return // x0 = 1` | issues.md `keypath-equality-tail-call-return`. `swiftc -O` on `struct G { subscript(k: String) -> Int }` with `\G.[s]`; `disasm --structured -f "equality operator"` | fixed 2026-12-11 (fixed.md): the arm reads `return ?` |
| S-1b | A Swift -O or -Osize tail call to a C function renders with no `return` | issues.md `c-tail-call-return`, `osize-outlined-tail-no-return`; 32 graded rows (switch 12, globals 7, linker 4) | per record; fixture lost for the first |
| S-1c | A value-returning C function ends in a bare `return` | 38 graded rows, all in frames. bebd6d76 landed after the score and keeps `return // x0 = ?` here, which would move them to partial | not re-rendered: needs the re-score |
| S-1d | An FP result reported as an x0 comment | 8 graded rows in frames | per record |
| S-2 | A statement is absent with nothing in its place: escaping-local store (18 rows), string buffer initial value (15), switch arm body (15), loop accumulator or async-frame store (14), `fcvtzs` missing from a stored value (14), `objc_setProperty_atomic` tail call read as an ivar store (4), no yield in a `modify` ramp (4) | graded rows; issues.md ASYNCSTORE covers one cause. Eight of these causes (73 rows) have no issues.md entry | per record; filed this pass as `graded-wrong-rows-untracked` |
| S-3 | A no-return callee's path continues into the next block: `f.cold.2()` then `loc_588: f.cold.1()` for `if (x < 0) { puts; abort() }` | PRODUCTION-READINESS "OPEN (soundness), measured" (2026-11-29). `clang -O2` on a function with two `puts(); abort();` arms; `disasm --structured`. `SDKCPrototypes.swift` has no noreturn attribute and nothing propagates one through an in-image `.cold` function | reproduced 2026-12-11; fixed the same day in two commits (fixed.md); the unwinding entries are open as `noreturn-unwinding-entries` |
| S-4 | A register the callee never reads prints as an argument: `emeta.km(r4, arg0)` where the source passes `K.self`; `viaInout(arg0, arg1, arg1)` | issues.md `unread-formal-stale-argument` (reproduced 2026-12-08 on 3b1f0317); DEAD END on 9c35e451 | per record; fixture lost |
| S-5 | Two different values under one register name in nested tests | issues.md `nested-same-register-different-value`, `onone-optional-test-same-register-name`; decision item `s13-1` (`mem64[…] = x8` twice for two values) | per record; fixture lost |
| S-6 | A receiver or self dropped from a call, shown as `f()` | 25 graded rows (collections 15, all -Onone); issues.md RECVX20, `s20-3`, `receiver-other-imports`, ARC-2 | per record |
| S-7 | A module named with one capital letter is read as a generic parameter, so both x0 and v0 are taken as the whole result | PRODUCTION-READINESS 2026-11-29 (`H.floatPair`); related issues.md `module-named-as-type-entry` | per record; no later entry cites it |
| S-8 | `interface` prints a value generic as a type parameter: `vn<A>` for `vn<let A: Int>` | ABI-SPRINTS row 184. The row cites an issues.md id that did not exist; filed this pass as `value-generic-interface` | per record; a MachOSwiftSection printer defect |
| S-9 | A one-instruction thunk to a body of another signature inherits the target's typed render | issues.md `thunk-target-type-names` | per record; a question for the owner |
| S-10 | A key-path thunk helper laid out as the subscript it serves: `mem64[arg0.y] = x20` | in_flight.md `keypath-helper-subscript-signature` | fixed 2026-12-11 in a3e63abf; listed so the count reconciles with the inventory |
| S-11 | A metatype argument shown as absent: `Repro.sink()` | issues.md `metatype-argument-dropped-from-call` | per record; agent only |
| S-12 | A spilled register in a cast or witness slot is not rendered, so a local reads as appended to itself; a raw register redefined by an unrendered load between two tests | issues.md `s12-2`, `s08-3` | per record; agent only |

The overflow trap is a rubric question, not a defect. 36 graded rows are
WRONG because `--structured` folds the checked-arithmetic guard, and
issues.md `overflow-trap-dropped-structured` rules that by design. Either
the rubric or the render should change so the two agree; until then 36
of the 231 are disputed.

Eight issues.md entries are filed as completeness but show an argument
as absent with no `…`, the shape 9227fd24 and cec057a0 fixed as
soundness: `setter-double-newvalue-dropped`, `outlined-read-arity`,
`runtime-cast-target-stripped`, `willthrowtyped-third-argument`,
`thin-clone-float-formal` in part, `s20-1` at -Onone, `s20-3` and
RECVX20. They need a class decision before they are ranked.

### Structural risk: a wrong render is possible, none is shown on compiled code

| Id | Risk | Evidence |
|---|---|---|
| R-1 | Several memory models re-derive frame aliasing (the tracer, preservation, argument-read summaries, address-taken offsets, the async escape proofs). The one native-execution mismatch on record came from this | IR.md step 4, still open |
| R-2 | Facts still travel partly as text: 71 `hasPrefix("` tests remain in the two renderers | IR.md step 1 |
| R-3 | Signature facts parsed from printed names. S-7, S-10 and the function-typed storage entry all went wrong this way; two scanners still count the `>` of `->` | PRODUCTION-READINESS 2026-12-04 "signature facts come from the mangled tree", partly rolled out |
| R-4 | Positional fallback for a callee with no usable signature; the cause of S-4 | ABI-INVARIANTS "one question, answered in many places" |
| R-5 | Proofs that assume the compiler emits no dead write (foreign receivers in x20 and x8, callee-saved preservation). Authored assembly breaks them | PRODUCTION-READINESS "Premises, stated" |
| R-6 | Unmodelled instruction semantics: vector lanes, Float16, `fmadd`/`fmsub`, `ucvtf`. The listed renders decline; nothing audits the rest of A64 | ABI-INVARIANTS row 10; issues.md `s17-6`, `simd-lane-declines` |
| R-7 | A callee without a signature whose callers read x1 still prints x0 as the whole call (`swift_unexpectedError(r0, …)`) | issues.md `two-word-result-other-callees` |
| R-8 | Identical-code folding: a metadata name cannot see a fold partner that has no record | PRODUCTION-READINESS "No metadata-only fix exists" |
| R-9 | Latent items reachable only by hand-built input: `swifttail-bl-keeps-x20-x22`, `copy-returned-dest-alias`, `coro-null-allocator-sp`, `witness-table-ranges`, `funclet-rebuild-flag`, nonsending callee arguments (`s02-5`) | issues.md |
| R-11 | Single-yield functions (`func f() -> yield borrow T`, swiftlang/swift pull request 95325, not yet in a shipped toolchain): a coroutine ramp with a plain function name, and a method descriptor kind that swiftdc labels as an accessor | issues.md `single-yield-functions`; not reproducible on Swift 6.4 |
| R-10 | The loop-body pass's sticky markers have no test that can see them | DEAD END, PRODUCTION-READINESS (2026-11) |

### Bounds, and what happens when one is hit

All six limit probes claim nothing when hit, which is the rule. Two are
cliffs: the tracer's fixpoint cap (`blocks × 64 + 16`) and its state
budget (8,000,000 facts) drop all value analysis for the function, and
the text carries no marker saying so. The largest functions in a large
app are the ones that hit them. Expression depth is capped at 8 (6 for
selects), past which a value is `?`; outlined fragments over 12
instructions stay calls. The full table of 18 bounds, with line numbers,
is in the working notes this register was built from and should move
into INSTRUMENTATION.md.

## Capability

### Design limits that generate most of the declines

| Id | Limit | What it costs | State |
|---|---|---|---|
| D-1 | No edge-indexed phi. A join is a `.select` resolved only for two predecessors or a full `X == k` switch | -Onone if/else-if chains become `return ?`; per-path results lost (issues.md JOIN3, "top root cause") | deferred by design; phase 3 doc |
| D-2 | No value identity. A value is named by where it sits | the -Onone `try` exit, shared epilogues, S-5 | IR.md step 5, nothing shipped |
| D-3 | Types do not flow. A loaded field or call result mid-body has no type | raw unsigned operators, tag bytes printed as numbers | phase 2 deferred |
| D-4 | Per-function analysis with thin summaries: reads, clobbers and preservation, but no memory effects, results or must-writes. Nothing crosses an await, a hop or a callee that takes a frame address | async value transport (issues.md RESUMEPARENT, WRITEBACK, ASYNCSTORE), S-4 | open |
| D-5 | One unprovable formal stops entry seeding for everything after it | 30% of entries unseeded, 12.5% partly (STATUS.md) | narrowed, open |
| D-6 | Field naming needs the receiver type and a trusted layout prefix; the first unresolved field hides the rest | resilient types, existentials, unsubstituted generics | open |
| D-7 | Locals are inlined, never promoted | nested expressions to depth 8, then `?` | a design gap |
| D-8 | A filtered run lacks caller evidence, so `-f` and a whole-image run can render one function two ways | issues.md `filtered-run-lacks-caller-evidence` | open |
| D-9 | Indirect control flow without a proven target leaves holes in the CFG and call graph; `--unreferenced` is not a dead-code proof | over 10,000 unresolved indirect calls in one app | open |

### What the tool itself declines, counted

`disasm --structured --probe <file> --probe-summary` on the toolchain's
libSwiftSyntax (39,033 functions, 137,722 blocks) at a3e63abf:

| Probe | Count | Reading |
|---|---|---|
| `cfg.unresolved-indirect-call` | 2,412 | of 50,816 calls the tracer saw: absent from the call graph (D-9) |
| `cfg.unresolved-indirect-branch` | 1,004 | against 1 recovered jump table. Most are indirect tail calls, not switches; the two are not told apart, so the count overstates missing switch arms |
| `structure.detached-block` | 2,066 | blocks printed as labelled blocks outside the structure |
| `structure.unknown-condition` | 694 | of 6,974 traced conditions: `if (?)` |
| `structure.unreadable-flags` | 658 | flags from an instruction the text path does not model (`ccmp`, `fcmp`) |
| `types.field-unnamed` | 934 | against 5,580 named |
| `decode.skipped-slot` | 3,306 | data in text |
| `structure.depth-goto` | 12 | a limit that is hit: goto-structuring.md recorded zero |
| `values.fixpoint-cap`, `values.state-budget`, `abi.summary-cap` | 0 | not hit on this image |

### C-1: names in stripped Swift binaries

The readiness metric says 20.0% (5,828 correct, 2,135 partial, 1 wrong, 26,435 declined of 34,399; `docs/readiness/2026-12-11`, re-measured for this register. The 2026-12-09 report said 18.2% with 762 wrong, from before two fixes). A replay of its
classifier on 150 of the fixture images (4,279 functions, 80% declined,
0 wrong) splits the declines by the kind of the true name:

| Kind | Share of declines | Can any record name it |
|---|---|---|
| Free functions | 37% | No. Nothing in the image points at them |
| Accessors | 32% | Structurally (slot and kind); by field only when the body provably touches one named field |
| Members, initializers | 10% | Classes and witnesses: by slot and kind. Struct and enum methods: no |
| Compiler helpers, specializations, closures, outlined copies, thunks | about 10% | No, except by fixed signature for outlined helpers |
| Value witnesses, deinits, metadata accessors, one-time initializers | about 11% | Yes, from their records. 117 of 117 deinits are declined today |

So roughly half of the declines (26,435 at the 2026-12-11 measurement) are a ceiling set by the ABI:
`TargetMethodDescriptor` and `TargetProtocolRequirement` carry flags and
an implementation pointer and no name (`include/swift/ABI/Metadata.h`,
with the compiler's own `// TODO: name, type`). The reachable half is
deinits, record-backed helpers, structural slot names, and one source
not yet used: a resilient witness or override whose requirement or base
method binds to an imported `…Tq` symbol. That last one is an inference
from the struct layout and needs a fixture before it is believed.

No other tool reads more here: Ghidra's Swift analyzer marks up data,
IDA 9.4 adds calling-convention attributes, dsdump prints `<stripped>`
with the kind.

### C-2: completeness families, by root cause

Each links to the issues.md ids it covers; counts are graded rows where
the cause shows.

| Family | Size | Ids |
|---|---|---|
| Result value not named (`return ?`) | 532 partial, 117 declined | JOIN3, RESULTS family, `optional-two-register-return`, sprint #139 |
| Call arguments elided or `?` | 450 partial | ENTRY family, sprint #129 (328 SDK prototypes with a small struct before other parameters) |
| Raw register for a value or operand | 440 partial | `s14-5`, `s15-3`, `lazywt-condition` |
| Condition unresolved | 205 partial | probes `structure.unknown-condition`, `structure.unreadable-flags` |
| Constant, string or global as raw bits | 130 partial | `s12-4`, `local-metadata-address-raw`, sprint #244 |
| Stack local unnamed | 99 partial | `escaped-local-store` |
| Unresolved indirect call or jump | 56 partial, 25 declined | `s11-6`, `s11-7`, `witness-tail-call-unresolved`, sprint #179 |
| Identical-code fold left as `sub_…` | 54 declined | `filter-dependent-icf` |
| C leaf rendered as a placeholder | 35 declined | (Ghidra is right on 33 of them) |
| Async value transport | not in the graded set by cause | RESUMEPARENT, WRITEBACK, sprints #182, #185, #174 |
| Hidden effects | not measured | `sprint-144-heap-release`: a release that can run a deinit is hidden as bookkeeping |

Against Ghidra on the body column: Ghidra is ahead in collections,
frames, globals and switch; swiftdc is ahead in strings, objcrt, packs
and linker. Ghidra is wrong where swiftdc is not on 634 rows, the
reverse on 97, both on 134.

### C-3: inputs and language features

| Input | State |
|---|---|
| Architectures other than arm64 | metadata commands only; no arm64_32 |
| arm64e | partial: `blraa` on a slot loaded outside a stub is named from the slot alone; no arm64e code has been run under the emulator oracle |
| Relocatable objects, FairPlay-encrypted images | refused with a clear error, by design |
| Images with no function starts and no symbols | a handful of functions; compact unwind is not read as a boundary source |
| dyld shared cache | a separate serial path; `lab` takes no `--image-path` |
| -Onone | values held in stack slots are lost across joins and calls |
| -Osize | machine outlining breaks per-function assumptions; fragments over 12 instructions stay calls |
| Deployment targets below macOS 15 and iOS 18 | the async prologue reads differently and funclets are lost (sprint #174) |
| Library evolution, sanitizer and coverage builds, back-deployment fallbacks | seen only as declines |
| Swift features with no model | parameter packs and value generics, coroutine frames and the `swift_coro` allocator, dynamic replacement, distributed and differentiable functions, imported ObjC async, exclusivity pairing, capture descriptors: the 40 open sprint rows, 204 to 252 |
| C++ | sprints F13 and O09, open; outside the Swift and ObjC target |
| Features recorded as not built | cross-references by selector, string and data symbol (sprints X01 to X04); block literals; `disasm --json` without `callee` and `facts` |

### Performance and memory

| Id | Limit | Evidence |
|---|---|---|
| P-1 | The whole-image array path holds about 1 KB per instruction: plain listing, `--cfg`, `--json` and `analyze` | a 7M-instruction debug build would need 7 GB on a 16 GB host |
| P-2 | The tracer's state budget and fixpoint cap discard a function's analysis | one WebKit function reached 50M facts before the budget existed |
| P-3 | Time scales with the whole image | a 296 MB app passed a 30-minute cap; measured before streaming landed everywhere, so it needs re-measuring |
| P-4 | A dyld-cache image and any `--probe` run are serial | by design |
| P-5 | No built-in resource budget: safety on large inputs rests on an external guard script | `Tools/audit/guard.sh` |
| P-6 | The largest app is not in the cost budget, so a regression there is not gated | PRODUCTION-READINESS |
| P-7 | The shared-cache symbol index keeps every image's `MachOFile` alive | issues.md `cache-index-retains-every-image`; a lead from another project's measured fix, not measured here |

### Measurement gaps

| Id | Gap |
|---|---|
| M-1 | Unmeasured capabilities: ObjC metadata, Swift metadata, instruction decoding, witness and vtable dispatch names. The last is where recent soundness fixes cluster |
| M-2 | Weak proxies: control flow is `graded:switch` only (if/else, loops and structuring are not measured); aggregate ABI is C stack frames; ARC is noncopyable types only; "semantic modelling" and "value propagation" share one emulator fixture; `boundaries` counts as two capabilities |
| M-3 | No ground truth on a whole app. Images over 8 MB are skipped, and every fixture was written for a shape swiftdc handles: there is no held-out corpus |
| M-4 | No split by optimization level, though priority 5 is parity across them |
| M-5 | The graded tables are scored by model agents; Ghidra's columns were scored once and copied since |
| M-6 | No oracle for call arguments, stored values, field names, async structure or the completeness of a body. The emulator checks x0 exit facts on one fixture |
| M-7 | The stripped metric counts unavoidable declines as gaps and records no example of a decline |
| M-8 | Fuzzing is manual and is not in the gate |
| M-9 | The RE task benchmark is a proposal with no baseline run; DWARF is not used as an oracle |

### Diagnostics

- One marker covers two states: `self: ?` is both "exists, unknown" and
  "may not exist"; an unknown x0 reads "no statement recovered" in one
  function and `return // x0 = ?` in another.
- A bare `return` where the function returns a value reads as Void. This
  is the diagnostics face of S-1.
- A function that lost its analysis to a bound says nothing in the text.
- Async headers: `funclet-ordinal-mismatch`, `shared-resume-funclet-header`,
  and "suspension points, if any, were not recovered" on functions that
  have none.

## Defects in the tracking and measurement found by this pass

| What | State |
|---|---|
| `tally.py` counts a totals-table header line (`tool \| axis \| CORRECT \| …`) as a scored row: 8 phantom rows, each adding one decline to the swiftdc body column. Real totals are 2,593 rows and 256 declined. `measure.py` imports the same function | filed as `tally-phantom-rows` |
| `readiness.txt` shows 762 wrong stripped names, from before 33bf90f0 and 3e52bb40 | regenerated 2026-12-11 (`docs/readiness/2026-12-11`): stripped 20.0% with 1 wrong, overall 72.0% over 17 of 21 capabilities. The graded tables it reads are still the 73a8eaaf scores |
| The sprint agents' fixtures were in a session scratchpad that is gone. Most sweep and sprint items cite them | filed as `sprint-fixtures-lost` |
| Six entries under issues.md "Wrong output (soundness)" were rechecked on 2026-12-06 and 2026-12-07 as "wrong render not reproduced" and still lead the section | noted here; the section needs re-ranking |
| issues.md entries contradicted by fixed.md: `s17-5`, `entry-snapshot-other-fields`, `s15-1`, half of `s11-6`; six closed records still listed | noted here |
| in_flight.md: 22 of 23 entries are finished agent-dispatch records | noted here |
| STATUS.md says adr/ldrb jump tables are not decoded (they are) and its score table stops at f5d702d3 | noted here |
| `OPEN` headings in PRODUCTION-READINESS.md superseded by later entries: `cbnz w21` as `error != nil` (by the 2026-12-02 x21 entry); the foreign struct receiver on authored assembly (in part, sprint F01-a); no-return callees (in part, 5a6510a3 covers the Swift runtime only); `.Type` passed direct and x0 on a typed-throw error path (ABI-SPRINTS marks both fixed); one entry closed by its own last sentence | noted here; the headings still read OPEN |

## Approaches already measured and rejected

Twenty-four DEAD END entries are in PRODUCTION-READINESS.md. The ones
that bear on the gaps above: blanking every formal outside a callee's
may-read mask (377 true lines lost, S-4); identical bodies or a
forwarding `b` as the sign of a hidden fold partner (R-8); the Swift
retain family as identity calls (a call taking nothing three times);
Microlift as a second execution oracle (licence, and no `bl`, `ccmp` or
FP). Read the entry before retrying any of them.

## Research, by gap

Full entries, with how each was verified, are in
[research/literature-2026-12.md](research/literature-2026-12.md).

| Gap | Sources | What to take |
|---|---|---|
| S-1, S-2: results not returned, statements dropped | Dramko et al., USENIX Security 2024 (a taxonomy of fidelity defects); codealign, arXiv 2501.04811 | Tag every graded WRONG row with a taxonomy code. Build the instruction-coverage audit: every `bl`, store and block appears once in the render or is hidden by a named rule |
| S-3: no-return | Meng and Miller, ISSTA 2016 | Treat no-return as an interprocedural fixpoint: a function is no-return when every path ends in one |
| S-4, R-4: argument evidence | Balakrishnan and Reps, TOPLAS 2010 | Callee summaries with must-write and may-read sets |
| Switch recovery and structuring | Enders, Behner and Padilla, ICSME 2025; SAILR, USENIX Security 2024; Phoenix, USENIX Security 2013 | Recover a switch from a cluster of proven conditions on one value, with or without a table. Score structure by control-flow edit distance against the source. Undo named LLVM transformations only under proven preconditions. Do not adopt goto elimination by duplication or synthetic variables |
| D-1 to D-3: joins, identity, types | DIVINE, VMCAI 2007; Retypd, PLDI 2016; TRex, USENIX Security 2025; TIE, NDSS 2011 | Slot boundaries from the union of accesses; access capabilities stored as facts; render a field only when layout and every access agree. Use DWARF from debug builds as the type oracle, reporting conservativeness and distance |
| R-6, M-1: instruction semantics | ASLp, FMCAD 2023; Sail ARMv8-A, POPL 2019 | Differential-test the tracer's transfer function per opcode against Arm's own semantics: the abstract result must contain the concrete one |
| M-6: no oracle for claims | D-Helix, USENIX Security 2024; arm-tv, OOPSLA 2025 | Check each rendered claim against the machine code on recorded emulator states. Every published checker recompiles the output; none checks a decompiler whose output has holes, so this has to be built |
| Bounds and declines | Kinder, Zuleger and Veith, VMCAI 2009; Verbeek et al., PLDI 2022 | Name the per-function obligations and record the failed one as the decline reason; mark a CFG with an unresolved indirect branch as incomplete |
| C-1: stripped names | `include/swift/ABI/Metadata.h` and `MetadataValues.h` in the Swift checkout; objc4 `objc-runtime-new.h`; FLIRT and WARP | Name from records first; print structural slot names in a separate count; report per image how many functions have no record against how many analysis declined |
| Learned naming, LLM output | VarBERT, S&P 2024; DIRTY, USENIX Security 2022; DecompileBench, 2025 | Never a render source: they are statistical. Borrow their metrics only |
| Async, coroutines, key paths, packs, typed throws | `lib/IRGen/GenCall.cpp`, `GenCoro.cpp`, `GenPack.cpp`, `GenKeyPath.cpp`; `docs/ABI/KeyPaths.md`; SE-0474, SE-0507, SE-0413, SE-0393 | The file and line for each open sprint's ABI question is in the literature doc, section 3 |

No peer-reviewed work on decompiling Swift was found. The oracles have
to come from the compiler side: source, SIL and IR, DWARF and emulation.
