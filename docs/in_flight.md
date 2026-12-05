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

## Sprints #120 and #124, F07-a and F07-b: super init adoption at -O0

- Source: the sprint cards; the super-init agent's report; three patches from the Codex thread (`work/control-flow-lab/superinit/` in its worktree), based on d208fc00.
- Started: 2026-12-05 on 2c51b820.
- Reproduced: at -O0, ARC and MRC, `self = [super init]` is not adopted: `-[SISub initWithN:]` reads `[super init]`, a raw `mem64[x9 + 0x8] = x8` and `return ?` (new fixture objc_super_local.m). A decline, never a false `self =`.
- Plan: three commits. 01, a bound `objc_msgSendSuper2` borrows its header and does not escape the frame. 02, a reload of the super result over the former self slot is replacement evidence (MRC -O0 adopts). 03, a bound `objc_storeStrong` at one exact frame slot stores its x1 there (ARC -O0 `initWithN:` adopts).
- So far (uncommitted, 2026-12-05): all three stages applied and mutated by the integrator. 01 as delivered (3 mutants red). 02 changed: the reload evidence keeps no call site (a Set; the site comparison could not be killed because the exit and rebinding checks already name the send), the load is any `ldr|ldur` into one x register, with two fixture controls (`initAliased`, `initMaybe:`) and a synthetic test (4 mutants red). 03 adapted to the Set, with synthetic strong-store tests (7 mutants red). The three file sets are in `work/si/st1..st3`.
- Left: `work/si/run.sh` runs the suite, a release build and the blast radius at each stage; then read the diffs, write the readiness entries, commit three times, gate.
- Handed to Codex 2026-12-05: tuple-receiver-element (issues.md), delivery expected in its worktree under `work/control-flow-lab/tuple-receiver/`.

## s06-1: a consuming value self's fields across a call (Codex, compiler-arc-values)

- Source: sweep item s06-1; Codex's delivery in its worktree `/Users/camden/compiler-arc-values`, `work/arc-values/01.patch`, based on 849e1381. The owner asked on 2026-12-05 to fold it in.
- Reported by Codex, not yet verified by the integrator: `SnapshotLedger.total(_:)` computes `madd x19, x2, x1, x0` before its deinit call and read `return ?`; the patch freezes word-sized integer entry fields of a register-passed value self as `entry_self_<offset>` bindings and reads `return (arg0 + (entry_self_8 * entry_self_0))`. A control that assigns `self.first` after saving it must not print the saved word as `self.first`.
- Read by the integrator 2026-12-05: `entrySnapshot`'s default arm keeps any other value that still contains a self field unfrozen across the call, where the old code forgot it. That arm must decline. The entry bindings are found by searching rendered text, which can only add a true but unused binding.
- Left: apply after the super init commits (the build.sh hunk needs a hand merge), fix the default arm with a test, run the five mutants, suite, blast radius, commit, gate.
- Other finished Codex deliveries not yet looked at: `compiler-objc-async` (`work/objc-async/rebased`), `compiler-objc-behavior`, `compiler-objc-literals`. `compiler-objc-blocks` is still being worked on.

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

