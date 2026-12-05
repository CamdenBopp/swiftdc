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

## Sprints #228 and #229: an ObjC completion block and its continuation (Codex, compiler-objc-async)

- Source: ABI-SPRINTS rows 228 and 229; Codex's three ordered patches in `/Users/camden/compiler-objc-async/work/objc-async/rebased`, based on 29020d2c. Taken up 2026-12-05 on eb6e9a29.
- Reported by Codex: `awaitFetch` in `libObjCAsyncCompletion.O.dylib` reads `[? fetch:5 completion:?]`. 01 keeps the block's address across `str x8, [x3, #0x50]!` (a pre-indexed store through a copy of the async context); 02 names the completion block at the send; 03 marks the send an await when the block's captured continuation matches the terminal await.
- 01 landed (see fixed.md): no render line changes; the block's address is known at the send.
- 02, checked 2026-12-05 on 7536b471 and handed back to Codex: its renders are right (four sends at -O and two at -Onone name their block in the right slot; `run:` and `scale:` stay `?`), but nine of sixteen mutations survive: four guards in `AsyncFuncletIndex` (only way here, own context, agreement across paths, one block per call) and five in the render step. The survivor list, the integrator's pin test and the table are in `work/si/async2-state/` (`HANDBACK.md`). Nothing of 02 is in the main tree.
- Left: Codex's new 02 and 03 (expected in `compiler-objc-async/work/objc-async/v2/`), then the usual: mutate, suite, blast radius against `$S/async1/bin/new`, commit, gate. Not blocking other work.

## s08-1 remainder, part a: an enum tag stored to an enum field

- Source: issues.md s08-1; the enum agent's `fix-a.diff` (session scratchpad `agents/enum-s08/`). Taken up 2026-12-05 on 7536b471.
- Reproduced by the integrator with the 7536b471 binary: `Ship.turnSouth()` reads `self.dir = 2` at three levels, where the source stores `.south` (tag 2, raw value 3).
- Change so far (uncommitted, main tree): the diff applied in `Disassembler.swift` (a whole-field store to a field whose record names an indexed no-payload enum renders the case, or a select of cases); fixture `enumstore.swift` at three levels; `EnumStoreTests.swift`. Renders read against the source: `self.dir = EnumStore.Dir.south`, `self.level = EnumStore.Level.high`, `self.dir = (!arg0 ? EnumStore.Dir.west : EnumStore.Dir.east)`; `self.maybe = 2`, `self.maybe = 4`, `self.byte = 2` and `self.count = 2` keep their numbers.
- Left: six mutations (`work/si/m-enum-a.json`), suite, blast radius against `$S/async1/bin/new`, docs, commit, gate. Not covered by this part: a store through a class argument (`arg0.dir = 2`), a global (`mem8[0x8238] = 2`), and the compares (fix-b1, fix-b2).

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

