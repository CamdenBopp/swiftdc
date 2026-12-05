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

## Handed to Codex

- Finished Codex deliveries the integrator has not looked at yet: `compiler-objc-async` (`work/objc-async/rebased`), `compiler-objc-behavior`. `compiler-objc-blocks` is still being worked on.
- 2026-12-05: tuple-receiver-element (issues.md), delivery expected in its worktree under `work/control-flow-lab/tuple-receiver/`.

## escaped-local-store, toward #245 (Codex, compiler-objc-behavior)

- Source: issues.md `escaped-local-store`; Codex's `work/objc-behavior/01.patch` and `02.patch`, based on 849e1381. Taken up 2026-12-05 on 4ee87465.
- Reported by Codex: `-[FWBox localSend:]` in `libObjCPairForward.O1.dylib` and `.Os` stores a whole pair result with one `stp` and passes the slot's address to the next send; the store is not printed. 01 prints `let r0 = [self pairFrom:arg0]`, `let local_30 = r0`. 02 does the same for the two adjacent `str` of -O0, and has one surviving mutant (the adjacent-slot guard).
- 01, state 2026-12-05: applied and simplified in the main tree (uncommitted). Six conditions of the delivery had no test that failed without them and were removed; controls `localStoreBetween:` and `localLater:` added; six mutations killed (`work/si/m-pair1d.json`). First suite run failed only `exitFactsMatchTheirAnnotationsOnTheFixturesIfPresent`, whose note reader did not know `let local_30 = r0`; taught, second suite running (`work/si/pair-suite2.log`). Blast radius read: 6 lines, all `localSend:`. Docs written.
- Left: commit 01 when the suite is green, gate; then 02 (-O0, two `str`) the same way, with a test for its surviving adjacent-slot guard or without that guard.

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
- Sprints #183 and #186, F11-a and F11-b: global and stack blocks and their invoke targets.
- Sprints #228 and #229, U02-a and U02-b: an ObjC completion block and its Swift continuation.
- s17-5: ObjC constant literals printed as addresses (a lead, reproduction first).
- s17-3: stored properties of a Swift subclass of NSObject not named (a lead, reproduction first).

