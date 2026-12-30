# Re-score of swiftdc's columns at ab6dbc69, with a second pass at f62df494, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 233e9c48 | swiftdc facc1c96 | swiftdc ab6dbc69 | Ghidra 12.2 |
|---|---|---|---|---|
| All areas: interface correct | 68% | 67% | 66% | 78% |
| All areas: interface wrong | 2% | 2% | 1% | 10% |
| All areas: body correct | 41% | 40% | 40% | 54% |
| All areas: body wrong | 7% | 6% | 2% | 30% |
| All areas: body partial or declined | 52% | 54% | 57% | 16% |

swiftdc counts on the 2,593 scored builds (`by-level.py`, which leaves out the eight header lines tally.py counts), facc1c96 to ab6dbc69: interface 1732 / 34 / 827 to 1724 / 24 / 845 (correct / wrong / declined); body 1044 / 1151 / 158 / 240 to 1052 / 1251 / 61 / 229 (correct / partial / wrong / declined). tally.py's own totals over 2,601 lines: interface 1724 / 31 / 846, body 1052 / 1251 / 61 / 237.

Rows whose swiftdc render changed were re-scored; the other rows and both Ghidra columns are copied. 963 of the 5,993 rendered functions changed text across 29 code commits (facc1c96 to ab6dbc69). 494 scored rows changed text and were examined; 144 changed score, 123 up and 21 down. Each area file's `Re-score 2026-12-30` paragraph lists its rows. The per-area "Totals" tables and prose examples inside the area files are as written on their own dates; tally.py is the source for current counts.

What moved the scores is the set of lines that say something is there and not shown (RUBRIC.md, 2026-12-30 addendum). A row that was wrong because code was silently missing is partial when the render now says so and the line covers the missing piece, which each scorer checked against `swiftdc audit` and the listing.

## Second pass at f62df494

Seven code commits after ab6dbc69 changed 54 corpus functions (462c08d0, 793f05da, beaa9b78, 8c7a6e7a, e3fd1ecd, f62df494; RUN.tsv names f62df494 and the binary that rendered them). 33 are scored rows; 26 went up, none went down and none is newly wrong. Each area file's `Re-score 2026-12-30, second pass` paragraph lists its rows. The counts and tables above this section describe the first pass.

swiftdc on the 2,593 scored builds after the second pass: interface 1724 / 8 / 861 (correct / wrong / declined), body 1052 / 1277 / 35 / 229 (correct / partial / wrong / declined). Interface wrong 24 to 8, body wrong 61 to 35. tally.py over 2,601 lines: interface 1724 / 15 / 862, body 1052 / 1277 / 35 / 237.

- **Bare `return` became `return // x0 = ?` or `// d0 = ?`**, 16 rows on both axes: frames f2_asan (`big_frame`, `mid_frame`, `vla`, `alloca_after`, `aligned64`, `big_args`, `big_fp`, `konst`), frames_asan (`big_frame`, `mid_frame`, `vla`, `aligned64`, `protected`), f2_omit `big_args`; switch `inloop` at csw3 -O2 and -Os.
- **Receiver marked**, 5 rows, body wrong to partial: collections `setAt` (-Onone), `dput` (coll2 -Osize), `push2` (mut -Osize); wrappers `Store.first.modify` at pw -O and -Onone.
- **Async-frame store of the running sum printed**, 2 rows, body wrong to partial: actors `closure #1 in groupSum` at act1 -O, `closure #1 in throwingGroup` at act2 -O.
- **Carried list names only registers the loop writes**, 1 row, body wrong to partial: collections `rsum` at coll-O (`x0, x10, x11` and `x0, x11, x12`).
- **A first-pass note was stale**, 2 rows, body wrong to partial: packs `Store.subscript` getter at g -O and -Osize. The note said the nil fill on the not-found path was dropped; the render shows `mem128[local_50] = (0, 0); mem128[local_50 + 0x10] = (0, 0)` beside `1be8 movi.2d v0, #0; 1bec stp q0, q0, [sp]`, checked by the integrator. The same row at g evo has the same lines and was not re-scored, since its render did not change.

The three rows that became wrong in the first pass (`rsum`, `setAt`, `dput`) are partial. wrappers `Store.first.modify` at pw -Osize stays wrong: the receiver is marked, and the ramp ends `OUTLINED_FUNCTION_12()` with no `yield` shown.

## Up, 123

- **Overflow trap stated**, 47: `// traps on overflow: (a + b)`. Wrong to correct where the operands are named (intmath `addTrap`, `subTrapU` at -O and -Osize; packs `S2.subscript(i:j:)`; collections `ovf.addT`), wrong or declined to partial where they are raw registers.
- **Receiver said to be unproven**, 27: `callee(self: ?, …)` where the receiver was dropped. Wrong to partial (16 collections rows at -Onone, four wrappers rows, strings `utf8Count`, intmath `fullHi`, globals `tableAt`, packs `useSub`, `useKC`).
- **Bare return became `return // x0 = ?` or `return ?`**, 14: frames `alloca_after` at ten builds, `bigTuple`, packs `Store.init`, `makeShape`.
- **`objc_super` pair no longer printed**, 13: objcrt `-[Kid scale]`, `-[P initWithN:]`, `+[Q name]`, `-[U superLen]`, partial to correct.
- **Stores not shown, counted**, 11: frames `protected` at nine builds (the `buf[63] = 0` store is the one counted), switch `inloop` at csw3_O0 and `loopSwitch` at -Onone.
- **Loop registers said to be carried**, 10: switch `loopsw`, `inloop`, `loopSwitch` at the optimized builds; packs `sumAny` at four builds (at -Onone by the counted store of the sum).
- **A dropped branch restored**, 1: linker `tail_noreturn_cmp`.

## Down, 21

Three became wrong. All three were checked against the listing by the integrator and are filed in docs/issues.md.

- collections `rsum` at coll-O, partial to wrong: `// carried between passes, updates not shown: x0, x8, x9, x10, x11` names x8 and x9, which are written only before the loop (`11bc ldr x9, [x8, #0x10]`, `11c4 add x8, x8, #0x20`; the loop is 0x11d0 to 0x1210). The line says a register changes each pass when it does not. New text: `carried-list-names-loop-invariant`.
- collections `setAt` at coll-Onone, partial to wrong: `Swift.Array.subscript.modify(local_58, arg1)` shows no receiver; the array is in x20 (`1a48 mov x20, x0`). The line is unchanged since 2026-12-16. Every other member call in the build now prints `self: ?`, so the row is held to the receiver rule: `receiver-absent-without-marker`.
- collections `dput` at coll2-Osize, partial to wrong: the second `__RawDictionaryStorage.find<…>(arg1)` shows no receiver (`918 ldr x20, [sp, #0x8]`, `920 bl`), where the first call three lines above prints `self: ?`. Same entry.

Eighteen lost a correct and stay true:

- Interface correct to declined, 8: a void function now ends `return // x0 = ?` after its call (frames `sink`, `aligned64`, `vla`; globals `passKCF`, `passLit`, `passGCF` at cglob3_O0). The 2026-12-16 rule, at more builds.
- Body correct to partial, 6: the trap line names its operand as a raw register beside a return that names it (`// traps on overflow: (x0 - 4)` over `return (arg0 - 4)`: actors `gaFunc` at three builds, `callGA` at -O, `mainOnly` at -Onone; wrappers `Clamped.projectedValue.getter`). The operation is right. Filed as `trap-line-operand-raw`.
- Body correct to partial, 4: `self: ?` on a call whose receiver no register carries (wrappers `callSum`, an empty struct; packs `useKC` at s3 -Osize) and `return ?` after a tail call whose result is indirect (wrappers `Wrap.subscript(dynamicMember:)` at two builds). Filed as `self-marker-on-registerless-receiver`.

## Rows that stay wrong, and why the new lines do not cover them

- actors `closure #1 in groupSum`, `closure #1 in throwingGroup`, `sumStream`, seven builds: the add is announced (`// traps on overflow: (x21 + x8)`) and its store into the async frame is neither printed nor counted (`1470 str x8, [x22, #0x90]` at act1_O). `swiftdc audit` reports 0 unexplained there because it classes the store as a frame update. Filed as `async-frame-store-hidden-uncounted`.
- noncopyable `readView` at -Onone: `load<A>(fromByteOffset:as:)(self: ?, Swift.UInt8.self)` drops the offset, the result of a default-argument call that is not shown either. `receiver-absent-without-marker` covers it.
- switch `interp` at csw_O0 (no return shown), `inloop` at csw3 -O2 and -Os (bare `return`), frames asan `big_frame`, `big_args`, `big_fp` (bare `return`), packs `Store.subscript` getter at three builds (not changed, not re-scored).

## Leads from the pass that change no score

Each is in docs/issues.md under "Found in passing" with its listing.

- packs `usePack` at c -O: the store of a string pair to a frame slot whose address is then passed (`90c stp x9, x10, [sp, #0x20]`) is neither printed nor counted.
- packs `describe`: witness-table calls print an empty argument list where the binary passes the payload in x20.
- actors `tcont`, `VM.load`: the executor call is bound to `r0` and then spelled again inside `hop_to_executor(…)`; the binary calls once.
- The carried list leaves out vector registers (frames `tempAlloc`, `8a8 add.2d v4, v4, v5`), names registers only a call clobbers (collections `build`, switch `inloop`), and is absent from collections `dsum` at -O.
- `swiftdc audit` counts a stack block's header stores and a realigned frame's stack-guard save as unexplained.

The corpus is the pinned one: corpus/check.sh matched all 173 dylibs' code to MANIFEST.tsv. The baseline renders came from a release build of facc1c96 made for this pass, not from the 2026-12-16 binary, which was not kept.
