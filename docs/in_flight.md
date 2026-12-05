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

## Agent investigations, dispatched 2026-12-04

Seven read-only agents each reproduced one finding and proposed a diff in the session scratchpad (`agents/<name>/`, with `REPORT.md` or `INTEGRATOR-NOTES.md`). None of the diffs has been compiled. All seven reported on 2026-12-04; the integrator has checked only s03-2 so far. Each lands as its own item, built, tested and mutated by the integrator, in this order (soundness first):

1. s03-2: landed 2026-12-04, see fixed.md.
2. s16-1: landed 2026-12-04, see fixed.md.
3. OSIZEASYNC: the false "no suspension point" header. Agent found it at -O too (a resume funclet shared by code folding), 78 fixture entries in all; diff prints "its suspension points were not recovered" unless the body is proven to leave only through ResumeParent. 44 -Onone leaves would lose a true header until a follow-up.
4. s09-1: imported `String.hasPrefix` never labels its receiver. Diff prints a leading `self:`; four pinned tests change.
5. s08-1 remainder: enum tags in stores (`self.dir = 2`) and in field and ordered compares. Three diffs, stores first.
6. Sprint #92, F05-c: mostly delivered already; the struct argument's own value is still `?`. Diff names a two-word integer struct (`take:(3, 4)`).
7. Sprint #93, L04-b: a struct with a tuple field gets no layout. Two diffs: placement, then naming `arg0.pair.0`. Receivers excluded.

Verdicts only (in issues.md): s12-2, s08-3, s07-2.

### Dropped send: landed 2026-12-04, see fixed.md.

### Objective-C batch, dispatched 2026-12-04 at the owner's request

Six more read-only agents, same rules, on the Objective-C backlog. All six reported on 2026-12-04; each has notes in `agents/<name>/INTEGRATOR-NOTES.md`, and none of their diffs is compiled or checked by the integrator. Sprint #245 lands first of these when it is verified.

- Sprint #245, F08-e: landed 2026-12-04, see fixed.md. The ivar store at -O0 and the pointer store landed too. Left, in issues.md: a local struct handed on by address, and sprint #92.
- Sprints #120 and #124, F07-a and F07-b: `super init` adoption through an ARC local and through `objc_storeStrong`. REPORTED: a decline at -O0 only (ARC and non-ARC), never a false `self =`; -O1 and above adopt. Three diffs in `agents/super-init/`: a prerequisite the cards do not name (the `objc_super` header's address must not escape at a bound `objc_msgSendSuper2`, Codex disassembled this host's runtime on 2026-12-04 (libobjcMsgSend.dylib in the arm64e shared cache, macOS 27.2: `ldp x0, x17, [x0]` at entry replaces x0 with the receiver, and no path stores the header's address or writes through it; report in its worktree under `work/control-flow-lab/super2/`, read by the integrator, who disassembled the entry and the miss path again with `dyld_info -disassemble` and got the same instructions; all 36 loaded libobjcMsgSend images were compared by Codex; no plain arm64 slice or objc4 source was available, so a non-PAC runtime build is unchecked); wide at -O0), then #120 (narrow), then #124 (wide at ARC -O0). A non-nullary super send with `&self` spilled stays declined.
- Sprints #183 and #186, F11-a and F11-b: global and stack blocks and their invoke targets.
- Sprints #228 and #229, U02-a and U02-b: an ObjC completion block and its Swift continuation.
- s17-5: ObjC constant literals printed as addresses (a lead, reproduction first).
- s17-3: stored properties of a Swift subclass of NSObject not named (a lead, reproduction first).

## OSIZEASYNC: "no suspension point" claimed for an unrecovered chain

- Source: sweep triage item OSIZEASYNC (s04-1, s03-1), ranked with s03-2.
- Started: 2026-12-04, investigation only. No source edited.
- Reproduced: at e034006e, 16 async functions in the s03 and s04 -Osize sweep fixtures print `// async function: no suspension point` above a body that hops or awaits (`P1.leaf`, `P1.chain`, `P1.catcher`). Their resume funclets print "its parent async function was not recovered".
- Plan: the soundness half first. `asyncHeaderLine` makes the claim only when the body is proven to leave solely through its ResumeParent return (the proof `isLeafAsyncCallee` already holds, hoisted in a refactor commit of its own), and otherwise says the suspension points were not recovered. Recovering chains through `OUTLINED_FUNCTION` bodies is a separate, later item.
- Left: everything. Parked until the owner says whether the sweep soundness items or the sprint queue (#87) come next.

## Codex control-flow lab: six structurer fixes awaiting integration

- Source: the owner pointed the integrator at `/Users/camden/compiler-control-flow` (branch `codex/control-flow-lab`, Codex thread 01a2432a) on 2026-12-04.
- State: uncommitted in that worktree over 4270db50. Its report (`work/control-flow-lab/REPORT.txt` there) lists six behaviours in `Structurer.swift`: a side-entry cycle keeps explicit edges, no duplicate wrapper label at the depth boundary, rotation only on a real two-way test (no `while (br x16)`), a switch join edge that leaves the enclosing loop, entry-unreachable predecessors kept out of a loop body, and an enclosing-loop exit reached from a rotated inner loop's false path. Codex reports a green enforcing suite (2,753 tests) and a native execution oracle; none of it is checked by the integrator.
- Asked of Codex 2026-12-04 (queued message): the six as separate patches onto 8b94c6f0 with a mutation table and a record each, in `work/control-flow-lab/split/` there, `DONE` when written. DELIVERED 2026-12-04: an ordered series 01 to 06 (01 carries the shared test interpreter; 04 before 06), all labelled soundness, tests are embedded block graphs in ControlFlowTraceTests.swift, one mutant each. Codex built each stage and ran its own tests; no full suite at these states.
- STOPPED 2026-12-04 before it applied anything, to finish sprint #245's remainder first; restart it afterwards. Planned run (`work/cf/run.sh`, log `work/cf/run.out`): the six applied cumulatively over fb945f70 in the main checkout, uncommitted, each stage built, its tests and mutant run, then the enforcing suite, a release build and a blast radius against the previous stage. The run stops at the first failure. The main tree's sources are not to be edited until it ends.
- Left: review each stage's blast radius, write the docs, commit each stage on its own (reverse-apply to the base, then one patch per commit), gate.
- Also asked of Codex 2026-12-04: OSIZEASYNC as a patch with tests and mutants, from the agent's uncompiled diff, into `work/control-flow-lab/osizeasync/` in its worktree.
