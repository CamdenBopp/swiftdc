# Architecture plan: shared analysis under the reconstruction rules

Written 2026-12-13 at 09d893d7, in answer to an outside review that
proposed eight architectural changes. This is a plan. Nothing in it has
been built. It says what swiftdc already has for each proposal, what is
missing, the order to build it in, and how each step is proven.

Line numbers were read at 09d893d7 and will drift. The authority order
in CLAUDE.md applies: where this file and the source disagree, the
source is right and this file gets fixed.

## Summary for the owner

The review is right about the main point. Most of the remaining wrong
and incomplete output comes from a few shared weaknesses, and fixing
those once is worth more than another round of narrow rules.

It is wrong, or out of date, on three details:

- swiftdc already has part of every proposal. The work is to finish and
  connect what exists, which is cheaper than the review's effort column
  suggests for some rows and harder for others.
- "Add SSA" as a rewrite of the value tracker is the wrong shape. A
  side table that answers "which instruction produced this value" gives
  nearly all the benefit and does not disturb the tracker's proofs.
- Merging values at a join does not by itself raise the switch score.
  That score is limited by the structurer, which builds text directly
  and has no tree to reason about.

The order I recommend:

| Phase | What it builds | Why this position |
|---|---|---|
| 0 | Three decisions from you, baselines | Unblocks phases 1 and 3 |
| 1 | An auditor that accounts for every call, store and block | Finds defects no test pins, and guards every later phase |
| 2 | Value identity, built beside the tracker, changing no output | Replaces about 22 hand-written backward searches |
| 3 | Values kept at joins and around loops | The largest block of `return ?` |
| 4 | One memory model with must, may and never alias | Dropped stores, values read through pointers |
| 5 | What each function reads and writes through its pointers | Makes phase 4 survive a call |
| 6 | Typed statements and a structure tree | Switch and loop structure, the auditor's exact mapping |
| 7 | Values carried across an await | Async bodies |
| 8 | Move collections, C++, closures onto the shared layers | Deletes special cases |

Phases 1 and 2 change no rendered output except where the auditor
finds a defect that then gets its own fix. Phase 6 can start any time
after phase 1 and runs beside 3 to 5.

The decisions I need are at the end, under "Decisions for the owner".

## What the measurements say

From scores/2026-12-13 (233e9c48, 2,601 function builds) and
docs/readiness/2026-12-11:

| Measure | Value |
|---|---|
| Bodies correct / partial / wrong / declined | 1,056 / 1,113 / 184 / 248 |
| Body correct | 41% (Ghidra 54%) |
| Body wrong | 7% (Ghidra 30%) |
| Body partial or declined | 52% (Ghidra 16%) |
| graded:switch | 35.7% |
| graded:frames | 40.7% |
| `return ?` among partial and declined rows | 532 and 117 (GAPS.md gap 7) |
| Results not returned | 78 wrong rows (gap 1) |
| Statements silently dropped | 67 wrong rows (gap 2) |

The review's reading holds: wrong output fell from 18% to 7% in a month
while correct output rose from 33% to 41%. The tool declines well and
recovers slowly. The 52% partial-or-declined row is the target of this
plan, and the 7% wrong row is the constraint on it.

One figure in the review I have not checked: "4% of collection bodies
fully correct". The plan does not depend on it.

## What exists today, by proposal

| # | Proposal | Exists | Missing |
|---|---|---|---|
| 1 | Value identity | Call results carry their call's address (`callResult(site)` and six siblings). Nothing else has an identity. | An identity for every computed value. About 22 helpers search backward for "what wrote this register" (`callLastWriting`, `systemRegisterLastWriting`, `writebackMovedSites`, `lastFlagWriter`, `resolve(_:before:in:)` and others), each with its own stopping rules. |
| 2 | Merging at joins | `meet` (ValueTracking.swift:3325) keeps a value only where every path agrees and drops it otherwise. Three later passes rebuild a `.select` for a two-armed diamond, an acyclic region and a constant switch. | A value at a join whose condition cannot be recovered, a three-way join that is no switch, and any join inside a loop are all dropped. docs/research/phase3-edge-indexed-phi.md designed this and deferred it for want of a consumer. |
| 3 | Memory model | Stack slots with value, width and register file. May-write footprints (`FrameMemoryEffect`). Escape markers that only grow. Separate models for self fields, argument fields, the result buffer and async context slots. | No must-alias and no "never alias" between pointers. A value read through a pointer (`.loadedFrom`, `.loadedThrough`) is thrown away as a value by `sanitizeValue`. Each memory kind has its own forgetting rules. docs/IR.md marks the frame memory model OPEN. |
| 4 | Function summaries | `CalleeRegisterSummary` has about 35 fields, computed by worklist fixpoints over the call graph, with a cap that falls back to claiming nothing. No-return, result evidence and caller-proven results exist. | Memory effects are a must-write list for straight-line bodies only (`CalleeMemoryEffect`: a load, call or branch declines the whole summary) plus three coarse flags. No may-write set per pointer argument. |
| 5 | Loop values | One back edge, a counter of the form `i ± constant`, stack accumulators, straight-line laps (`resolveLoopInductions`, `loopRegisterUpdates`). | Two back edges, a loop entered in two places, a register accumulator in a body that stores or calls, any non-linear step. |
| 6 | Async transport | `AsyncFuncletIndex` builds chains, suspensions and transfer edges. `asyncChainSlots` proves a context slot across funclets when it has one store and a portable value. | Any await of a callee that is not a leaf declines every slot in the chain (`unproved-transfer-effect`). Funclets render as separate functions. |
| 7 | IR | `Instruction.facts` holds typed slots, each wrapping a rendered String. `AbstractValue` is the only expression tree. docs/IR.md records four shipped steps. | Statements and expressions are strings. Pseudo.swift and Structurer.swift build `[String]`, and the structurer finds labels and terminators by `hasPrefix`. There is no statement type and no structure tree. |
| 8 | Auditor | Whole-fixture tests for facts matching notes, unmodelled writes, gotos having labels, determinism. An emulator oracle checks returned x0 values and constant conditions. A `render.memory-write` probe labels each plain store. | Nothing checks that every call is rendered or hidden by a named rule, that every store is accounted for, or that every block appears. issues.md `audit-invariants` proposes it and is not started. |

## Rules every phase keeps

These come from CLAUDE.md and are restated because large internal work
is where they get broken.

1. **Decline rather than guess.** A new layer that cannot prove a fact
   yields unknown. "May alias" is treated as "does alias" for
   forgetting and as "unknown" for reading.
2. **A cap that is hit claims nothing.** Never the last state reached.
3. **Shadow first.** A new analysis runs beside the old one, changes no
   output, and is compared with the old one on every fixture by a test.
   Output moves to it one consumer at a time, each in its own commit.
4. **One provable behaviour per commit**, mutation-proved, full suite,
   blast radius explained line by line, pushed through the gate.
5. **Cost budget.** The gate fails at +3% instructions in total. A
   per-function table that is thrown away after the function renders is
   the only shape that fits the whole-image paths (about 1 KB per
   instruction today). A phase that costs more carries `Perf-cost:` and
   says what it bought.
6. **Parallel analysis stays read-only.** Anything shared across
   functions is built in pass 1 and frozen (`PerFunctionContext`).
7. **Determinism.** Every new table iterates sorted. Each phase adds a
   `DeterminismTests` case.
8. **The old path stays** until the new one is at least as sound on the
   fixtures, the emulator sweep and a re-score. Then the old one is
   deleted in its own refactor commit.

## Phase 0: decisions and baselines

No code. Three open questions block later phases, and each is the
owner's call (see the end of this file).

Baselines to record before phase 1, so every later phase is compared
with the same numbers:

- scores/2026-12-13 totals, already committed.
- `Tools/readiness/measure.py` at the phase-1 starting commit.
- Probe decline and limit counts from `swiftdc xrefs <image>
  --unreferenced --probe - --probe-summary` on libSwiftSyntax and
  libSwiftParser.
- Cost: instructions retired from `Tools/blast-radius.sh --perf`.

## Phase 1: the accounting auditor

**Goal.** For every function, every machine operation that matters is
in one of four states, and the tool can say which:

1. rendered as a statement;
2. folded into another statement (an argument set-up, a compare folded
   into a condition);
3. hidden by a named rule (runtime noise, a prologue save, a spill the
   function reads back, a checked-arithmetic guard);
4. unresolved, and shown as unresolved.

An operation in none of them is a finding. This is the check that would
have caught the 67 dropped statements, and the dropped store
`buf[63] = 0` that was reproduced on 2026-12-13 (in_flight.md
`escaped-stack-buffer-store`).

**Operations audited.** Calls and tail calls, stores, returns with the
registers the signature says are results, traps, and basic blocks.
Register arithmetic is not audited on its own: it is audited through
the values that reach a call, store, branch or return.

**Step 1.1: events (diagnostics).** New probe events, no output change:

- `render.call` with `disposition`: `rendered`, `hidden` plus the
  rule's name, `folded`, `unresolved`. Today hidden calls are only
  counted locally in Pseudo.swift (`hiddenCalls`).
- `render.memory-write` already exists with a `level`. Add `rule`
  naming why a non-shown store is hidden: `prologue-save`, `spill`
  (loaded back by the function), `outgoing-argument`, `result-buffer`
  (shown by the return), `context-header`, `dead` (overwritten before
  any read or call).
- `render.block` with `disposition`: `rendered`, `folded` (a trap block
  folded as a guard), `unreachable`, `dropped`.
- `render.exit-result`: for each exit, each result register the
  signature declares and whether the render states it.

Every hiding rule that exists today gets a name. A rule that cannot be
named is the first class of finding.

**Step 1.2: the audit command (validation).** `swiftdc audit <image>`
streams functions (`disassembleStreaming`), collects the events, and
prints per image: operations by disposition and rule, and every
operation with no disposition. JSON with `--json`. It must run on a
large app under the memory guard, so it keeps counts and findings only.

**Step 1.3: the fixture invariant (tests).**
`everyOperationIsAccountedForOnTheFixturesIfPresent`. It starts with an
allow-list of today's findings, generated by the command and committed.
The test fails when a finding appears that is not on the list, and when
a listed finding disappears without the list being updated. The list
shrinks as defects are fixed; it never grows without a commit that says
why.

**Step 1.4: triage (docs).** Group the findings by cause in issues.md.
Each group is a soundness item, and it jumps the queue as soundness
items do. Expect the dropped-store, dropped-receiver and unreturned
result groups from the 2026-12-13 triage to appear here with exact
counts across all 430 fixture images instead of 162 graded rows.

**Step 1.5: emulator oracle for stores (validation).** The oracle
already reports "memory words" and calls out of the image. Extend
`sweepAgainstEmulator` so a rendered store `memN[addr] = v` with
constant or argument-derived operands is checked against the word the
machine wrote. This makes rendered stores a checked claim, as returned
values already are.

**What the auditor is not.** It proves accounting, not equivalence. A
store rendered with the wrong value passes 1.3 and is caught only by
1.5 where the emulator can run it.

**Proof.** Each rule name is mutation-tested: remove the rule, the
operation it hid becomes a finding. The audit is run on two real apps
under `Tools/audit/guard.sh` before it is called done.

**Size.** About 8 to 12 commits. Risk is low: no render changes.

## Phase 2: value identity, in shadow

**Goal.** Any consumer can ask, for a register or stack slot at an
instruction: which definition reaches here? The answer is one
definition, a join of several, or the function's entry.

**Design.** A per-function table, `Definitions`, built from Capstone's
operand read and write sets over the existing `FunctionCFG`:

- A definition is `(instruction address, location)`. Entry values are
  definitions at the function's start address. A call defines the
  registers its callee may write (from the summary; all caller-saved
  when unknown).
- Reaching definitions by the classic forward dataflow. At a join where
  two different definitions reach, the table records a join definition
  `(block start, location)` whose inputs are indexed by predecessor
  edge. This is the phi of the literature, kept out of `AbstractValue`
  for now.
- Dominators and the dominance frontier, computed once per function
  (Cooper, Harvey and Kennedy's iterative algorithm). Only
  post-dominators exist today (`Structurer.postDominators`).
- Copies are followed: `mov x19, x0` makes x19's definition a copy of
  x0's, and the query can return the root.

This is deliberately not a rewrite of `ValueTracer` into SSA form. The
tracer's state, its meet and its declines stay exactly as they are. The
table answers identity; the tracer answers value.

**Step 2.1 (refactor).** Dominators and dominance frontiers in
`FunctionCFG`, with a test against a brute-force definition on every
fixture function.

**Step 2.2 (refactor).** `Definitions`, with unit tests on hand-built
bodies (`CapstoneEngine().disassemble(Data(words), address:)`).

**Step 2.3 (validation).** Shadow comparison,
`definitionsAgreeWithTheTracerOnTheFixturesIfPresent`: wherever the
tracer holds `callResult(site)` for a register, the reaching definition
must be that call or a copy chain from it. Wherever the tracer holds
any known value, exactly one non-join definition must reach, or a join
whose inputs the tracer resolved to the same value. A disagreement is a
bug in one of the two, and each one found gets an issues.md entry.

**Step 2.4 (refactor, one commit per helper).** Replace the backward
searches with table queries, starting with `callLastWriting`,
`systemRegisterLastWriting`, `lastFlagWriter` and
`Structurer.resolve(_:before:in:)`. Each replacement must be
output-identical across the blast radius. Where the table gives a
better answer than the scan did (the scan stops at block starts; the
table does not), that is a behaviour change and lands separately with
its own test.

**Step 2.5 (soundness).** Use identity to close GAPS.md gaps 4 and 5:
a stale register shown as an argument, and two values under one
register name. The rule: a raw register name is printed only when the
definition reaching the use is the one a visible statement names.
Otherwise `?`. `named(_:stored:)` in `memoryWriteStatement` already
does a narrow version of this.

**Cost.** Reaching definitions over about 40 locations per function is
a bit-vector pass. Budget: under 2% instructions in total. If it
exceeds that, build the table lazily, only for functions where a
consumer asks.

**Size.** About 25 to 35 commits, most of them the one-helper
refactors. Risk is low to medium.

## Phase 3: values at joins and around loops

**Goal.** A value that differs between paths is kept and rendered as a
variable assigned on each path, instead of being dropped to `?`.

**Design.**

- New `AbstractValue.joined(block:location:)`, carrying the join
  definition's identity from phase 2. `meet` produces it where it drops
  a key today and the phase-2 table has a join whose every input is a
  known, renderable value.
- Rendering: a declared variable. The structurer emits `v = <input>` at
  the end of each predecessor arm and uses `v` after the join:

  ```
  var v1
  if (arg0) { v1 = 10 } else { v1 = 20 }
  return (v1 + 5)
  ```

  Where a `.select` can be built (the condition is known), it still is,
  since `arg0 ? 10 : 20` reads better. `.joined` is the fallback that
  today is `?`.
- An input that is unknown on one path makes the whole join unknown.
  No partial joins.
- Loop headers are joins whose inputs include a back edge. `.local(id)`
  already is this for one counter shape. Generalise: a header join
  whose back-edge input is an expression over the join itself is a
  loop-carried variable, rendered as an update statement at the latch.
  Covers register accumulators, two back edges (`continue`), and bodies
  that call or store, which `loopRegisterUpdates` declines today.

**Steps.**

1. `.joined` produced and rendered for acyclic two-way joins with no
   recoverable condition (completeness).
2. N-way joins that are not constant switches (completeness).
3. Joins at loop exits (completeness).
4. Loop-carried registers in bodies with calls, gated on the callee
   summary proving the register preserved (completeness).
5. Two back edges (completeness).
6. Retire `resolveDiamondSelects`, `resolveAcyclicSelects` and
   `resolveSwitchSelects` as separate passes once `.joined` plus a
   condition lookup reproduces them (refactor).

**Dependency on phase 6.** Emitting assignments at the end of arms is
awkward while the structurer returns `[String]`. Steps 1 to 3 can be
done with the existing binding facts (`loopEntryDeclarations` is the
precedent). Steps 4 to 6 should wait for the structure tree.

**Proof.** The emulator sweep checks returned values, so every
`return ?` that becomes `return v1 + 5` is a checked claim where the
function can be run. Fixtures at -Onone, -O and -Osize for each shape.

**Target.** The 532 partial and 117 declined rows that end in
`return ?`. I will not predict a number; phase 2.3's disagreement count
and a sample of 50 of those rows, classified by cause before this phase
starts, will say how many are joins and how many are memory.

**Size.** About 15 to 25 commits. Risk is medium: this is the first
phase that moves much output, so each step needs a full re-score of the
rows it changes.

## Phase 4: one memory model

**Goal.** One answer to "what does this load read, and has anything
that may alias it been written since", used for stack locals, object
fields, pointer arguments, globals, the result buffer and async
contexts.

**Design.**

- **Regions.** Every address the tracer can name belongs to a region:
  the function's frame (split into objects, below), an argument
  pointee `arg i`, `self`, a fresh allocation by its call site, a
  global by address, the indirect result, an async context. Anything
  else is region `unknown`.
- **Alias relation between two accesses:** `must` (same region, same
  offset and width), `never` (two regions proven disjoint, or the same
  region with non-overlapping byte ranges), `may` (everything else).
  Disjointness is proven only by: a fresh allocation against anything
  older; the function's own unescaped frame object against anything;
  two different globals. Two pointer arguments are `may` unless the
  language says otherwise (Swift `inout` exclusivity is a candidate
  proof, to be checked against the compiler source before use).
- **Frame objects.** The frame is split into objects by evidence:
  prologue save slots, slots the function loads back, an escaped
  address with a proven extent (a size argument to `memset`, `memcpy`
  or an allocation probe, a type's size from metadata, the next object
  above). This replaces the "nearest escaped address at or below" guess
  that the 2026-12-13 experiment needed three attempts to narrow.
- **Memory versions.** Each store to a region makes a new version of
  that region's contents at that offset; a store that `may` alias makes
  a new unknown version of everything it may touch. A load names the
  version it reads. A loaded value is then an identity like any other,
  and `.loadedFrom(base, offset)` can be a value, not only a call
  target, when the version it read is still current at the use.
- **Stores as statements.** A store is rendered unless a named rule
  hides it (phase 1's rule names become this model's queries): it is
  loaded back by the function and never escapes (a local), it is
  overwritten before any read, call or exit (dead), or it is a save.

**Steps.**

1. Region and alias types, with the existing stack model expressed in
   them, output-identical (refactor).
2. Frame objects with proven extents (refactor, then completeness for
   stores into an escaped object: the in-flight item lands here in its
   principled form).
3. Self fields, argument fields and globals moved onto regions, one at
   a time, output-identical (refactor each).
4. Loaded values as values: `return s->n + a` renders the read instead
   of `?` (completeness). Gated on decision 1 below.
5. Must-alias store-to-load forwarding through a pointer:
   `p->x = 5; return p->x` (completeness).
6. The `self` never-aliases-other-pointers assumption, which the
   survey could not find a proof for, is either proven or removed
   (soundness). This is checked first, before any other step.
   Checked 2026-12-14: it was false for a class or in-place `self`
   (`let old = a; p.pointee = 5; return a + 3 * old` rendered both
   loads as `self.a`), and is removed: a store through another
   pointer forgets field names. Fields of an argument object already
   did. See PRODUCTION-READINESS.md, same date.

**Proof.** Emulator checks for rendered loads and stores (phase 1.5).
For alias claims, fixtures built to alias on purpose: the same pointer
passed twice, a pointer into the function's own frame passed back in, a
field address stored in the object. Each must render the conservative
result.

**Reference.** Value-set analysis (Balakrishnan and Reps) is the
standard design; docs/research/literature-2026-12.md lines 428 to 475
cover it. Full VSA is more than is needed: regions with constant
offsets, no strided intervals, is the starting point.

**Size.** About 30 to 45 commits. Risk is high: this replaces the part
of the tracer where the open soundness bugs have been.

## Phase 5: function effects

**Goal.** At a call, know what the callee may and must write, so the
phase-4 model forgets only what it has to.

**Design.** Extend the per-function summary with, for each pointer the
function receives (argument registers, x8, x20, x22):

- `mayWrite`: byte ranges relative to the pointer, or `anything`;
- `mustWrite`: ranges written on every path to a normal return;
- `mayRead` and `escapes` (stored somewhere that outlives the call);
- `mayWriteGlobals` and `mayWriteUnknown`.

An imported function with a known prototype gets its effects from a
small table (`memcpy` must-write `[0, n)` of its first argument, and
so on) kept beside `SwiftRuntimeSignatures`. An unknown callee gets
`anything` for every pointer it is handed and for everything escaped.

Computation: phase-4's model run per function in pass 1, closed over
the call graph by the same worklist the register summaries use, with
the same rule on a cap (the unsettled functions and their callers claim
`anything`). Recursion: least fixpoint for may-sets, and must-sets are
dropped to empty on a cycle.

**Steps.**

1. May-write per pointer argument for bodies with branches and loads,
   replacing the straight-line-only `CalleeMemoryEffect` (refactor, then
   completeness as callers keep more).
2. Must-write, used for: an indirect result the callee fills, a C++
   constructor's object (replacing the block-local `constructedObject`
   rule from 0a9edc7b), an initializer's fields.
3. The import table.
4. Escapes, feeding phase 4's disjointness proofs.

**Memory cost.** Summaries are held for every function in the image
during pass 2. Ranges must be small fixed arrays (the frame-reach code
already caps at 8 points and widens past it).

**Size.** About 20 to 30 commits. Risk is medium.

## Phase 6: typed statements and a structure tree

**Goal.** Renderers consume data, not strings. This continues
docs/IR.md, whose steps 1 to 4 shipped.

**Design.**

- `Expr`: a rendered-form expression tree made from `AbstractValue` at
  the point enrichment renders today, keeping names and bindings
  resolved. Call arguments become `[Expr]`.
- `Statement`: `assign(target, value)`, `call`, `store`, `return`,
  `throw`, `trap`, `yield`, `hop`, `unresolved`. Each carries
  **provenance**: the instruction addresses it accounts for. This is
  what turns the phase-1 auditor from event counting into an exact
  mapping.
- `Node`: `sequence`, `if`, `switch`, `loop`, `break`, `continue`,
  `goto`, `label`, `block(statements)`. The structurer returns a tree
  and one small emitter prints it. Today's `hasPrefix("goto ")` checks
  become pattern matches.

**Steps.** Each is output-identical, proven by the blast radius being
empty:

1. `Statement` behind `pseudoStatement(of:)`, which keeps returning the
   same text (refactor).
2. `Expr` for call arguments and exits (refactor).
3. Structurer builds `Node` and prints it (refactor). This is the large
   one: split by construct, sequence and if first, then loops, then
   switch.
4. String post-passes (`foldSwiftIdioms`, `readsWord`) become tree
   rewrites, one per commit (refactor).
5. JSON output gains the tree under a new key, without changing the
   existing keys (completeness).

**What it unlocks.** Switch structuring work on a tree (the 35.7%
score), assignments at arm ends for phase 3, and an auditor that can
say which statement covers which instruction.

**Size.** About 30 to 40 commits. Risk is medium, with one hazard: a
refactor this wide tempts fixes along the way. None go in. A defect
found is filed and fixed after the step it was found in.

## Phase 7: values across an await

**Goal.** A value stored in the async context before an await and
loaded after it is the same value, through an await of any callee, and
an async function renders as one body.

**Design.** The async context is a phase-4 region. The blocker today is
`unproved-transfer-effect`: an awaited callee that is not a leaf might
write the caller's context. Phase 5 answers that: the callee receives
its own context, and the caller's context is reachable only through
the parent word. A callee whose summary shows it never writes through
the parent word, apart from the return path, leaves every caller slot
intact. Unknown callees (imports, indirect awaits) are handled by the
Swift async ABI itself, which must be read in the compiler source
(`/Users/camden/swift`) before this claim is relied on: if the ABI
guarantees a callee does not write the caller's frame, that is a proof
for every callee, and if it does not, indirect awaits stay declined.

**Steps.**

1. Read and record the ABI guarantee (docs).
2. Slot transport across a non-leaf await of a summarised callee
   (completeness).
3. Slot transport across any await, if step 1 supports it.
4. One logical body: the chain's funclets rendered in order under the
   entry's name, with each suspension as `await`. The whole-chain
   render must still show which funclet each line came from in the
   listing view.
5. Coroutines (`yield_once`, `yield_many`) reuse the transport with
   their own ABI. Sprint 214's caller side is here.

**Size.** About 15 to 25 commits. Risk is high, and the async fixtures
are the thinnest in the suite, so fixture work comes first.

## Phase 8: migrate the special cases

With phases 2 to 5 in place, the per-feature recoveries are rewritten
as consumers and their private machinery deleted:

- array, dictionary and set storage reads (FieldMap-driven regions);
- C++ objects and vtables (must-write constructors, `virtual=` facts);
- closure contexts and captured boxes (regions by allocation site);
- generic specialisations and merged `Tm` functions;
- property wrappers and key paths.

Each migration is: shadow comparison, switch over, delete the old
code. An area migrates only when its rows in the Ghidra comparison do
not go down.

## Order and dependencies

```
0 decisions
1 auditor ──────────────┬──────────────────────────────┐
2 identity (shadow) ────┤                              │
3 joins and loops ──────┤ (steps 4-6 need 6)           │
4 memory model ─────────┤                              │
5 function effects ─────┤ (needs 4)                    │
6 typed IR ─────────────┘ (any time after 1)           │
7 async (needs 4, 5)                                   │
8 migration (needs 2-5) ───────────────────────────────┘
```

Re-score the Ghidra comparison at the end of each phase and every 30
code commits within one, as the scoring cadence already requires.

## Risks

| Risk | Mitigation |
|---|---|
| A wide internal change adds wrong output that no test pins | Phase 1 exists first. Emulator sweep and re-score at each phase end. |
| Two representations drift while both live | Shadow comparison tests fail on disagreement. The old path has a deletion commit planned in each phase. |
| Cost: every phase adds per-function work | The +3% gate. Lazy construction. `Perf-cost:` lines with the reason. |
| Memory on large apps | Tables are per function and transient. Summaries use fixed-size ranges. Audit and JSON modes stream. |
| The memory model is the classic place decompilers become unsound | `may` is the default. Disjointness needs a named proof. Alias fixtures are written before the feature. |
| Scope: the plan is about 180 to 250 commits | Each phase ends in a state worth keeping. Stopping after phase 3 still leaves the auditor, identity and joins. |
| Refactors hide behaviour changes | A refactor commit's blast radius must be empty. Non-empty means it is not a refactor. |

## What follows

Reference counting is planned separately in [ARC-PLAN.md](ARC-PLAN.md).
It is the next series of sprints and uses phases 1, 2, 4 and 5 of this
plan.

## What this plan does not do

- It does not rewrite the Mach-O loading, metadata, demangling, ABI
  tables or decoding. Those measure at about 100%.
- It does not add a learned or heuristic source of names or values.
- It does not target Go or other platforms.
- It does not touch the tuple-receiver item or ARC-1 and ARC-2.
- It does not stop soundness fixes. A new WRONG still jumps the queue.

## Decisions for the owner

**Answered 2026-12-14.** The owner said "go ahead with all" to the open
list put to them that day: the overflow check (decision 2), the bare
`return` after a call whose result is left in x0 (issues.md
`leftover-call-result-at-return`), and phases 3 and 4. Each is taken as
its recommendation below. Decision 1 is taken with phase 4, whose step 4
is the same question; that reading is the integrator's, and it is
reversible until that step lands. Phase 5 and later were not on the
list and still wait.

**Decision 2, measured 2026-12-14 (ca2c4a1e) before any change.** The
second half of the recommendation, printing a wrapping operation as
`&+`, cannot be done by rule on the text: the fixtures' structured
renders hold 48,703 lines with `+`, `-` or `*` (5.8% of 834,868), and
38,111 of them are inside a memory operand (`mem64[arg0 + 0x10]`).
Nothing in an expression says which instruction produced an operator,
so "this add had no overflow check" is not known where it is printed.
Marking the checked operation instead needs the same provenance. It is
therefore scheduled with phase 6 (typed expressions), where an operator
can carry "checked". Until the two forms print differently the scoring
rule stays as it is and the 44 function builds stay WRONG: accepting a
hidden trap while `+` still means both would be marking our own work
leniently. The first half stands: the fold stays, and the auditor names
it as a hiding rule (phase 1).

1. **Raw slot reads at an exit** (issues.md `raw-slot-read-at-exit`,
   open since 0a9edc7b). Today 16 tests use `return ?` as their proof
   that the tool declined. A broader rule would turn 553 exits from
   `return ?` into `return mem64[local_N]`, each a true statement of
   what the code reads. Phase 4 step 4 is the same question at larger
   scale.
   *Recommendation: accept it.* A raw read is true and says more than
   `?`. The 16 tests are re-pinned to assert the read is raw (no
   invented name or value), which keeps what they guard.

2. **The overflow check** (issues.md `overflow-trap-dropped-structured`).
   The structured view hides Swift's automatic overflow trap on
   purpose, and the scoring marks 44 function builds wrong for it.
   Phase 1 needs this settled because the auditor must call it either
   a named hiding rule or a finding.
   *Recommendation: keep hiding it, name the rule, and change the
   scoring rule to accept it.* Swift's `+` already means "traps on
   overflow", so `a + b` is the faithful rendering. The wrapping form
   must then render differently (`&+`) so the two cannot be confused;
   today both print `+`, and that part is a real defect to fix.

3. **Go-ahead and order.** *Recommendation: approve phases 0 to 2 now.*
   They change no output, cost little risk, and their results (the
   audit findings and the shadow disagreements) are the evidence for
   sizing phases 3 to 5. Decide on the rest after seeing those numbers.

4. **Who does what.** Phases 2.4 and 6 are long runs of small,
   output-identical refactors, which is work that hands off well to a
   second agent with me as integrator. Phases 3, 4 and 7 should stay
   with one author each.
