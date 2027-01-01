# swiftdc: working agreement

A Swift-aware Mach-O decompiler for arm64. The goal is a **production**
decompiler: output you can trust without checking it against the disassembly
by hand. The core rule is **decline rather than guess**: a value, name, type,
callee or condition that cannot be proven renders `?` (or stays raw), never a
plausible guess. A wrong render is worse than a missing one, because a reader
cannot tell it apart from a right one.

## Authority hierarchy

When sources disagree, believe them in this order:

1. Current source and tests at HEAD.
2. Git history. `git log -S<symbol>` finds when a behaviour appeared, and
   commit messages carry the reasoning and the numbers.
3. Reproducible measurements: a command anyone can re-run.
4. `docs/research/`: true when written, often stale.
5. Conversation memory: the weakest. A compacted conversation can carry a
   "next task" that already shipped.

When a doc turns out stale, fix it in the same change.

## Priority order

Work on whatever most limits production readiness. Track state in
[docs/PRODUCTION-READINESS.md](docs/PRODUCTION-READINESS.md).

1. **Soundness**: fabricated or misattributed semantics.
2. **Completeness**: silently omitted code or metadata.
3. **Robustness**: crashes, malformed input, unusual binaries.
4. **Determinism**: same input, same output, across processes.
5. **Correctness across optimization levels**: -Onone, -O, -Osize lower
   differently. A fix proven at one is not proven at the others.
6. **Test coverage for every CLI path**, unfiltered and whole-image included.
7. **Diagnostics**: "nothing exists" and "analysis failed" never read the same.
8. **Performance and memory** on large apps and frameworks.
9. **Reconstruction quality**: real, but last.

## The empty-result rule

Never accept an empty or unusually small result until it has been checked
against independent binary evidence: `LC_FUNCTION_STARTS`, the symbol table,
the export trie, or a raw `llvm-objdump` run. A parser bug once printed
`// No functions matched.` for a 446-function dylib, and no test noticed
because every test passed `--function`.

- In code, an empty result consults an oracle before it is returned
  (`DisassembleError.parsedNothing` is the pattern). A `try?` that turns a
  failure into an empty result breaks this rule.
- In diagnostics, one message never covers two causes.

## Map of the code

`Sources/SwiftDecompilerCore` (library) and `Sources/swiftdc` (CLI). Most of
the analysis is in a few large files:

| File | Owns |
|---|---|
| `Disassembler.swift` | Entry points (`disassemble(path:)`, `disassemble(machO:)`, `disassembleStreaming(machO:transform:)`), segmentation and naming, `ReferenceResolver` (names for addresses, C strings, binds, `ChainedFixupTable`), `PerFunctionContext`, `analyzeFunction`, `enrichCallArguments` (argument layout, value rendering, return values, async notes) |
| `ValueTracking.swift` | `ValueTracer`: the forward abstract interpreter over `AbstractValue`; call sites, exit values, branch conditions, loop inductions |
| `Structurer.swift` | `ControlFlowStructure`: if/else/loop/switch structuring, the text-path branch conditions, post-dominators. It runs on its own large-stack `Thread` |
| `Pseudo.swift` | Flat statements, callee-name parsing from annotations, runtime-noise hiding, ObjC send idioms |
| `AsyncFuncletIndex.swift` | Async funclet chains, owners, suspension points |
| `CalleeRegisterSummary.swift` | What a signatureless callee reads and which callee-saved registers it does not preserve |
| `JumpTables.swift`, `CFG.swift` | Switch recovery, basic blocks |
| `FieldMap.swift`, `SelfTypeIndex`, `VTableIndex`, `EnumCaseIndex`, `PayloadEnumCaseIndex`, `ClassTypeIndex`, `MetadataSymbolizer` | Metadata-derived names and layouts |
| `ObjCMetadataIndex.swift`, `ObjCSelectors.swift`, `ObjCArgumentABI.swift` | Objective-C classes, IMPs, selectors, outgoing signatures |
| `CallGraph.swift` | `xrefs`. `CallGraph.sites(of:)` is the slimmed per-function input used when streaming |
| `Probe.swift`, `ProbeEvents.swift` | Instrumentation (below) |
| `MachOPreflight.swift`, `BinaryLoader.swift` | Validation and loading. Malformed input must fail as an error, never a trap |

The pipeline:

1. **Decode.** Unfiltered standalone CLI `--pseudo` and `--structured` views
   stream through Capstone when JSON is not requested. Plain listing, JSON and
   the whole-file array API use llvm-objdump for listing text, with Capstone
   attached for detail. Filtered runs, dyld-cache images and `xrefs` decode with
   Capstone in process.
2. **Segment** at `LC_FUNCTION_STARTS`, symbols and ObjC IMPs.
3. **Analyse** with `analyzeFunction`: tracer, then enrichment. The streamed
   views of a standalone image analyse functions across the cores in batches
   and render them in input order; `SWIFTDC_SERIAL=1` forces the serial loop,
   and a probe run or a dyld-cache image is always serial. Anything analysis
   shares across functions must be read-only or lock-guarded.
4. **Render** from `render`, `renderPseudo`, `renderStructured`,
   `renderCFG` or JSON.

Stages hand facts to each other as notes in `Instruction.annotation`, each
note separated by **two spaces**: `→ name`, `args(…)`, `self=…`, `await=…`,
`cond: …`, `return …`, `let r0 = …`, `jump=…`, `through=…`, `virtual=…`, `invoke=…`, `resume=…`, `resume-abort=…`, `complete=…`, `error-edge=…`. A call's or branch's
callee
is a typed fact, `Instruction.callee`, fixed where its target is named:
a rebuild that only appends notes passes `callee: .kept(insn.callee)`.
Notes still must not look like a name where the fact is derived
(`parsedCalleeName`). Every other note a renderer needs is a typed fact
in `Instruction.facts`, written beside its note: exits, bindings,
`then throw ?`, statements (field writes, `self = …`, `yield`, the
executor hop), `await=`, `jump=`, `through=`, `virtual=`, `invoke=`, `resume=`, `resume-abort=`, `complete=`, `error-edge=`, `cond:`, the loop notes, field reads
and `dispatch=self`. Renderers read only the facts, and a note-only
rebuild passes `facts: insn.facts`. Never find a note by splitting or
searching the annotation: a piece of it can be a rendered string
literal, so a new note that something reads gets a fact.

The whole-image array path holds about 1 KB per instruction. A large app
does not fit in it, so a new whole-image mode should stream
(`disassembleStreaming`) and keep only what it needs.

## Branches, commits, pushes

- Before a new slice, fetch `origin/dev`, inspect `git status` and recent
  history, and compare local `dev` with `origin/dev`. Reconcile divergence
  before feature work; never treat a stale local suite as current dev's suite.
- Develop in the main checkout on `dev`. Do not create additional development
  worktrees. Reuse the existing dedicated integration-gate checkout only for
  validation (`SWIFTDC_GATE_TREE`); never edit feature code there.
- Work on `dev`, which tracks `origin/dev`. Push with
  `git push origin HEAD:dev`. **Never commit to or push master**: merging
  dev into master is the owner's call. Don't push to any other repository
  without asking.
- **One provable behaviour per commit.** The subject is imperative and names
  its axis in parentheses: `Decline a branch whose flags come from an
  unmodelled setter (soundness)`. The axes are soundness, completeness,
  correctness, determinism, speed, memory, diagnostics, validation, tests,
  refactor and docs. A refactor that only enables later work lands on its
  own.
- The body is an engineering record: the symptom (with the real binary and
  function), the mechanism, what changed, the measured numbers, the fixture
  blast radius, then a `Verified:` line naming the tests, the mutation each
  was seen red under, and the suite count.
- No attribution or co-author lines in commits or PRs.
- When several fixes share files, split them into separate commits anyway:
  save the full files, reverse-apply the later hunks, then build and run the
  suite at **each** intermediate state before committing it.

## Verification, exactly

1. **Reproduce first.** Write or reduce a fixture that shows the wrong
   output with the current binary. Keep a release copy of the pre-change
   binary in the scratchpad as the baseline.
2. **Prove the test red.** Mutate the fix away (revert the hunk, or `if false`
   the branch), rebuild, and watch the specific test fail, then restore.
   Mutate each half of a two-part fix separately: a test that only fails when
   both are removed guards neither. If a mutation survives, write a test that
   kills it (a synthetic `CapstoneEngine().disassemble(Data(words), address:)`
   body, or a hand-built `DisassembledFunction`).
3. **Always rebuild before running tests.** `swift test --skip-build` runs
   whatever binary is there. Restoring a source file without rebuilding has
   produced false reds and false greens more than once.

   ```bash
   swift build --build-tests 2>&1 | grep -E "error:|Build complete"
   swift test --skip-build --filter "<test name>"
   SWIFTDC_REQUIRE_FIXTURES=1 swift test --skip-build   # full enforcing suite, before every commit
   ```

4. **Measure the blast radius.** Render every fixture with the baseline and
   the new build (`disasm <f> --structured`, plus `--pseudo` or the plain
   listing when they are affected), diff, and explain every changed line in
   the commit. An unexplained change is a regression until shown otherwise.
   Several "regressions" turned out to be previously wrong renders the fix
   exposed, and those belong in the commit message.
5. **Recheck the real binary** the defect came from. A probe count (below) is
   a cheap measure of how many sites a fix moved.
6. **Survey every entry point**, not the convenient one. `disasm`, `dump`,
   `layout`, `interface`, `objc`, `xrefs` and `analyze` take different paths,
   and a robustness result on one does not carry over.

## Iterating fast

Measured on this host (2026-11-02, see
[docs/PARALLEL-WORKFLOW.md](docs/PARALLEL-WORKFLOW.md)). Plan the cycle
around what a rebuild costs:

| Step | Cost |
|---|---|
| no-op `swift build` | 7 s, nearly all manifest loading and planning |
| body edit, `swift build --build-tests` | about 20 s: one Core object, no test files recompile |
| internal signature edit, `--build-tests` | about 24 s |
| full enforcing suite | about 13 min (787 s, 2026-11-27, 2,228 tests, 6,030 CPU-seconds). `--parallel` changes nothing (Swift Testing already runs concurrently) |
| `Tools/test.sh quick` | about 12 min: the suite without the dyld-cache memory test |
| `Tools/test.sh go` | the 13 Go tests, which nothing else runs (`SWIFTDC_GO_TESTS=1`); with them the suite took 44 min |
| one test file, `--filter 'NameTests\.swift'` | 1.7 s plus its tests |
| `swift build -c release --scratch-path .build-release` after a change | about 70 s |
| release in the shared `.build` after a debug build | about 5 min: every dependency rebuilds |

- **Two scratch paths, always.** Debug and tests in `.build`, release in
  `.build-release`. Never switch configurations in one scratch path.
- **Batch the mutation proofs** with `Tools/mutate.py <table.json>
  --filter '<tests>'`. The table lists each mutation as a file, the exact
  old text (it must occur once) and the new text. The tool applies one,
  rebuilds, runs the filtered tests, restores the file, and ends on a
  rebuild and a green run. It prints `killed`, `SURVIVED` (write the test
  or remove the code) or `BUILDERR` (a mutant that does not compile proves
  nothing) for each, and exits 1 unless every entry was killed. Keep the
  table beside the work until the commit message names what it showed.
- **Blast radius:** `Tools/blast-radius.sh <base> <new> <outdir> --real`
  renders every fixture Mach-O and the toolchain's swift-syntax dylibs in
  all four views with both binaries and diffs them. Renders are cached by
  binary hash, so the baseline is rendered once. Copy each binary out of
  `.build-release` first. The five apps' `--pseudo` still run by hand under
  the memory guard.
- **Cost budget:** the blast radius records instructions retired and peak
  footprint for every render, and `--perf` adds whole-image `disasm
  --structured` and `xrefs --unreferenced` on libSwiftSyntax and
  libSwiftParser. It exits 3, and the gate fails, at +10% instructions on
  any input from 2G, +3% in total, or +50% footprint on an input from
  64 MB, +10% in total (`SWIFTDC_PERF_*`, see the script's header). A
  commit that pays a cost on purpose carries a `Perf-cost: <reason>` line.
  Judge speed by instructions retired, never by wall time on this host:
  two runs agree to 0.1% in total at any load. Counts depend on code
  generation, so compare binaries built the same way.
- **Audit baseline:** `Tools/audit-baseline.py <release swiftdc>` runs
  `swiftdc audit` on every fixture dylib (30 s) and holds each image's
  unexplained stores to `docs/audit/fixtures.tsv`. It exits 1 when any
  count rises and 4 when one falls; after a fix, rerun with `--update`
  and commit the file with the change. The gate runs it.
- **Push only through the gate:** `Tools/integration-gate.sh --push`
  (fast-forward check, cached fixtures, full suite, release build, blast
  radius and cost budget against origin/dev, the receiver audit, the
  audit baseline and a bounded fuzz run, one gate at a time on the host). It tests the
  committed HEAD in its own worktree (`../compiler-gate`), so keep working
  while it runs; never edit in that tree.
- **A stack of commits gets its suites in CI:** `Tools/verify-pr.sh <commit>
  <name>` pushes one local commit as `verify/<name>` and opens a draft pull
  request against dev, where the `ci` workflow runs the enforcing suite
  (about 80 minutes, several at once; this host runs one suite at a time).
  The commit still gets, here and before it is committed, its build, its
  own tests, its mutation proofs, a release build and the blast radius
  against the commit below it. Read each run (`--status`), then `--close`
  it: these pull requests are never merged. A red run means the commit and
  those stacked on it are not done. Nothing reaches dev except through the
  gate, which runs the whole suite on the tip. Use this for a queue of
  independent fixes; a single fix, or one that changes shared analysis,
  runs the suite here first as before. (Owner's decision, 2027-01-01:
  `verify/*` branches and draft pull requests are allowed; pushing
  anything else is not.)
- **Chain the long pipeline in the background:** suite, fixture views, the
  release build, then the apps, in one command. Review the fixture diffs
  while the release build runs.
- **Do not touch a tree while it builds** for a measurement or a release.
  Finish the measurement before changing sources; park unrelated WIP instead
  of creating another development worktree.
- **Ask the analysis, not the render:** `swiftdc lab <binary> -f <name>`
  prints each instruction of the matching functions beside what the
  analysis concluded there: the entry convention and its seeded registers,
  each call's callee, registers and argument layout, each branch condition
  and the exit registers. It reads the probe records of an ordinary
  filtered run, so it shows what `disasm` decided. Use it to find which
  stage went wrong before reading code or diffing renders.
- **Profile before optimizing a run:** `sample <pid> <seconds>` on a release
  run, then sum the call tree by frame. The first such profile found 7.4%
  of a GoodLinks `--pseudo` run re-opening the file as a dyld cache.
  `pgrep -f` matches its own shell: find a compiler with `pgrep -x
  swift-frontend` and check its arguments.

## Fixtures

Everything lives in `Fixtures/Sample/`. The built products are git-ignored.
Run `Tools/fixtures.sh` after a fresh checkout or a fixture edit: it
restores the products from a content-addressed cache and runs `build.sh`
only for an input it has not built before.

To add a fixture:

1. Write the source yourself: a reduction of the shape, never code copied
   from a private app.
2. Add a `build.sh` stanza with an `echo "==> what and why (file, -O)"` line,
   using the optimization level the bug needs. Bugs are often -O or -Osize
   only.
3. Build it once by hand.
4. Write a test named `…IfPresent` that returns early when the fixture is
   missing. `swift test` stays green on a clean checkout, and
   `SWIFTDC_REQUIRE_FIXTURES=1` turns a missing fixture into a failure.
5. Wrap a disassembly in a test with `withStableDependencies { … }`.

A comment in the fixture source names the lowering it exercises and the
true behaviour, for example "`cmp; ccmp …, ge; b.lt`: taken iff
lo <= x < hi".

## Soundness idioms

- When two pieces of evidence disagree (folded addresses, ObjC bindings,
  field-map collisions, merged `Tm` functions), decline. Never pick one.
- A bound that is hit (visit caps, depth caps) must fall back to claiming
  nothing. It must never fall back to the last state it had.
- A register "unknown" is spelled both `.unknown` and absent in tracer
  states. Compare facts, not dictionaries (`sameFacts`).
- Read flags from the last instruction that set them (Capstone
  `updatesFlags`). Carry conditions (`b.hi/hs/lo/ls`) are unsigned and
  render `>ᵁ` and friends.
- A call that returns nothing produces no x0, and a callee takes only the
  arguments its signature or body proves.

## Determinism

`Set`/`Dictionary` order changes with every process (per-process hash seed),
so output must never depend on it. Iterate `.sorted()`, and break `max(by:)`
and `min(by:)` ties explicitly (a post-dominator tie went to hash order:
six runs, six outputs). In-process repetition proves nothing; the only real
check is `DeterminismTests`, which compares separate processes. Add a case
there when a fix touches ordering.

## Instrumentation (`--probe`)

See [docs/INSTRUMENTATION.md](docs/INSTRUMENTATION.md). In brief:

- **Adding a probe** takes an event in `ProbeEvents.swift` plus a call such as
  `Probe.record(.event, at: address, ["key": .int(n)])`. No plumbing: the
  recorder and the current function are task-locals.
- **Categories:** decision, decline, limit, claim and metric. A claim is a
  statement an outside oracle can check.
- **Never let analysis read a recorder.**
  `probeRecordingDoesNotChangeOutputIfPresent` enforces that probes cannot
  change output.
- **Wrap a pass that repeats work in `Probe.muted`,** so its events are not
  counted twice.
- **Carry `Probe.context` across any new raw `Thread`.** Task-locals do not
  cross threads.
- **Use probes to find bugs:** `swiftdc xrefs <app> --unreferenced --probe -
  --probe-summary` gives decline and limit counts across a whole app in one
  run.

## This host: memory and measurement

- 16 GB of unified memory, and runaway runs have crashed it. Guard large runs
  on **footprint**, not RSS (compressed pages leave RSS):
  `Tools/audit/guard.sh <outdir> <kill-MB> -- swiftdc …`. Kill well below
  8 GB, because the guard samples once a second and a spike can be shorter.
- Whole-image array paths, including standalone plain listing, JSON and
  `analyze`, retain decoded instructions (Enchanted debug, 7M instructions,
  would need 7 GB+). The standalone CLI pseudocode views already stream decoded
  functions and retain rendered strings. Measure their actual peak; filter with
  `-f` or use streaming APIs when decoded arrays exceed the guard.
- Measure with a **release** build in its own scratch path (`swift build
  -c release --scratch-path .build-release`, binary
  `.build-release/release/swiftdc`), copied to the scratchpad so later
  edits cannot change it. In the shared `.build`, Swift Build rebuilds
  every dependency (swift-syntax included) when the configuration
  switches: a release build after a debug one took 315 s, against 66 s
  release after release, and the debug build after it 54 s. With its own
  path, a release build after a source change takes about 70 s:
  `/usr/bin/time -l` for wall time and `peak memory footprint`, and `cmp` the
  outputs.
- For A/B runs, alternate the two binaries back to back, at least three
  rounds, and report medians. Don't compile while measuring.
- A measured idea that doesn't beat baseline is reverted and recorded as a
  DEAD END in PRODUCTION-READINESS.md, so it is not retried.

## Docs ship with code

Every behaviour change updates
[PRODUCTION-READINESS.md](docs/PRODUCTION-READINESS.md) in the same commit or
the one right after:

- **FIXED** with the commit hash, the measured before and after, and the
  command;
- **OPEN** with the evidence;
- **DEAD END** with the numbers.

Also update `docs/INSTRUMENTATION.md` when the event catalogue changes.

## Tracking files

Three files in `docs/` say where every known problem stands. They are
updated as part of the work, never afterwards from memory:

- [docs/issues.md](docs/issues.md): everything open that nobody is
  working on, outside the sprints: the sweep triage and anything found
  in passing. It does not list the sprints. A sprint's status lives only
  in [docs/ABI-SPRINTS.md](docs/ABI-SPRINTS.md), and a reader looking
  for the next sprint goes there.
- [docs/in_flight.md](docs/in_flight.md): work that has started and has
  not landed.
- [docs/fixed.md](docs/fixed.md): what landed, newest first, with its
  commit.

The procedure:

1. **Before starting an item**, move it from issues.md to in_flight.md
   (a sprint is not in issues.md: mark its ABI-SPRINTS.md row in flight):
   its id, where it came from, the date, what was reproduced and on which
   commit.
2. **While working**, keep the in-flight entry current: the change so
   far, the files it touches, what is verified, what is left. Update it
   when the state changes, and before any long-running step, so a session
   that dies leaves a true record.
3. **When the commit lands**, add a row to fixed.md (date, hash, id,
   behaviour, guarding test), delete the in-flight entry, and put any
   remainder back in issues.md. These edits go in the code commit or the
   one right after, with the readiness entry.
4. **Anything noticed in passing** gets an issues.md entry the same day,
   under "Found in passing". Record it and keep going: a side finding is
   fixed out of order only when it blocks the item in hand, and the
   in-flight entry says so.
5. **A lead that does not reproduce** is recorded as checked, with the
   date and commit, so it is not chased twice.

Annotate every entry. It names its id, its source (a sprint card, a
sweep, a file read), the evidence (fixture, function, the render), and a
status with the date and commit it was last checked at. "Open" without a
reproduction says "not reproduced". Never mark something fixed on the
strength of a missing symptom: say the symptom was not seen and that no
commit cites it.

The order of work is the sprint queue in
[docs/ABI-SPRINTS.md](docs/ABI-SPRINTS.md), with soundness items from
issues.md jumping it as phase 1 does. PRODUCTION-READINESS.md stays the
engineering record of each fix; these three files are the index of what
is open, moving and done.

## Scoring cadence

The fixture suite only checks what a test pins. The Ghidra comparison
(`Tools/ghidra-compare/`) scores 2,601 builds against the disassembly,
and it catches what no test pins: the 2026-12-08 re-score found a WRONG
render (`Wrap.double`, from 17dbfc33) that 30 commits and a green suite
had carried.

- **Re-score every 30 code commits** since the last `scores/<date>/`
  (count with `git log --oneline <rev>.. -- Sources | grep -vc '(docs)'`,
  where `<rev>` is the `revision` in its RUN.tsv), and before asking the
  owner to merge dev into master. Check the count when starting a slice.
- Re-score only the rows whose render changed (RUBRIC.md, the
  2026-12-08 SUMMARY.md says how), copy Ghidra's columns, total with
  `tally.py`, and commit the new dated directory as a docs commit.
- Every row that goes down is checked against the listing by the
  integrator. A new WRONG is a soundness item: it goes in issues.md the
  same day and jumps the sprint queue.
- A lost detail that stays true (a raw register becoming `?`) is noted in
  the summary, not filed as a regression.

## Privacy: this repository is public

- Never commit a private app's code, string literals, function bodies or
  audit report. Reduce to your own fixture.
- App names and aggregate counts are fine.
- The devices and apps README example uses `example.com` placeholders, never
  a real device capture.
- The app audit harness ([Tools/audit](Tools/audit/README.md)) reads its app
  list from the git-ignored `Tools/audit/apps.conf`.
- `Tools/privacy-check.py` enforces this. The gate runs it on the lines a
  change adds and on its commit messages (`--diff origin/dev --messages`),
  then on the whole tree; `python3 -I Tools/privacy-check.py --explain`
  lists the rules: home paths other than `/Users/you`, installed-app paths,
  email addresses, credential and device-identifier shapes, a quoted source
  path with a line number from somebody else's binary, and session links.
  Run it with `--staged` before a commit.
- The identifiers of the apps under audit are checked only where the
  git-ignored `Tools/audit/private-terms.txt` exists. Build it with
  `Tools/audit/harvest-private-terms.py` after adding an app. A run without
  it prints `private-terms list absent`: that run has not checked app
  identifiers.
- A hit that is acceptable goes in `Tools/privacy-allow.txt` with its
  reason. Never reword a line to get past the guard.
- The guard cannot see an address, a constant or an instruction fragment
  taken from a private binary. Those stay the author's job: quote your own
  fixture, never the app. A corpus app whose own code is quoted comes from
  a public repository whose licence file is MIT, and only symbols of its
  own modules are quoted.
- History is not rewritten to remove what was once committed.

## Gotchas

- SwiftPM warns that `machokitextensions` and `machoswiftsection` have two
  identities: both are pinned to `CamdenBopp` forks (`swiftdc-interim/*`
  branches), MachOKitExtensions for declining a target in zero fill and
  MachOSwiftSection for the `interface` fixes; swift-binary-parse-support,
  swift-fileio and swift-fileio-extra are pinned to `CamdenBopp` forks for
  unaligned reads. MachOKit and MachOObjCSection are upstream by version.
  The warning is expected, and [docs/FORKS.md](docs/FORKS.md) lists each
  fork. Return each to upstream when its change ships there.
- `llvm-objdump` comes through `xcrun`. Capstone 6 builds from source as a
  SwiftPM dependency; there is no Homebrew capstone.
- zsh: `status` is read-only, so use `rc`. An unquoted `$cmd` does not word-split
  (use `${=cmd}`), and a failed glob aborts the command, which once killed a
  memory guard mid-run.
- When piping into `grep` or `tail`, the exit code you see is the last
  command's. Check the real one.

## Build

```bash
Tools/fixtures.sh                       # fixtures from the cache (git-ignored)
swift build                             # .build/debug/swiftdc
swift build --build-tests               # before any `swift test --skip-build`
SWIFTDC_REQUIRE_FIXTURES=1 swift test   # enforcing: a missing fixture fails
swift build -c release --scratch-path .build-release   # for any timing or memory number (never in .build)
```

Requires Apple Silicon. The package uses tools version 6.2 and macOS 15
deployment; the full fixture-enforced suite is verified with Swift 6.4 /
Xcode 27.1. `Tools/ci/environment.sh` requires Swift 6.4 or newer: 6.2.4
fails while building fixtures, and 6.3 is untried.

The emulator oracle (`Fixtures/Sample/emu-oracle`) needs Unicorn
(`brew install unicorn pkgconf`); without it `build.sh` skips it and the
enforcing suite names it. The Go fixtures (`Fixtures/Sample/gofunctions`) need `go` on the path;
without it `build.sh` skips them and the enforcing suite names them. The
tests that analyse them are opt-in (`Tools/test.sh go`): Go is not a target.
`brew install openssl@3` is needed only for the device commands.
