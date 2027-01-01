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

## Third pass at 47708f49

Five code commits after f62df494 changed 200 corpus functions (98ad25c7, 7ed563c9, 0207e88f, 2f616422, 47708f49; RUN.tsv names 47708f49 and the binary that rendered them). 150 are scored rows; 18 went up, one went down and none is newly wrong. Five more rows were re-scored on unchanged text and went up: four against a new docs/NOTATION.md row and one whose note was stale. Each area file's `Re-score 2026-12-30, third pass` paragraph lists its rows. The counts above this section describe the earlier passes.

swiftdc on the 2,593 scored builds after the third pass: interface 1724 / 6 / 863 (correct / wrong / declined), body 1056 / 1295 / 13 / 229 (correct / partial / wrong / declined). Interface wrong 8 to 6, body wrong 35 to 13. tally.py over 2,601 lines: interface 1724 / 13 / 864, body 1056 / 1295 / 13 / 237.

- **A string buffer's first value is a printed store**, 14 rows, body wrong to partial: strings `interp`, `interpName`, `concat` at s2 -O and -Osize; `two`, `bracket`, `longLead`, `merged escaped` at s5 -O and -Osize (`mem64[local_30] = 0x3d6e; mem64[local_30 + 0x8] = 0xe200000000000000` beside `stp x8, x9, [sp, #0x10]`). The two `merged escaped` rows also go from wrong to declined on the interface. One more, `only` at s5 -O, goes from partial to correct.
- **The setter idiom is documented**, 4 rows, body wrong to correct on unchanged text: objcrt `-[Kid setAname:]` at rt1 and rt1c, -O2 and -Os. `self->_aname = arg0` stands for `mov w3, #0x8; b _objc_setProperty_atomic`, which docs/NOTATION.md now says; the line does not show atomicity, and the row says so. Ghidra's same text keeps its wrong, since nothing documents that reading for Ghidra.
- **A return only a computed jump reaches is printed**, 1 row, body wrong to partial: switch `interp` at csw_O0 (`loc_b40:` then `return // x0 = ?`).
- **A defaulted argument keeps its place**, 1 row, body wrong to partial: noncopyable `readView` at -Onone (`load<A>(fromByteOffset:as:)(self: ?, default argument 0, Swift.UInt8.self)`).
- **A ramp that leaves by a branch yields**, 1 row, body wrong to partial: wrappers `Store.first.modify` at pw -Osize.
- **A stale note**, 1 row, body wrong to partial on unchanged text: packs `Store.subscript` getter at g evo, as at g -O and -Osize in the second pass.

One row went down and stays true. objcrt `___14-[U weakBlock]_block_invoke` at rt5-O0, body correct to partial: the store of the loaded weak reference is now printed as `mem64[local_28] = x0` (`d38 str x0, [sp, #0x18]`), a raw register. The line sits above the send that spells the `objc_loadWeakRetained` call, so nothing above it says what x0 holds. The integrator reproduced it; switch `strSwitch` at ssw_Onone has the same shape. Filed as `shown-store-names-register-of-later-call` and being fixed.

The 13 rows still wrong on the body, by cause:

- actors, 5: the running sum's frame stores at -Onone are neither printed nor counted (`closure #1 in groupSum`, `sumStream`, `closure #1 in throwingGroup`), and the `= 0` store at -Osize is not shown (`closure #1 in groupSum`, `sumStream`).
- switch, 4: `loopsw` at csw_O0 and `inloop` at csw2_O0 drop the accumulator's updates; `interp` at csw_O2 and csw_Os drops `add w0, w0, #0x1`, `lsl w0, w0, #1` and `neg w0, w0` in its arms with no line that says so.
- strings, 2: `sink` and `sinkC` at s2 -O drop the metadata argument to the merged body.
- globals, 2: `modeName` and `_c_entry` at sglob_Osize.

The 6 rows wrong on the interface are five actors closures at act2 -Onone whose header omits a capture, and globals `_c_entry`.

Leads that change no score, each in docs/issues.md: at -Osize the store of an interpolated Int into the slot `description.getter` reads through an outlined call is neither printed nor counted (strings s5 `only`, `two`, `longLead`); at -Onone the second word of a two-word value stored by two `str` is not printed, and not counted when the function reloads it.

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

## Follow-up at 6b883577

The one row the third pass took down, objcrt rt5-O0 `___14-[U weakBlock]_block_invoke`, was fixed at the cause: the store's value prints `?` where it printed `x0` above the statement that spells the call. Three corpus functions change text between 47708f49 and 6b883577 (that row, strings s2-Onone `switchOn`, switch ssw_Onone `strSwitch`), each only by `= x0` becoming `= ?`. A `?` and a raw register are both unresolved pieces, so no score moves and the totals above stand; the weakBlock invoke stays PARTIAL, where it was CORRECT with the store hidden.

## Follow-up at 763092f6

Two rows the third pass left wrong only for a hidden `= 0` store are fixed at the cause: actors act1 -Osize `sumStream` and `closure #1 in groupSum` print the constant stored to the async frame (`mem64[x22 + 0x40] = 0`, `mem64[x22 + 0x90] = 0`), and move from wrong to partial. Eight corpus functions change text between 6b883577 and 763092f6, all in actors and all by added constant stores: those two, and at -Onone `callBump`, `highTask`, `sumStream` (entry and funclet 1), `closure #1 in groupSum` and `closure #1 in throwingGroup`. The three -Onone rows stay wrong: the sum is stored through a copy of the frame register (`str x8, [x9, #0x70]`) and no line covers it.

swiftdc on the 2,593 scored builds: body 1056 / 1297 / 11 / 229 (correct / partial / wrong / declined), body wrong 13 to 11. The interface counts stand.

## Follow-up at c1de8495

The three actors -Onone rows left wrong for a hidden sum are fixed at the cause: `sumStream`, `closure #1 in groupSum` (act1) and `closure #1 in throwingGroup` (act2) print the update the loop makes (`mem64[x22 + 0x70] = (mem64[x22 + 0x70] + mem64[x22 + 0x10])`), followed from the store through the stack word that holds the sum to the add and its two frame slots. Body wrong to partial, three rows. Four corpus functions change text between 763092f6 and c1de8495, all by added updates: those three loop funclets and `asyncLetMul` at act1 -Onone, which now shows its product and stays partial. `closure #1 in throwingGroup` keeps its wrong interface: the header omits the captured `n`.

swiftdc on the 2,593 scored builds: body 1056 / 1300 / 8 / 229 (correct / partial / wrong / declined), body wrong 11 to 8. The interface counts stand. The eight: switch 4 (`loopsw`, `inloop`, `interp` at two builds), strings 2 (`sink`, `sinkC`), globals 2 (`modeName`, `_c_entry`).

## Follow-up at cd432ca8

strings s2 -O `sink` and `sinkC` print the metadata each passes to the body they share (`merged ….sink(?, ?, type metadata for Swift.String)`), and move from wrong to partial. Four corpus functions change text between c1de8495 and cd432ca8: those two and the same pair at s2 -Osize, which gain the argument and stay partial.

swiftdc on the 2,593 scored builds: body 1056 / 1302 / 6 / 229 (correct / partial / wrong / declined), body wrong 8 to 6. The interface counts stand. The six: switch 4 (`loopsw`, `inloop`, `interp` at two builds), globals 2 (`modeName`, `_c_entry`).

## Follow-up at 73757ed7

globals sglob_Osize `_c_entry` ends its tail call to `SG.cEntry(Int32) -> Int32` with `return // x0 = ?`: interface wrong to declined, body wrong to partial. Four corpus functions change text between cd432ca8 and 73757ed7, each by that added exit; an outlined fragment in wrappers obs -Osize is unscored, and wrappers `Clamped.projectedValue.getter` at pw -O and -Osize (folded bodies `sub_188c`, `sub_167c`) gains the exit after `readProjected(?)` and stays partial. `modeName` at sglob_Osize stays wrong: its tail call is to an outlined fragment, and the callee's name does not say whether it returns a value (`outlined-tail-fragment-result`).

swiftdc on the 2,593 scored builds: interface 1724 / 5 / 864 (correct / wrong / declined), body 1056 / 1303 / 5 / 229 (correct / partial / wrong / declined). Interface wrong 6 to 5, body wrong 6 to 5. The five body rows: switch 4 (`loopsw`, `inloop`, `interp` at two builds), globals 1 (`modeName`).

## Follow-up at 2b8e4e09

switch csw_O0 `loopsw` and csw2_O0 `inloop` open their loop with `// carried between passes, updates not shown: local_24, local_20`: the counter and the accumulator, which unoptimized code keeps in the frame. The updates are still not printed, and a line now says so: body wrong to partial, two rows. 38 corpus functions change text between 73757ed7 and 2b8e4e09, every one by such a note added or extended: those two, 16 in collections at -Onone, 15 in packs g -Onone (9 of them value witnesses and helpers, unscored), frames `vla` and `tempAlloc`'s closure, objcrt `-[Kid sum:]` at two builds, switch `loopSwitch` at ssw -Onone. The scored ones were partial and stay partial.

swiftdc on the 2,593 scored builds: body 1056 / 1305 / 3 / 229 (correct / partial / wrong / declined), body wrong 5 to 3. The interface counts stand. The three: switch `interp` at csw -O2 and -Os (a computed goto whose arms update the accumulator before an unresolved jump), globals `modeName` at sglob_Osize (`outlined-tail-fragment-result`).

## Follow-up at 445a6081

switch `interp` at csw -O2 and -Os heads each unresolved jump with the registers its arm set (`// set before the jump: x0, x8`): the accumulator and the code pointer. The updates are still not printed, and a line now says the arm made them: body wrong to partial, two rows. 170 corpus functions change text between 2b8e4e09 and 445a6081, every one only by such a note added above an `indirect_jump(?)`; most are async partial functions and value witnesses whose tail jump is unresolved. No other row was re-scored: an added note takes nothing away from a row, and none of the others was wrong.

swiftdc on the 2,593 scored builds: body 1056 / 1307 / 1 / 229 (correct / partial / wrong / declined), body wrong 3 to 1. The interface counts stand. The one: globals `modeName` at sglob_Osize (`outlined-tail-fragment-result`).

## Follow-up at 7a9e8bf5

The five interface rows left wrong were all actors act2 -Onone closures whose header printed the declared parameters (`() -> Swift.Int`) while the entry reads a capture in the next argument register. Each header now adds `// reads at entry: x0, x3`, the registers the entry reads before writing them, where that is more than the name has parameters. The capture's register is in each list, checked against the listing. The note names no parameter and no type, so these rows are DECLINED and not CORRECT (RUBRIC addendum): interface wrong to declined, five rows. Across the corpus the change only adds such notes under closure headers; no other row was re-scored, since an added note takes nothing away and no other interface row was wrong.

swiftdc on the 2,593 scored builds: interface 1724 / 0 / 869 (correct / wrong / declined), interface wrong 5 to 0. The body counts stand: 1056 / 1307 / 1 / 229, the one being globals `modeName` at sglob_Osize (`outlined-tail-fragment-result`).

## Follow-up at 6b99e18f

The one body row left wrong was globals `modeName` at sglob_Osize: a folded `sub_b60` that is a single branch to an outlined fragment, printed as the call and no exit. A tail branch to a body that no prototype or signature describes, and that writes x0, has a `ret` and neither calls nor branches out, now ends `return // x0 = ?`. The row goes from WRONG to PARTIAL: the function is shown returning a value it does not name.

Twelve corpus builds change text between 7a9e8bf5 and 6b99e18f, at 24 places, each an added `return // x0 = ?` after such a tail (or the bare `return` it replaces). Fourteen of the places are `getEnumTagSinglePayload` value witnesses, which are not scored. The scored rows among the rest keep their scores: `intPairRet` and `twoRet` at s4 -Osize (`sub_928`, DECLINED, the value still not shown), `dynY` at pw -Osize (`sub_944`, PARTIAL) and `reg_tail_unknown` at alias (`sub_280(?)`, PARTIAL, which already said the tail returns). The added line is true at each: the callee body writes x0 and returns.

swiftdc on the 2,593 scored builds: interface 1724 / 0 / 869 (correct / wrong / declined), body 1056 / 1308 / 0 / 229 (correct / partial / wrong / declined). Body wrong 1 to 0. No scored row is wrong on either axis.
