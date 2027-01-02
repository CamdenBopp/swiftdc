# SwiftDC 1.0

Stable release specification. Drafted read-only on 2026-12-26 against `dev` at `c74153a1` (equal to `origin/dev`). The owner accepted its eight decisions the same day ([section 10](#10-owner-decisions)), and milestone M1 started: numbers marked 2026-12-26 were measured for it, the rest are from the records. **Release decision: hold.** The [latest comparison](../Tools/ghidra-compare/scores/2026-12-16/SUMMARY.md) exceeds both wrong-result limits. See [current gaps](#6-current-gaps-in-priority-order).

## How to read this document

Each statement carries one of four labels.

- **Existing**: already a rule in `CLAUDE.md`, the gate, or an owner decision on record.
- **Accepted**: a proposal of this document the owner accepted on 2026-12-26. It binds like an existing rule. Section 10 lists the eight decisions.
- **Proposed**: new in this document and not covered by those decisions. It binds nobody until the owner accepts it.
- **Verified**: observed in this project's records, with the commit.
- **No evidence**: the records reviewed here do not establish the result.

"Gate" means a release blocker. "Target" means a number to report, which the owner may waive.

## 1. The release contract

**Existing.** swiftdc is a Swift-aware Mach-O decompiler for arm64. Its rule is decline rather than guess: a value, name, type, callee or condition that cannot be proven renders `?` or stays raw.

**Accepted (decision 1).** 1.0 makes four promises to a reader.

1. **Nothing shown is false.** Every rendered value, callee, argument, condition, field name and return is provable from the binary.
2. **Nothing is silently missing.** Where swiftdc omits or cannot analyse something, the text says so at that place.
3. **Same input, same output.** Output is byte-identical across processes, runs and core counts.
4. **Bad input fails as an error.** No trap, hang or unbounded memory on any input.

1.0 does not promise that output is complete or pleasant to read. A body full of `?` passes the contract. A body with one invented argument fails it.

My position is that this contract matters more than any recovery percentage. swiftdc is behind Ghidra on bodies fully correct (40.1% against 54.4%) and far ahead on bodies wrong (6.1% against 29.6%). 1.0 should widen the second gap to near zero rather than chase the first.

## 2. Scope

### In scope

- **Existing.** Swift and Objective-C code in arm64 Mach-O: thin and fat binaries, `.app`, `.framework`, `.ipa`, and images in the dyld shared cache.
- **Existing.** Subcommands: `analyze`, `dump`, `interface`, `objc`, `disasm` (listing, `--cfg`, `--pseudo`, `--structured`), `xrefs` (function, `--unreferenced`, `--data`, `--selector`, `--string`), `layout`, `swift-version`, `audit`, `lab`, `score`.
- **Existing.** Optimization levels `-Onone`, `-O` and `-Osize`. A fix proven at one level is not proven at the others.
- **Proposed.** C functions inside a Swift or ObjC image are in scope for soundness (never wrong), not for completeness.

### Out of scope for 1.0

- **Existing.** Go, Chromium-style C++ and other platforms are not targets.
- **Existing.** Code analysis on x86_64 and arm64_32. On x86_64, metadata commands work and plain disassembly shows raw llvm-objdump text. See the [README](../README.md) for command-specific limits.
- **Existing.** FairPlay-encrypted images and relocatable objects are refused with a clear error.
- **Proposed.** `devices`, `apps` and `research` ship as experimental and sit outside the stability promise. Only the two device commands require OpenSSL. The research command runs a native fixture experiment.

## 3. Compatibility and stability

### Host and toolchain

- **Verified.** Builds on Apple Silicon with Swift tools 6.2 and a macOS 15 deployment target. The fixture-enforced suite is verified with Swift 6.4 and Xcode 27.1; 6.2.4 fails building fixtures and 6.3 is untried.
- **Verified.** The README says CI runs the enforcing suite on GitHub's arm64 Xcode 27 preview image.
- **Proposed gate.** 1.0 builds and passes the enforcing suite on a released (non-preview) Xcode, named in the README.

### Input binaries

- **No evidence.** The Swift 6.4 fixture suite does not establish coverage across older compiler releases.
- **Proposed.** 1.0 declares "binaries built by the Swift toolchain in Xcode 27" as supported, and older compilers as best effort under the same decline rule.
- **Verified** (GAPS.md, 2026-12-11). Deployment targets below macOS 15 and iOS 18 lose async funclets. arm64e is partial, and no arm64e code has run under the emulator oracle.
- **Accepted gate (decision 4).** arm64e code is fully supported in 1.0. The gate is an independent oracle fixture set of arm64e code with zero wrong renders. Labelling arm64e experimental is not an option for 1.0. Baseline: no arm64e code has run under any oracle.

### What is stable after 1.0

**Accepted (decision 2).** The CLI and a versioned JSON schema are stable; the library API is not.

- **Stable:** subcommand names, documented options, exit codes, and a versioned JSON schema (a `schema` field, additive changes only within 1.x).
- **Stable in grammar, not in bytes:** the text views. A notation reference defines `?`, `…`, `return // x0 = …`, `mem64[…]`, `&name`, `local_N`, `rN`, `// no fall-through` and every marker. A minor release may render more; it may not change what a marker means.
- **Not stable:** the `SwiftDecompilerCore` library API. Freezing it now would freeze internals the architecture plan intends to replace. It ships as 0.x in spirit.
- **Versioning:** semantic. A fix that turns a wrong render into a decline is a patch release, even though the text changes.

### Dependencies

- **Verified.** Five dependencies are pinned to `CamdenBopp` forks by revision in [Package.swift](../Package.swift). Capstone 6 builds from source.
- **Proposed gate.** 1.0 pins every fork by revision, not branch, and lists each fork's delta and upstream status. Returning to upstream is desirable and not a blocker.

## 4. Functional criteria

Each is a gate unless marked target.

| Id | Criterion | Label |
|---|---|---|
| F1 | Test each supported command and option with valid inputs, including unfiltered whole-image runs wherever supported | Existing rule (priority 6); coverage count: no evidence |
| F2 | An unfiltered run renders every function in `LC_FUNCTION_STARTS`, or prints the coverage warning | Existing; boundaries about 100% in the 2026-12-09 readiness report |
| F3 | An empty result is checked against an independent oracle before it is returned, on every entry point | Existing rule; an audit of every entry point: no evidence |
| F4 | One diagnostic message never covers two causes | Existing rule; known violations listed in section 6 |
| F5 | A function that lost analysis to a cap or budget says so in its text | Done 2026-12-27 for the tracer's iteration cap and state budget (fixed.md) |
| F6 | `--json` carries the callee and the typed facts the text views use | Partly done 2026-12-27 (fixed.md): `callee`, `receiver`, `receiverUnplaced`, `condition`, `storeUnexplained` and a function's `unexplainedStores` are fields. Exits, bindings, loop notes and field reads are still text |
| F7 | `swiftdc --version` prints the version and the source revision | Done 2026-12-27 (fixed.md): `0.0.1 (fdaf31f45d8a)`. The version number itself is still 0.0.1 |

## 5. Quality criteria and thresholds

Baselines are from `Tools/ghidra-compare/scores/2026-12-16` (revision `facc1c96`) unless stated. `Tools/ghidra-compare/by-level.py` (2026-12-26) counts 2,593 real scored builds there. `tally.py` reports 2,601 because it counts 8 totals-table header lines as functions (`tally-phantom-rows`, issues.md): 7 of them land in swiftdc interface wrong and all 8 in swiftdc body declined. Baselines below use the real rows.

### Soundness (gates)

| Id | Threshold | Baseline |
|---|---|---|
| Q1 | Zero open soundness entries in `docs/issues.md` that reproduce. Each entry is fixed, recorded as not reproducing, or listed in the release notes as latent and reachable only by hand-built input | 12 entries tagged soundness at `c74153a1`; a mix of reproduced, unreproduced and latent |
| Q2 | Zero scored rows where swiftdc shows a false value, callee, argument or condition. An argument or receiver a call takes that is absent with no `…` or `?` in its place counts as false (accepted, decision 6) | First pass from the row notes (`wrong-causes.py`, 2026-12-26): 8 builds show a false value or structure (C 3, ObjC 4, assembly 1, Swift 0) and 31 drop a receiver or argument, all in Swift. Not yet re-rendered row by row |
| Q3 | Scored interface wrong at most 13 builds (0.5%) | 34 of 2,593 (1.3%) after one stale row was corrected; `tally.py` says 41 with its 7 phantom rows |
| Q4 | Scored body wrong at most 52 builds (2.0%), each with an issues.md id | 158 of 2,593 (6.1%) |
| Q5 | Emulator oracle: 100% agreement on every rendered exit value and constant condition | About 100% on one fixture family (2026-12-09) |
| Q6 | Stripped naming: zero wrong names | 1 wrong, 20.0% named (readiness 2026-12-11) |

### No silent omission (gates)

| Id | Threshold | Baseline |
|---|---|---|
| Q7 | `swiftdc audit` on the fixtures: every store and call is rendered, hidden by a named rule, or flagged in the function's text | 4,498 unexplained stores across 1,271 images at `c74153a1`, down from 4,553 before `db22d059`. The [baseline](audit/fixtures.tsv) counts 4,164 above a passed address, 333 unclassified and one unresolved. These counts measure findings, not confirmed defects. Since 2026-12-27 every function with such a store says so in both pseudocode views (`unexplained-store-marker`, fixed.md): 4,361 functions on the fixtures and the swift-syntax dylibs, each held to the audit's count by `UnexplainedStoreNoteTests`. Calls, measured 2026-12-27 (`Tools/call-accounting.py`, 1,274 fixture dylibs, 46,751 calls counted as shown): every call with a line of its own has it; of the calls consumed by another statement, 32 leave no trace (30 executor sources of a hop printed `?`, 2 outlined calls) and about 12 are not triaged (`consumed-call-leaves-no-trace`, issues.md) |
| Q8 | No value-returning function renders a bare `return` | Fixed for the tail-call shapes through `facc1c96`; a whole-corpus check: no evidence |

**Proposed precedence.** Q3 and Q4 are ceilings on rubric errors remaining after all false claims and silent omissions have been eliminated. Neither ceiling allows an exception to the release contract. Record the cause and evidence for each remaining wrong score.

**Accepted (decision 5).** Q7 is met first by a marker: a function with an unexplained store says so in its text. Proving extents (architecture phase 4) follows and removes markers; it does not gate 1.0.

### Determinism and robustness (gates)

| Id | Threshold | Baseline |
|---|---|---|
| Q9 | Five separate processes give byte-identical output for every fixture in all four views and JSON, and parallel output equals `SWIFTDC_SERIAL=1` | Passed at `df0b7b52` (2026-12-27): `Tools/determinism-matrix.py`, 1,414 inputs, 38,178 processes, 0 cells differ. To be rerun at the release revision |
| Q10 | A fuzz run of at least 100,000 mutated Mach-O inputs per entry point: zero traps, zero runs over 60 s | The gate has a bounded run since 2026-12-27 (`Tools/integration-gate.sh` step 7: 120 container and 40 metadata mutants of libSample, every entry point). The 100,000-mutant campaign: in progress, see PRODUCTION-READINESS.md |
| Q11 | Full enforcing suite green with zero known flaky tests | 3,251 passed at `db22d059`; two load-sensitive tests on record |

### Optimization levels (gate)

| Id | Threshold | Baseline |
|---|---|---|
| Q12 | Scores are split by level, and the body-wrong rate at `-Onone` and at `-Osize` is each at most 1.5 times the `-O` rate | Split on 2026-12-26 (`by-level.py`, scores/2026-12-16). Swift body wrong: `-Onone` 41 of 463 (8.9%), `-O` 37 of 638 (5.8%), `-Osize` 30 of 433 (6.9%): ratios 1.53 and 1.19, so `-Onone` misses the limit by one build. C: `-O0` 3.2%, `-O1`/`-O2` 9.9% (12.7% on the sanitizer and hardening variants), `-Os` 4.4%. ObjC: 0.0%, 1.4%, 1.8% |

### Performance and memory

| Id | Threshold | Baseline |
|---|---|---|
| Q13 (gate) | The gate's cost budget holds on every commit | [Current budget](../Tools/blast-radius.sh) flags instruction increases of 10% per input from 2 billion instructions or 3% overall, and peak footprint increases of 50% per input from 64 MiB or 10% in aggregate |
| Q14 (gate) | A built-in memory budget: an array-mode run that would exceed it refuses with an error naming the streaming alternative | Built in since 2026-12-27 (`MemoryBudget`, fixed.md): 4,096 MB by default for the listing, `--cfg`, `--json` and `analyze`. The other five commands hold no instruction array and have no refusal. Measured 2027-01-01 at d75e17b7 (`/usr/bin/time -l`, peak footprint) on libSwiftSyntax (12.7 MB, 665,462 instructions) and on `lib_InternalSwiftScan` (170 MB, 27.5 million instructions): `objc` 17 and 64 MB, `layout` 63 and 75, `dump` 77 and 86, `interface` 138 and 87, `xrefs --unreferenced` 209 and 1,172. Only `xrefs` grows with the code, about 41 bytes an instruction, so it reaches 4,096 MB near 99 million instructions (395 MB of code) |
| Q15 (target) | Streamed `--pseudo` and `--structured` on the largest open-source corpus app stay under 4 GB peak footprint | No evidence at HEAD |

### Completeness (targets)

| Id | Target | Baseline |
|---|---|---|
| Q16 | Body correct at least 45% | 40.1% |
| Q17 | Interface correct at least 68% | 66.6% |
| Q18 | Body declined at most 8% | 9.5% |

**Accepted (decision 7).** Q16 to Q18 are targets and never gates. The correctness gates above stay strict. Raising a recovery number under release pressure is how a decompiler starts guessing.

## 6. Current gaps, in priority order

Statuses are per record unless a commit is given. Items marked "not re-rendered" were open in the tracking files and were not checked for this document.

### Blocks the contract (soundness)

1. **Rows scored wrong: 158 body, 34 interface, 162 builds on either axis** (2,593 real rows, 2026-12-26). First classification from the row notes, in [WRONG-CAUSES.tsv](../Tools/ghidra-compare/scores/2026-12-16/WRONG-CAUSES.tsv); a note can be stale, so each count is a lead until its rows are re-rendered:

   | Cause | Builds | Where |
   |---|---|---|
   | Overflow or precondition trap omitted | 44 | Swift only. Reproduced: `addTrap` at -O renders `return (arg0 + arg1)` for `adds; b.vs; ret; brk`. The structured view folds the guard on purpose (`overflow-guard-folded-silently`, issues.md). Notation: the owner chose Swift's spelling on 2026-12-26; a count then showed that marking every unguarded operation `&+` would rewrite about 37,000 fixture lines, and on 2026-12-27 the owner left the choice to the recommendation: mark only the operation that has a check, with one line where the guard is folded. Landed 2026-12-27 (fixed.md); to be re-scored |
   | Receiver or argument of a call omitted | 31 | Swift only, 25 at -Onone. Soundness by decision 6. An unplaced receiver is printed `self: ?` since 2026-12-27 (`unplaced-receiver-printed-absent`, fixed.md); to be re-scored. Left: `unplaced-receiver-closure-formal` and the dropped non-receiver arguments |
   | Result omitted (no return, bare return) | 29 | C 22 (sanitizer builds), Swift 7. Three Swift builds are fixed by db22dc4b, to be re-scored (`tail-call-exit-in-pseudo-signature`) |
   | Store omitted (initial value, buffer, zeroing) | 26 | Swift 17 (string buffers), C 9 |
   | Loop or switch-arm statement omitted | 21 | Swift 10, C 11 |
   | A value or structure shown is false | 8 | C 3, ObjC 4, assembly 1; no Swift row. Re-rendered 2026-12-27: the assembly row (a dropped conditional tail call) is fixed (`conditional-tail-call-dropped`); the four ObjC rows (`setAname:`) print `self->_aname = arg0` for `objc_setProperty_atomic`, a true idiom to dispute at the re-score; `inloop` at -O0 tests a raw register whose updates are not printed (a lost value); the two sanitizer rows end in a bare `return` (result omitted) |
   | Captured parameter omitted from a closure header | 3 | Swift, -Onone |

   Every Swift wrong row is an omission, none a false value. One row (`Wrap.double`) was stale and is corrected.
2. **`escaped-stack-buffer-store`**: partly fixed by `3aa27a7b` (stores at a passed address). Stores above a passed address are still hidden.
3. **`merged-specialization-call-arguments`**: a probably false trailing argument. Reproduced 2026-12-13.
4. **`no-formals-residual-stale-register`**: a false `r0` in a real image. Not reproduced on a fixture.
5. **`value-generic-interface`**: `interface` prints a value generic as a type parameter. It is a defect in a pinned dependency. Not re-rendered.
6. **Receiver omitted from a call** (`pw.Store.first.modify`, three builds, verified `facc1c96`; 25 rows in GAPS.md S-6).
7. **Unmodelled unwinding entries** (`noreturn-unwinding-entries`). No fixture.
8. **Latent items**: `formed-address-check-is-per-function`, `copy-returned-dest-alias`, `swifttail-bl-keeps-x20-x22`, `signatureless-helper-tail-call-return`, `bound-swift-variable-address`, `entry-x8-named-result-without-a-signature`. None reproduced.
9. **One wrong stripped name** (readiness 2026-12-11). Not re-checked.

### Blocks the contract (silent omission and diagnostics)

10. **Unexplained hidden stores** (Q7).
11. **Analysis lost to a bound leaves no marker** (F5).
12. **One marker, two meanings**: `self: ?` covers both "exists, unknown" and "may not exist".

### Blocks the release (evidence)

13. ~~No split of scores by optimization level.~~ Closed 2026-12-26 by `Tools/ghidra-compare/by-level.py`; the numbers are in Q12.
14. No held-out corpus: every fixture was written for a shape swiftdc handles.
15. No oracle for ObjC metadata, Swift metadata, instruction decoding or dispatch names.
16. Fuzzing is not in the gate.
17. The largest app is not in the cost budget.
18. Ghidra's columns were scored once and copied since; the tables are scored by model agents.

### Wanted, not blocking (completeness)

- Values lost at joins and loops (architecture phase 3).
- The frame memory model (phase 4. First slice landed in `3aa27a7b`).
- `void-tail-call-reads-as-unproven` (36 builds) and `tail-call-exit-in-pseudo-signature`.
- About 40 open rows in `docs/ABI-SPRINTS.md` (count from GAPS.md, 2026-12-11).
- Recheck the tuple-receiver item and ARC-1/ARC-2 against [work in progress](in_flight.md) before scheduling them.

## 7. Milestones

Ordered by dependency. I give no dates: this project lands about ten code commits a day, but soundness items do not estimate well.

**M0. Contract accepted.** Done 2026-12-26: the owner accepted all eight decisions in section 10.

**M1. Measure before fixing** (started 2026-12-26; the split by level and the first classification are done). Split scores by level; classify every wrong row by cause and by "false" against "omitted"; add a held-out corpus from the open-source apps; put a bounded fuzz run in the gate; record absolute time and footprint baselines. Exit: every "no evidence" in section 5 has a number.

**M2. Nothing shown is false.** Close Q1 to Q6. Exit: a re-score with zero false-claim rows and the wrong counts under threshold.

**M3. Nothing silently missing.** Markers for unexplained stores and for analysis lost to a bound, then phases 3 and 4 as far as they go. Exit: Q7 and Q8 hold on fixtures and on the held-out corpus.

**M4. Interface freeze** (started 2026-12-27: [NOTATION.md](NOTATION.md) drafted; [CLI-SURFACE.md](CLI-SURFACE.md) lists the subcommands, options and exit codes and `CLISurfaceTests` pins them; `--version` carries the revision. every `--json` output carries a `schema` ([JSON-SCHEMA.md](JSON-SCHEMA.md)). Left: the remaining typed facts as JSON fields (F6), the notation still unwritten, forks listed with their deltas, a changelog)**.** Notation reference, JSON schema version, exit-code table, `--version`, forks pinned by revision, a changelog. Exit: a compatibility test pins the CLI surface and the schema.

**M5. Release candidate.** Full validation (section 8), a fresh re-score, two weeks of soak on the open-source corpus with no new soundness entry. Exit: the checklist in section 9, then the owner merges `dev` into `master` and tags.

## 8. Validation

**Existing**, run on every push through `Tools/integration-gate.sh`:

- cached fixtures, the full enforcing suite, a release build;
- the blast radius in four views with every changed line explained;
- the cost budget, the receiver audit and the audit baseline.

**Existing**, run on a cadence:

- a re-score every 30 code commits and before any request to merge to `master`, with every row that goes down checked against the listing;
- mutation proof for every fix (`Tools/mutate.py`), each mutant seen red.

**Proposed** for the release candidate only:

- the determinism matrix (Q9) and the fuzz run (Q10) at full size;
- every applicable stable command on every open-source corpus app under the memory guard, unfiltered where supported;
- an independent re-score of a 10% sample of rows by a second scorer, and a fresh scoring of Ghidra's columns on the same sample;
- a clean-checkout build and suite on the named release toolchain;
- a privacy sweep: no private app code, string literal, function body or audit report anywhere in the tree or the release notes.

## Status of the gates, 2026-12-27

Measured at `dev` `fa78cdf7`, pushed through the gate on 2026-12-27 in
two batches (`2fc5e4fa`, 28 commits, then 5 more). The gate's own fuzz
step ran both times: 1,480 runs each, 0 crashes, 0 timeouts. Each line's evidence is in
[PRODUCTION-READINESS.md](PRODUCTION-READINESS.md) and
[fixed.md](fixed.md).

| Gate | State | What is left |
|---|---|---|
| Q1 soundness entries | Open | The six the re-score at ab6dbc69 opened are fixed or decided: the carried list naming a loop-invariant register, the `modify` and generic-specialization receivers, the executor call printed twice, the witness-table call with an empty list (98ad25c7) the dropped default argument in `readView` (7ed563c9) the String formal dropped from a call to an extension's method (b66e2c39) the leftover register printed as an argument of a subscript setter (b75b2c0e) and of an extension's member (97d92acb) are fixed; the carried list naming a register only a call clobbers is true as NOTATION.md defines the line (2027-01-01). Still open: the 62 rows a review against the Swift compiler source found and a second pass confirmed on 2027-01-01 (50 wrong renders, 12 silently absent arguments or receivers; issues.md, swift-source-sweep-2027-01-01); 29 of them are fixed as of 6ab5e416 and 33 remain, which by themselves keep this gate far from passing; `reduce` with no `self:` label, which needs the reloaded frame slot that decision 6 defers, and the older entries under "Wrong output (soundness)" in [issues.md](issues.md), most not reproduced since 2026-12-07. Each must be fixed or listed in the release notes as latent with its trigger |
| Q2 no false value | Open | Re-scored 2026-12-30: three rows became false and are fixed (not yet re-scored). The absent receivers above are the known remainder |
| Q3, Q4 wrong ceilings | No wrong row on either axis (scores/2026-12-30 with its follow-ups, last at 6b99e18f) | Interface wrong 0 of 2,593 against a ceiling of 13, from 6 at the third pass: `_c_entry` (73757ed7) and the five closure headers that omitted a capture (7a9e8bf5) are declined now. Body wrong 0 against 52, from 13: the actors sums, the switch loops and `interp`, the merged `sink`, `_c_entry` and sglob_Osize `modeName` (6b99e18f) are fixed and re-scored. The precedence rule is met. These rows were re-scored by the integrator who fixed them; a full independent re-score is owed before the release candidate |
| Q5 emulator oracle | Met on the fixtures (readiness 2027-01-01, built from 6b99e18f) | 1,174 of 1,174 rendered exit values and constant conditions agree with the emulator, across 1,286 images. The fixtures are the only family measured |
| Q6 stripped naming | Met on the fixtures (readiness 2027-01-01, built from 6b99e18f) | 0 wrong of 36,004: 6,087 named, 2,301 partial, 27,616 declined (20.1%). The one wrong name on record (2026-12-11) was a measurement error: two functions folded onto one address, swiftdc gave one true name and the tool expected the other; `measure.py` now accepts any name the unstripped image gives that address |
| Q7 no silent store or call | Stores: met by the note. Calls: 3 leave no trace | The 27 named executor casts are fixed (2026-12-28). Left: the same cast in a stripped image (no name), 2 outlined calls, about 12 not triaged |
| Q8 no bare return | Open | The C function that returns its last call's result, the hidden runtime tail call and the error-catching function are fixed (2026-12-28). A scan of every fixture's structured render finds no bare `return` in the 20,722 functions whose signature returns a value. A second scan for value-returning synchronous functions with no exit line at all found the span that ends in a call, also fixed. The same scans on the 175 comparison-corpus builds in the scratch tree find nothing, and on the toolchain's ten swift-syntax libraries one function in 9,863 (`merged-local-getter-bare-return`). Left: the apps, of which no build is on this host |
| Q9 determinism | Passed at `df0b7b52` | Rerun at the release revision; the other commands and the corpus apps |
| Q10 fuzzing | Container mutants: passed on the old stack. Metadata: the one crash is closed; the campaign on the 0.30.0 stack is one fifth run | Two traps found and fixed (`c2b8f007`, `d555b839`). On the build with both fixes, 100,000 container mutants over four seed files: 900,000 runs, 0 crashes, 0 timeouts (2026-12-28). Metadata mutants (4 x 25,000, 2026-12-28): libAsyncFns and libObjCAggregateArgs clean (250,000 runs each), libSample found a bus error from one byte of a mangled name (typeref-byte-bus-error). The MachOSwiftSection 0.30.0 stack (44845d77) removes it: the crash input exits 0, and 50,000 metadata runs on libSample on its release build are clean (seed 4001, 2026-12-30). Owed on this stack before the gate passes: the other 20,000 libSample mutants, the other three seed files, and the container campaign again, since every one of those numbers was measured on the old stack. They stopped for lack of disk. 2027-01-01: the full campaign on the build of f8262c96 (40 chunks, in_flight.md) failed one container chunk on a real defect, an unbounded listing cost when `__text` lacks S_ATTR_PURE_INSTRUCTIONS, fixed in 815cc8dd; 22 chunks had run. Nothing from that run counts, and the campaign starts again from zero on the pushed build |
| Q11 suite, no flaky test | Green, 3,308 tests; one flaky test | The accessor memory test's bound was rebased on measurements (2026-12-28, fixed.md). `exitFactsMatchTheirAnnotationsOnTheFixturesIfPresent` failed with EBADF twice in about 40 runs (2026-12-13, 2026-12-28) and passes alone. The cause is not found; the test now names its input |
| Q12 levels | Met on the scored corpus. Recomputed 2027-01-01 (`by-level.py scores/2026-12-30`, with the follow-ups through 6b99e18f) | Body wrong is 0 of 2,593 builds, so 0.0% at every level of Swift, C, ObjC and assembly. Body correct by level: Swift 37.4% none, 43.9% speed, 43.6% size; C 36.3%, 18.6%, 36.0%; ObjC 57.4%, 63.8%, 64.3%. The independent re-score before the release candidate has to confirm it |
| Q13 cost budget | Holds on every commit | |
| Q14 memory budget | Met. The listing, `--cfg`, `--json`, `analyze` refuse over the budget; the other five were measured on a 170 MB image (2027-01-01, d75e17b7) and the largest, `xrefs --unreferenced`, peaked at 1,172 MB | `xrefs` has no refusal of its own: it would pass 4,096 MB near 395 MB of code (issues.md, `xrefs-no-memory-budget`). It took 54 minutes on that image with the fuzz campaign running beside it |
| F5 marker for a lost analysis | Met for the tracer's two cliffs (fixed.md, 2026-12-27) | The other limit probes (depth caps, summary caps) decline in place; a count on a large app |
| F6 JSON facts | Partly | Exits, bindings, loop notes, field reads |
| F7 version and revision | Met | The number is still 0.0.1 |
| M4 interface freeze | Partly | Notation now covers async, coroutines, blocks and header notes (2026-12-28) and the jump and closure-entry notes (2027-01-01). Forks listed with their deltas and licences ([FORKS.md](FORKS.md), 2026-12-28). A changelog is drafted ([CHANGELOG.md](../CHANGELOG.md), 2027-01-01). Left: the listing's notes, the flat view's overflow checks |
| arm64e (decision 4) | Not started | An independent oracle fixture set |
| Held-out corpus, soak, released toolchain | Not started | |

## 9. Go or no-go checklist

No-go if any line is unchecked.

- [ ] Q1 through Q14 pass, each with the command and commit recorded in `docs/PRODUCTION-READINESS.md`.
- [ ] The re-score at the release revision shows zero false-claim rows.
- [ ] No new soundness entry was filed during the soak.
- [ ] `docs/in_flight.md` is empty.
- [ ] Every remaining issues.md soundness entry is in the release notes as latent, with its trigger.
- [ ] F1 to F7 hold.
- [ ] The README states supported hosts, toolchains, inputs and every known limit from section 2.
- [x] Forks are pinned by revision and their licences are listed ([FORKS.md](FORKS.md), held to Package.swift by `ForkListTests`).
- [ ] The privacy sweep is clean.
- [ ] The gate passed on the exact commit to be tagged.
- [ ] The supported toolchain and arm64e status meet section 3. All candidate checks in section 8 have recorded results.

After sign-off, the owner merges to `master` and tags the validated revision.

## 10. Owner decisions

Accepted by the owner on 2026-12-26, each as recommended.

1. **The four promises define 1.0:** no false claims, no silent omissions, deterministic output, bounded and graceful failure on bad input.
2. **Stable surface:** the CLI and a versioned JSON schema. The `SwiftDecompilerCore` API stays unfrozen.
3. **Architecture phases 5 to 8 are deferred beyond 1.0.**
4. **arm64e is fully supported in 1.0,** after independent oracle validation with zero wrong renders.
5. **Unexplained stores are marked in the output** before the full memory model exists.
6. **An argument silently absent from a call, with no omission marker, is a soundness defect** (`absent-argument-class-review`, issues.md). Recovery of raw stack-slot reads at exits (`raw-slot-read-at-exit`) is deferred.
7. **Q16 to Q18 are targets only.** The correctness gates stay strict.
8. **Distribution:** a tagged source release. Signed and notarized binaries can follow later.

## 11. Explicit deferrals

Not in 1.0, by design:

- architecture phases 5 to 8 (decision 3): function memory effects, typed statements and a structure tree, values across an await, migration of special cases;
- names for stripped free functions, closures and specializations, which no record in the binary names;
- any learned or model-based naming or typing; if it ever ships, it ships labelled as not a proof;
- code analysis for x86_64, arm64_32, Go and C++ beyond what already declines honestly;
- decryption, and pulling binaries from a device;
- recovery of a raw stack-slot read at an exit (`raw-slot-read-at-exit`, decision 6);
- signed and notarized binaries (decision 8), which may follow the source release;
- recompilable output, local variable names and source-level types;
- beating Ghidra on bodies fully correct;
- a stable library API, a GUI and editor integrations;
- Swift features with no model today (parameter packs, distributed and differentiable functions, dynamic replacement of methods), which render as declines.
