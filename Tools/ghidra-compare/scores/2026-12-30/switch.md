# Switch area: Ghidra 12.2 vs swiftdc (`disasm --structured`)

**Re-score 2026-11-13b (swiftdc columns only).** Ghidra's columns and renders are unchanged and copied from the 2026-11-13 table. swiftdc was re-scored for the 19 function-builds whose render text changed: csw dense_bias/lookup/sparse (all levels), csw loopsw/wide (-O2/-Os), csw2 fall (all levels), csw3 fall (-O2/-Os), ssw2 tokValue (-O/-Osize). Eight rows changed score. Previous swiftdc totals: interface 69/0/60/3, body 12/29/66/25 (C/P/W/D).

**Re-score 2026-11-30:** swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. All 132 rows were examined by diffing each of the 15 render files against the 2026-11-13b render. The nine C renders (csw, csw2, csw3) are byte-identical. The six Swift renders differ only inside functions the rubric does not score: value witnesses, type metadata accessors, protocol witnesses, a base witness table accessor, outlined copies and destroys, `_OUTLINED_FUNCTION_n` fragments, `___swift_noop_void_return`, and the identical-code-folded `sub_c3c`/`sub_b8c` (the synthesized `Op.rawValue` getter folded with two value witnesses, now listed as unattributable). No scored function's text changed, so 0 rows were re-scored and 0 changed score in either direction. The totals are unchanged.

**Re-score 2026-12-03:** swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 41 scored rows changed text and were examined: 40 C rows and the Swift loopSwitch at -O. The other changed functions are `___swift_memcpy17_8` helpers, which the rubric does not score. In every one of the 40 C rows the only change is that each bare `return` became `return // x0 = ?` (plus two dropped `break`s in loopsw at -O2/-Os), so the result is no longer claimed: all 40 move from WRONG to DECLINED on interface. 33 of them also move from WRONG to PARTIAL on body, because the lost `r + 1` or table value is now an unresolved piece and nothing else in them was wrong: csw2 bias, holes, negbias and chars at all levels, csw3 bias, holes, negbias, chars and wide64 at all levels, csw3 fall at -O0, csw bittest, duptargets and wide at -O0, and csw lookup at -O2/-Os. The other 7 keep a WRONG body because they still drop user code: inloop (csw2 at all levels, csw3 at -O0) and loopsw (csw at all levels). loopSwitch at -O only lost redundant `goto loc_1114` lines and keeps its scores. So 40 rows changed score, all for the better, and none got worse. Previous swiftdc totals (2026-11-30): interface 69/0/54/9, body 13/36/60/23 (C/P/W/D).

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 8 scored rows changed text and were examined: csw3 holes, fall and inloop at -O2 and -Os, csw3 inloop at -O0, and the Swift loopSwitch at -Osize. 0 changed score: 0 up, 0 down. The totals are unchanged. csw3 holes and fall at -O2/-Os now decode their byte jump table into `switch (?)` with case labels, and every case was checked against the table bytes at 0xd10 and 0xd1e and is right. holes stays DECLINED/PARTIAL because the subject is `?`, the calls are `fN(…)` and the exit is `return // x0 = ?`. fall stays WRONG/WRONG because cases 3 to 11 still end in a bare `return` after the tail call. The three inloop rows and loopSwitch only moved their case arms from unlabelled lines inside the loop to labelled blocks after the unresolved jump; the acc updates are still missing, so their bodies stay WRONG. The other changed functions are ones the rubric skips: value witnesses, protocol witnesses, lazy witness-table accessors and `___swift_instantiateConcreteTypeFromMangledNameV2`. Two prose lines below are now out of date for holes and fall and were left as they were: example 1 under "Ghidra beats swiftdc" ("swiftdc decodes only wide64") and the Observation's "no compressed-table decoding in C".

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 0 rows were examined, and 0 changed score.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 12 rows were rewritten and 12 function-builds changed score (interface/body), none down: bittest (W/W to D/P); dense_bias (W/W to D/P); duptargets (W/W to D/P); fall (W/W to D/P); sparse (W/W to D/P); wide (W/W to D/P). SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 4 rows were rewritten and 4 function-builds changed score (interface/body): s (C/P to C/C); sink (C/P to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 27 functions changed text and 21 of them are scored rows; the other 6 (`_finalizeUninitializedArray` at ssw and ssw2 -Onone, `Op.rawValue.getter` and the `hash(into:)` and `_rawHashValue(seed:)` witnesses at ssw -Onone, the `hashValue.getter` witness at ssw -Osize) are not scored. 8 rows changed score, all body WRONG to PARTIAL; none went down and no interface cell moved. Each was WRONG for loop state it dropped silently, and now says the state is there and not shown. By cause: `// carried between passes, updates not shown: …` covers the accumulator in loopsw at csw_O2 and csw_Os (`x0, x20`: acc in w0, i in x20), inloop at csw2_O2 and csw2_Os (`x19, x20, x21`: acc in w19), and loopSwitch at ssw_O (`x19, x20, x21`) and ssw_Osize (acc in x19); each list was checked against the loop's instructions. `// N stores not shown and not explained` covers it where the accumulator lives in the frame: inloop at csw3_O0 (13 stores, acc++ at 0x95c among them) and loopSwitch at ssw_Onone (9 stores, the four writes of the updated acc to its variable among them). The other 13 rows keep their scores. interp at csw_O0 gains the stores line for its acc updates but still shows no halt block and no return (WRONG). inloop at csw3_O2 and csw3_Os gain the carried line, which covers acc++, but still end in a bare `return` (WRONG/WRONG). bias, holes, fall, negbias and chars at csw3_O0 and wide at csw_O0 gain a stores line whose count is the audit's, every one the store of a call's result to r (PARTIAL). ranges, opCode, charSwitch and strSwitch at ssw_Onone gain a stores line and still return `?` on every path (DECLINED).

**Re-score 2026-12-30, second pass at f62df494: swiftdc columns re-scored for the functions whose render changed since ab6dbc69; Ghidra columns are copied unchanged.** 3 functions changed text, all scored rows. 2 changed score, both up on both axes: inloop at csw3_O2 and csw3_Os, interface WRONG to DECLINED and body WRONG to PARTIAL. Both exits now end `return // x0 = ?` where they ended in a bare `return` (the function returns acc, `mov x0, x20; ret` at 0x7cc), so the render claims no result and the 2026-11-13b rule applies; the rest was re-read against the listing (the entry test on `arg1`, the twelve callees by stub, the carried list) and nothing in it is false; the jump table is still undecoded. loopSwitch at ssw_Osize changed text only: its carried list dropped x0..x7 and reads `x19, x20, x21`, all three written in the loop; it stays CORRECT/PARTIAL. No row went down and none is newly WRONG.

**Re-score 2026-12-30, third pass at 47708f49: swiftdc columns re-scored for the functions whose render changed since f62df494; Ghidra columns are copied unchanged.** 8 functions changed text. 6 are scored rows and were examined; the other 2 are `_finalizeUninitializedArray` at ssw and ssw2 -Onone, which are not scored. 1 row changed score, up, on body: interp at csw_O0, WRONG to PARTIAL. Its halt block, which only the unproven computed jump reaches, is now printed under its label (`loc_b40:` then `return // x0 = ?`; `ldr w0, [sp, #0x14]; add sp, sp, #0x20; ret` at 0xb40), so the function shows a return and says nothing false about its value, and the acc updates were already covered by the `9 stores not shown` line (0xaa8, 0xadc, 0xb14). interp at csw_O2 and csw_Os gained the same return (`loc_7ec:` and `loc_7e8:`, each the real `ret`) and stay DECLINED/WRONG: there acc lives in w0 and the three arms' updates (`add`, `lsl`, `neg`) are still dropped with no line that declares them, as loopsw was before its carried line. No interface cell moved, no row went down and none is newly WRONG. The other three rows are at ssw_Onone and gained printed frame stores, each checked against its instruction: charSwitch and strSwitch show the first word of each compared literal stored to the slot whose address the outlined destroy takes (`mem64[local_30] = x0` and two more) and stay DECLINED because every return is `?`; in strSwitch the store is printed above the `==` line that holds the folded `String.init` call whose result x0 is, which misplaces it by one statement but claims no value. loopSwitch shows `mem64[local_48] = arg0` before `makeIterator`, which is right, and stays PARTIAL.

Builds: csw, csw2, csw3 (C at -O0, -O2, -Os) and ssw, ssw2 (Swift at -Onone, -O, -Osize). There are 132 function-builds: 63 C and 69 Swift. Every row was checked against `llvm-objdump`/`otool -tV`. The jump tables (C ldrb at csw3 -O2/-Os, ldrsw at csw/csw3 -O0, and the Swift tables noted per row) were decoded by hand from the image bytes.

## Rubric (same for both tools)

- **Interface.** Ghidra is judged on its decompiled prototype (not the `// signature:` comment). swiftdc is judged on its demangled Swift header. For C, swiftdc prints no prototype, so its interface is the `argN` it uses plus its `return` lines. Only parameter count and the presence and width of the result count.
- **Bare `return` (primary rule).** A bare `return` in a value-returning function claims no result, so it is WRONG on both axes. Ghidra's `void` on a value-returning function gets the same treatment. Every C function here returns int, and swiftdc prints a bare `return` in all of them, so the secondary counts below re-score that form as a decline. This matches Structurer.swift's own comment: for a function with an unrecognisable signature it keeps the bare form on purpose.
- **`return // x0 = <value>` (2026-11-13b addendum).** swiftdc now ends a signatureless function with a comment stating x0 at the return. That is no result claim, so the interface result is DECLINED. The commented value is the shown result: right value and everything else right is CORRECT, a wrong value is WRONG, `?` pieces are PARTIAL. A function where any value-returning path still ends in a bare `return` (a tail call's result, a table value) stays WRONG on both axes. 0xffffffff for an int -1 is the right w0 bit pattern.
- **Calls.** A call shown with an argument the callee does not take (`_e0(0)`, `_ext(0,1)`) or with one missing is WRONG. A `(…)`, a `?`, a raw register or an undecoded table is PARTIAL.
- **Dropped code.** A case arm rendered empty whose real body updates state, or a common tail statement (acc++) that is never shown, is WRONG.
- **Shared rubric.** The rules in `ghidra/scores/RUBRIC.md` also apply. In particular, a constant rendered as the address of an unrelated symbol (`&segment_command_00000020…`, `&MACH_HEADER…`) is WRONG. Applying that rule moved three Ghidra Swift rows from PARTIAL to WRONG.
- **Swift-specific.** These rules came from the Swift half and apply to both tools: a value-returning body whose every return is `?` is DECLINED; a misgrouped `print` call, a dropped compared string, or a literal rendered as `""` is WRONG; metadata and witness-table arguments are not scored.

## Scores: C (csw, csw2, csw3)

| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| dense_bias | csw_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e0(0)`..`_e7(0)` pass an argument e0(void) does not take. S: now `let rN = eN(…)` and `return // x0 = (x==10 ? r0 : … : 0xffffffff)`: mapping and -1 right, but the 16 and 17 tests are `?` and the result is not claimed (was bare `return`) |
| lookup | csw_O0 | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = (x==0 ? 7 : x==1 ? 3 : x==2 ? 9 : x==3 ? 1 : x==4 ? 8 : x==5 ? 2 : 0)`, all seven values right; result not claimed (was a lone `return`) |
| sparse | csw_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_ext(0,1)`..`_ext(0,5)`: two args, ext takes one. S: now `let rN = ext(…)` and `return // x0 = (x==5 ? r0 : … : 0)`: mapping and default right, ext argument still `…`, result not claimed (was bare `return`) |
| bittest | csw_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_ext(param_1 + -0xd,0)`, `_ext(0,9)`. S: mapping right with raw `w8 == 0`, `ext(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| duptargets | csw_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_ext(0,0x14)`, `_ext(param_1 + -6,0xffffffff)`. S: raw `w8 == 0` twice (x==0, x-1==0); every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| loopsw | csw_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_ext(iVar1 + -4,local_20)` adds an arg; arithmetic right. S: `if (?)`, arms for 0/3/4 empty, acc and xor dropped; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed; since 2b8e4e09 the loop opens with `// carried between passes, updates not shown: local_24, local_20` (`i` and `acc`, the frame words at `[sp, #0xc]` and `[sp, #0x10]`), which covers the dropped updates: PARTIAL |
| interp | csw_O0 | CORRECT | PARTIAL | DECLINED | PARTIAL | G: switch on label addresses (0xaa0..0xb40), opcode->label table not decoded. S: `indirect_jump(?)`, arms `goto loc_b4c`, headed `// 9 stores not shown and not explained`, the audit's nine (0xaa8, 0xadc, 0xb14 are acc+=1, acc*=2, -acc; the rest step the code pointer and the label), so the acc updates are declared; the halt block is now printed under its label, `loc_b40:` then `return // x0 = ?` (`ldr w0, [sp, #0x14]; add sp; ret` at 0xb40, reached only through the computed jump), so the function shows its return and claims nothing about the value (was WRONG for showing no return); the opcode->label table is still undecoded |
| wide | csw_O0 | CORRECT | CORRECT | DECLINED | PARTIAL | S: ldrsw table undecoded (`indirect_jump(?)`), 80 unlabelled `ext(…)` blocks; every exit `return // x0 = ?`, so no result is claimed; now headed `// 80 stores not shown and not explained`, the 80 `str w0, [sp, #0x8]` after each `ext` call that the audit lists |
| dense_bias | csw_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: default `return // x0 = 0xffffffff` (right); the eight eN(…) tail calls now end `return // x0 = ?`: result declined, no longer read as void |
| lookup | csw_O2 | CORRECT | PARTIAL | DECLINED | PARTIAL | G: `*(undefined4 *)(param_1 * 4 + 0x8fc)` value table undecoded. S: `if (x >ᵁ 5) return // x0 = 0 else return // x0 = ?`: default right, the table value now unresolved instead of a bare `return`; no result claimed |
| sparse | csw_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: default `return // x0 = 0`; `ext(…)` hides the 1..5 argument; the five tail calls now end `return // x0 = ?` |
| bittest | csw_O2 | WRONG | WRONG | DECLINED | PARTIAL | G: `void`, tail-call result dropped; table arg undecoded. S: `ext(…)` both paths (structure exact), each now ending `return // x0 = ?` |
| duptargets | csw_O2 | WRONG | WRONG | DECLINED | PARTIAL | G: `void`, tail-call result dropped. S: `ext(…)` both paths, each now ending `return // x0 = ?` |
| loopsw | csw_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: n<1 exit `return // x0 = 0`, loop exit `return // x0 = ?`; the loop is now headed `// carried between passes, updates not shown: x0, x20`: acc is w0 (`add w0, w0, #0x1`, `lsl w0, w0, #1`, `sub w0, w0, #0x3`, `eor w0, w0, w20`, ext's result) and i is x20, so the empty arms for 0, 3, 4 and the xor are declared, not silently dropped; the tests are on raw w8 and `x21 == x20` |
| interp | csw_O2 | WRONG | WRONG | DECLINED | PARTIAL | G: `void _interp`, computed goto rendered as a call, plus 4 phantom caseD_n functions. S: four `indirect_jump(?)`; the halt block is now printed, `loc_7ec:` then `return // x0 = ?` (`ret` at 0x7ec), which is right and claims no value; but the acc updates in the three arms (`add w0, w0, #0x1` at 0x7bc, `lsl w0, w0, #1` at 0x7cc, `neg w0, w0` at 0x7dc) are not printed, and each jump is now headed `// set before the jump: x0, x8` (445a6081), which says the arm changed the accumulator and the code pointer: declared, not shown |
| wide | csw_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: `if (x >ᵁ 79) return // x0 = 0 else { ext(…) return // x0 = ? }`: arg 3x+1 hidden, tail-call result declined |
| dense_bias | csw_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: default `return // x0 = 0xffffffff` (right); the eight eN(…) tail calls now end `return // x0 = ?`: result declined, no longer read as void |
| lookup | csw_Os | CORRECT | PARTIAL | DECLINED | PARTIAL | G: `*(undefined4 *)(param_1 * 4 + 0x8fc)` value table undecoded. S: `if (x >ᵁ 5) return // x0 = 0 else return // x0 = ?`: default right, the table value now unresolved instead of a bare `return`; no result claimed |
| sparse | csw_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: default `return // x0 = 0`; `ext(…)` hides the 1..5 argument; the five tail calls now end `return // x0 = ?` |
| bittest | csw_Os | WRONG | WRONG | DECLINED | PARTIAL | G: `void`, tail-call result dropped; table arg undecoded. S: `ext(…)` both paths (structure exact), each now ending `return // x0 = ?` |
| duptargets | csw_Os | WRONG | WRONG | DECLINED | PARTIAL | G: `void`, tail-call result dropped. S: `ext(…)` both paths, each now ending `return // x0 = ?` |
| loopsw | csw_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: n<1 exit `return // x0 = 0`, loop exit `return // x0 = ?`; the loop is now headed `// carried between passes, updates not shown: x0, x20`: acc is w0 (`add w0, w0, #0x1`, `lsl w0, w0, #1`, `sub w0, w0, #0x3`, `eor w0, w0, w20`, ext's result) and i is x20, so the empty arms for 0, 3, 4 and the xor are declared, not silently dropped; the tests are on raw w8 and `x21 != x20` |
| interp | csw_Os | WRONG | WRONG | DECLINED | PARTIAL | G: `void _interp`, computed goto rendered as a call, plus 4 phantom caseD_n functions. S: four `indirect_jump(?)`; the halt block is now printed, `loc_7e8:` then `return // x0 = ?` (`ret` at 0x7e8), which is right and claims no value; but the acc updates in the three arms (`add w0, w0, #0x1` at 0x7b8, `lsl w0, w0, #1` at 0x7c8, `neg w0, w0` at 0x7d8) are not printed, and each jump is now headed `// set before the jump: x0, x8` (445a6081), which says the arm changed the accumulator and the code pointer: declared, not shown |
| wide | csw_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: `if (x >ᵁ 79) return // x0 = 0 else { ext(…) return // x0 = ? }`: arg 3x+1 hidden, tail-call result declined |
| bias | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e10(0)`..`_e17(0)` extra arg. S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| holes | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e1(0)`, `_e4(0)` extra arg. S: mapping right with raw `w8 == 0`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| fall | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e3(0)`, `_e4(0)` extra arg. S: mapping right (raw `w8 == 0` twice, `eN(…)`), now `return // x0 = 0` (right); result not claimed |
| inloop | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e3(0)`, `_e4(0)` extra arg. S: `if (?)` then five `w8 == 0` tests meaning different values; acc++ still dropped; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed; since 2b8e4e09 the loop opens with `// carried between passes, updates not shown: local_24, local_20` (`i` and `acc`, the frame words at `[sp, #0xc]` and `[sp, #0x10]`), which covers the dropped updates: PARTIAL |
| negbias | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e0(0)` etc. extra arg. S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| chars | csw2_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_e0(0)` etc. extra arg. S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| bias | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| holes | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right with raw `w0 == 0`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| fall | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right (raw `w0 == 0`/`w0 == 1`, `eN(…)`), now `return // x0 = 0` (right); result not claimed |
| inloop | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: loop via raw `w8` and `x21`; now headed `// carried between passes, updates not shown: x19, x20, x21`: acc is w19 (`add w19, w19, #0x1`), x20 the post-incremented pointer and x21 the counter (`subs x21, x21, #0x1`), so acc++ is declared, not silently dropped; arms and `eN(…)` calls right; every exit `return // x0 = ?` |
| negbias | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| chars | csw2_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| bias | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| holes | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right with raw `w0 == 0`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| fall | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right (raw `w0 == 0`/`w0 == 1`, `eN(…)`), now `return // x0 = 0` (right); result not claimed |
| inloop | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: loop via raw `w8` and `x21`; now headed `// carried between passes, updates not shown: x19, x20, x21`: acc is w19 (`add w19, w19, #0x1`), x20 the post-incremented pointer and x21 the counter (`subs x21, x21, #0x1`), so acc++ is declared, not silently dropped; arms and `eN(…)` calls right; every exit `return // x0 = ?` |
| negbias | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| chars | csw2_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: mapping right, `eN(…)`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and r+1 is unresolved |
| bias | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: switch on target addresses (case 0x554..) not values, and `_fdef(uVar1 - 0xb)` extra arg. S: ldrsw table undecoded, unlabelled `f100(…)` blocks; every exit `return // x0 = ?`, so no result is claimed and +1 is unresolved; now headed `// 12 stores not shown and not explained`, the twelve `str w0, [sp, #0x8]` (r = f<x>()) the audit lists |
| holes | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: address switch, `default: _f0()`, `_fdef(lVar2)` extra arg. S: table undecoded; every exit `return // x0 = ?`, so no result is claimed; now headed `// 10 stores not shown and not explained`, the ten stores of a call's result to r that the audit lists |
| fall | csw3_O0 | CORRECT | CORRECT | DECLINED | PARTIAL | G exact (switch with fallthrough 0->1->2, r=f<x>() for 3..11). S: table undecoded; every exit `return // x0 = ?`, so no result is claimed; now headed `// 9 stores not shown and not explained`, the nine stores of a call's result to r that the audit lists |
| inloop | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `_fdef(uVar1 - 0xc)` extra arg, address switch. S: `if (?)`, table undecoded, arms are labelled blocks after `indirect_jump(?)` (case 1 `goto loc_964`, case 2 a return, neither tied to a value); every exit `return // x0 = ?`. Now headed `// 13 stores not shown and not explained`, the audit's thirteen, which include acc++ (`str w8, [sp, #0x10]` at 0x95c) and i++ (0x96c), so acc++ is declared, not silently dropped; the loop also lists x0..x7 as carried (the calls clobber them) |
| negbias | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: address switch, `_fdef(uVar1 - 0xb)`. S: table undecoded; every exit `return // x0 = ?`, so no result is claimed; now headed `// 12 stores not shown and not explained`, the twelve stores of a call's result to r that the audit lists |
| chars | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: `switch(param_1) case 0: _f0()` (case values should be 0x61..0x6c), `_fdef(lVar1)`. S: table undecoded; every exit `return // x0 = ?`, so no result is claimed; now headed `// 12 stores not shown and not explained`, the twelve stores of a call's result to r that the audit lists |
| wide64 | csw3_O0 | CORRECT | WRONG | DECLINED | PARTIAL | G: address switch, `_fdef(param_1 - 0xf)`. S: table undecoded, raw `mem32[x29 - 0xc] = w0` spills; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| bias | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table at 0xd04 (decoded by hand, index k -> f(100+k)). S: `indirect_jump(?)`, unlabelled blocks; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and +1 is unresolved |
| holes | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table at 0xd10: 3,8 -> fdef; G exact. S: table now decoded, `switch (?)` with `case 0, 2: f0(…)`, `case 3, 8: goto` fdef, `case 4, 6: f4(…)` and the rest, all 14 entries right against the table bytes; subject `?`, calls `fN(…)`, one `return // x0 = ?`, so no result is claimed and +1 is unresolved |
| fall | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd1e: 3..11 tail-call f<x>; G returns f<x>() right. S: table decoded, `switch (?)` with the 0 -> 1 -> 2 fallthrough and cases 3..11 right against the table bytes; default and the 0/1/2 arm reach `return // x0 = 0`; f3..f11 now end `return // x0 = ?` |
| inloop | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: both exits now `return // x0 = ?` (was a bare `return`; `mov x0, x20; ret` at 0x7cc), so no result is claimed: interface DECLINED, body PARTIAL by the 2026-11-13b rule; table arms are labelled blocks after `indirect_jump(?)`, table undecoded, case 1 (continue, table target 0x7bc) and 2 (break, 0x7cc) not tied to a value; the twelve callees right (`f0`, `f11`, `f10`, `f4`, `f8`, `f6`, `f7`, `f3`, `fdef`, `f9`, `f5`, `f12` by stub); the loop is headed `// carried between passes, updates not shown: x0, x1, x2, x3, x4, x5, x6, x7, x19, x20, x21`, which covers acc++ (`add w20, w20, #0x1`), the pointer (x19) and the counter (x21) |
| negbias | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd37, index x+4. S: table undecoded; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| chars | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd43, index c-97. S: table undecoded; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| wide64 | csw3_O2 | CORRECT | CORRECT | DECLINED | PARTIAL | S decodes this one: `switch (?) { case 0: f0(…) … case 15: f15(…) }` mapping right, subject `?`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and +1 is unresolved |
| bias | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table at 0xd04 (decoded by hand, index k -> f(100+k)). S: `indirect_jump(?)`, unlabelled blocks; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and +1 is unresolved |
| holes | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table at 0xd10: 3,8 -> fdef; G exact. S: table now decoded, `switch (?)` with `case 0, 2: f0(…)`, `case 3, 8: goto` fdef, `case 4, 6: f4(…)` and the rest, all 14 entries right against the table bytes; subject `?`, calls `fN(…)`, one `return // x0 = ?`, so no result is claimed and +1 is unresolved |
| fall | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd1e: 3..11 tail-call f<x>; G returns f<x>() right. S: table decoded, `switch (?)` with the 0 -> 1 -> 2 fallthrough and cases 3..11 right against the table bytes; default and the 0/1/2 arm reach `return // x0 = 0`; f3..f11 now end `return // x0 = ?` |
| inloop | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S: both exits now `return // x0 = ?` (was a bare `return`; `mov x0, x20; ret` at 0x7cc), so no result is claimed: interface DECLINED, body PARTIAL by the 2026-11-13b rule; table arms are labelled blocks after `indirect_jump(?)`, table undecoded, case 1 (continue) and 2 (break) not tied to a value; callees right; the loop is headed `// carried between passes, updates not shown: x0, x1, x2, x3, x4, x5, x6, x7, x19, x20, x21`, which covers acc++ (`add w20, w20, #0x1`), the pointer (x19) and the counter (x21) |
| negbias | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd37, index x+4. S: table undecoded; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| chars | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | ldrb table 0xd43, index c-97. S: table undecoded; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed |
| wide64 | csw3_Os | CORRECT | CORRECT | DECLINED | PARTIAL | S decodes this one: `switch (?) { case 0: f0(…) … case 15: f15(…) }` mapping right, subject `?`; every exit now `return // x0 = ?` (was bare `return`), so no result is claimed and +1 is unresolved |

## Scores: Swift (ssw, ssw2)


| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| sink | ssw_O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra: print args misgrouped (items typed as String with bridgeObject=&segment_command_00000020, separator built from x2/x3, terminator dropped). swiftdc: `let r0 = swift_allocObject(…)`, the three stores through `r0` and `print(r0, " ", "\n")`: exact (the stores were through raw x0) |
| constReturn | ssw_O | CORRECT | PARTIAL | CORRECT | PARTIAL | both leave the 7-entry value table undecoded (Ghidra *(DAT_1510+x*8), swiftdc return ?) |
| biasCalls | ssw_O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: sink constants right, but both print arms misgrouped as in sink, strings as hex. swiftdc: sink(?) loses the merged constants, print arms right |
| ranges | ssw_O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| tuple | ssw_O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| guards | ssw_O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| fall | ssw_O | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc: raw x0 in two conditions |
| area | ssw_O | DECLINED | WRONG | CORRECT | DECLINED | Ghidra: payload read as (byte)param_1.value, rect = in_x1*(byte)x0 (truncates w to 8 bits); tag/second word as in_w2/in_x1. swiftdc: every return ? |
| rectWidth | ssw_O | DECLINED | WRONG | CORRECT | DECLINED | Ghidra returns (byte)x0 instead of the 64-bit width. swiftdc return ? |
| triOr | ssw_O | DECLINED | WRONG | CORRECT | DECLINED | Ghidra returns (byte)x0 instead of n. swiftdc return ? |
| opCode | ssw_O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| sparse | ssw_O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| charSwitch | ssw_O | CORRECT | WRONG | CORRECT | DECLINED | Ghidra: _stringCompareWithSmolCheck((0x61),(0xe1..),expecting=low byte of subject): the compared character is dropped and expecting fabricated (true: lhs literal, rhs subject, expecting 0). swiftdc: all returns ? |
| strSwitch | ssw_O | CORRECT | WRONG | CORRECT | DECLINED | same as charSwitch |
| bitset | ssw_O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra masks right (0x20212a, 0x14) but print misgrouped. swiftdc: mask test as (x8 & x9), print item ? |
| loopSwitch | ssw_O | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc: case arms render empty, sink(?), return ?; the loop is now headed `// carried between passes, updates not shown: x19, x20, x21`: acc is x19 (`add x8, x19, #0x1` / `sub x8, x19, #0x5` / 0, then `add x19, x8, x8, lsl #1`), x20 the count and x21 the element pointer, so the acc updates are declared, not silently missing; the tests are on raw x9 and x20 |
| sink | ssw_Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: the two default-argument thunks are named Swift::_print, so it shows three print calls with in_x2/in_x3 junk. swiftdc print([…], ?, ?) |
| constReturn | ssw_Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| biasCalls | ssw_Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: three print calls per print arm (default-arg thunks misnamed). swiftdc: print([…], ?, ?) |
| ranges | ssw_Onone | CORRECT | CORRECT | CORRECT | DECLINED | Ghidra ~= calls and 1/2/3/0 right (its witness-table args are garbled; ABI plumbing, not scored for either tool). swiftdc ~=(?, ?), return ?; now headed `// 5 stores not shown and not explained`, the audit's five |
| tuple | ssw_Onone | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc raw-register branches, return ? |
| guards | ssw_Onone | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc return ? |
| fall | ssw_Onone | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc raw x0/x9 in conditions |
| area | ssw_Onone | DECLINED | WRONG | CORRECT | DECLINED | as ssw_O |
| rectWidth | ssw_Onone | DECLINED | WRONG | CORRECT | DECLINED | as ssw_O |
| triOr | ssw_Onone | DECLINED | WRONG | CORRECT | DECLINED | as ssw_O |
| opCode | ssw_Onone | CORRECT | CORRECT | CORRECT | DECLINED | ldrsw jump table at 0x19c8: Ghidra decodes case k -> k+1 (verified by hand). swiftdc indirect_jump(?), return ?, and renders the table as phantom sub_19c8; now headed `// 10 stores not shown and not explained`, the ten per-case result stores the audit lists |
| sparse | ssw_Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| charSwitch | ssw_Onone | CORRECT | PARTIAL | CORRECT | DECLINED | Ghidra: == gets an extra in_x4/in_x5 argument, "é" left as s__00002c77; values right. swiftdc ==(?, ?), return ?; now headed `// 8 stores not shown and not explained`, the audit's eight; each literal's first word is now shown stored after its `Character.init`, `mem64[local_30] = x0` (0x1b18), `mem64[local_50] = x0` (0x1b9c), `mem64[local_70] = x0` (0x1c20), right, value raw; every return is still ? |
| strSwitch | ssw_Onone | CORRECT | PARTIAL | CORRECT | DECLINED | Ghidra: extra in_x4/in_x5 argument to ==. swiftdc return ?; now headed `// 8 stores not shown and not explained`, the audit's eight; each literal's first word is now shown stored, `mem64[local_30] = x0` (0x1cec), `mem64[local_50] = x0` (0x1d70), `mem64[local_70] = x0` (0x1df4): the instructions store x0 to those slots, but x0 there is the result of the `String.init` call that the render folds into the `==` line below the store, so each store is printed above the call that makes its value; the raw register claims no value, so nothing is false, and every return is still ? At 6b883577 the stored value prints `?` in place of the raw register (`mem64[local_N] = ?`): still an unresolved piece, and it no longer reads as the entry value; score unchanged. |
| bitset | ssw_Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: three print calls per arm (default-arg thunks misnamed). swiftdc raw x0, print([…], ?, ?) |
| loopSwitch | ssw_Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra right, but the iterator element and nil flag are read from locals never shown being written. swiftdc: arms empty, `makeIterator(self: ?)`, sink(?), return ?; now headed `// 9 stores not shown and not explained`: the audit's nine include the four writes of the updated acc to its variable at [x29-0x20] (0x21cc acc+1, 0x223c acc-5, 0x2274 0, 0x228c acc*3), so the acc updates are declared, not silently missing. The copies of the same values through the spill slots (sp+0x28, [x29-0x60]) are neither shown nor counted. Now also `mem64[local_48] = arg0` (`stur x0, [x29, #-0x38]` at 0x210c, x0 reloaded from the spill of arg0) before `makeIterator`, right |
| sink | ssw_Osize | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra: print hidden in _OUTLINED_FUNCTION_3(). swiftdc folds the outlined fragments into print(r0," ","\n"); the stores are through `r0` now (were raw x0): exact |
| constReturn | ssw_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | table undecoded by both |
| biasCalls | ssw_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | ldrb table at 0x1320 (verified): Ghidra decodes all 8 cases, print arms opaque outlined calls. swiftdc switch(?) on the right index, sink(?), print(?, " ", "\n") |
| ranges | ssw_Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| tuple | ssw_Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| guards | ssw_Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| fall | ssw_Osize | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc raw x0 |
| area | ssw_Osize | DECLINED | DECLINED | CORRECT | DECLINED | ldrb table at 0x1328 (tag 0->1, 1->w*h, 2->n+3, 3->empty/dot): Ghidra "could not recover jumptable", renders an indirect call; swiftdc indirect_jump(?), return ? |
| rectWidth | ssw_Osize | DECLINED | WRONG | CORRECT | DECLINED | as ssw_O |
| triOr | ssw_Osize | DECLINED | WRONG | CORRECT | DECLINED | as ssw_O |
| opCode | ssw_Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| sparse | ssw_Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| charSwitch | ssw_Osize | CORRECT | WRONG | CORRECT | DECLINED | Ghidra values right, compares and epilogue in opaque outlined calls. swiftdc return ?; RUBRIC.md: the "a"/"b" small-string bits shown as `&segment_command_00000020.nsects+1/+2` |
| strSwitch | ssw_Osize | CORRECT | PARTIAL | CORRECT | DECLINED | as charSwitch |
| bitset | ssw_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra print outlined, strings hex. swiftdc (x8 & x9), print(?, …) |
| loopSwitch | ssw_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | ldrb table at 0x132c (verified): Ghidra decodes all 5 arms, returns through _OUTLINED_FUNCTION_5. swiftdc indirect_jump(?), sink(?), return ?; the loop is headed `// carried between passes, updates not shown: x19, x20, x21` (the x0..x7 the first pass listed are gone), each written in the loop: acc is x19 (`add x19, x19, #0x1`, `sub x19, x19, #0x5`, `mov x19, #0x0`, `add x19, x19, x19, lsl #1`), x20 the counter (`subs x20, x20, #0x1` at 0xf88) and x21 the element pointer (`ldr x8, [x21], #0x8` at 0xf48), so the default arm's acc=0 and acc*=3 are declared, not silently missing |
| s | ssw2_O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra print misgrouped. swiftdc: stores through `r0` (were raw x0), exact |
| t | ssw2_O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra print misgrouped. swiftdc stores raw x20/x19 |
| holes | ssw2_O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: table undecoded, "Z" shown as &segment_command_00000020.maxprot+2. swiftdc t("Z") / t(?); RUBRIC.md: the "Z" literal shown as `&segment_command_00000020.maxprot+2` (unrelated symbol) is a false claim |
| empties | ssw2_O | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra: right, small strings as hex. swiftdc: t(?) for the merged string, raw x0 |
| big | ssw2_O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: "b0".."b9", "d0", "e0" rendered as "" (an address 0x30xx read as a string), and the final tail call t(a49/b39/c39/d0/e0/zz) is dropped (LAB_00001158: return). swiftdc: every literal right, shared tail t(?), raw x0 |
| tokValue | ssw2_O | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra: num(n) returns (byte)x0; ident's count built from (byte)x0. swiftdc now `return Swift.String.count.getter(?, ?)` for ident (right callee, tail call at tag 1), args `?`; num and the table arm still `return ?`; tag tests on raw w2/w8 |
| nested | ssw2_O | DECLINED | WRONG | CORRECT | DECLINED | Ghidra: b(n) test is (byte)n < 6 (true: signed n > 5 on 64 bits; wrong for n=256 or n=-1). swiftdc return ? |
| s | ssw2_Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra three print calls (default-arg thunks misnamed). swiftdc print([…], ?, ?) |
| t | ssw2_Onone | CORRECT | WRONG | CORRECT | PARTIAL | as s |
| holes | ssw2_Onone | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc raw x0/x9 |
| empties | ssw2_Onone | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc raw x0/x9 |
| big | ssw2_Onone | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc all 133 literals right, raw x0/x9 |
| tokValue | ssw2_Onone | DECLINED | WRONG | CORRECT | DECLINED | Ghidra (byte)x0 for num; constants shown as &MACH_HEADER.magic+k. swiftdc return ? |
| nested | ssw2_Onone | DECLINED | WRONG | CORRECT | DECLINED | Ghidra (byte)n < 6. swiftdc return ? |
| s | ssw2_Osize | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra print outlined. swiftdc: stores through `r0` (were raw x0), exact |
| t | ssw2_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra print outlined. swiftdc raw x20/x19 |
| holes | ssw2_Osize | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra table undecoded. swiftdc only t(?), no condition; RUBRIC.md: "Z" shown as `&segment_command_00000020.maxprot+2` |
| empties | ssw2_Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | ldrb table at 0x13b0 (verified): Ghidra decodes it, strings hex. swiftdc switch(?) right, strings ? |
| big | ssw2_Osize | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra: "d0"/"e0" rendered as "", literals as &DAT_ addresses inside outlined calls. swiftdc literals right, switch(?), tail t(?) |
| tokValue | ssw2_Osize | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra: num(n) returns (byte)x0; ident's count built from (byte)x0. swiftdc now `return Swift.String.count.getter(?, ?)` for ident (right callee, tail call at tag 1), args `?`; num and the table arm still `return ?`; tag tests on raw w2/w8 |
| nested | ssw2_Osize | DECLINED | WRONG | CORRECT | DECLINED | as ssw2_O |


## Totals (132 function-builds)

| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|---|
| Ghidra | interface | 111 | 0 | 6 | 15 |
| Ghidra | body | 60 | 17 | 54 | 1 |
| swiftdc | interface | 69 | 0 | 14 | 49 |
| swiftdc | body | 13 | 69 | 27 | 23 |

Split by language:

| tool | axis | C (63) | Swift (69) |
|---|---|---|---|
| Ghidra | interface | 57 C / 6 W | 54 C / 15 D |
| Ghidra | body | 37 C / 3 P / 23 W | 23 C / 14 P / 31 W / 1 D |
| swiftdc | interface | 14 W / 49 D | 69 C |
| swiftdc | body | 1 C / 38 P / 24 W | 12 C / 31 P / 3 W / 23 D |

**Secondary count (swiftdc's bare `return` read as a decline; 2026-11-13 figures, not recomputed for this run).** This affects only the C functions. swiftdc interface becomes 69 CORRECT / 63 DECLINED. swiftdc body becomes 12 CORRECT / 77 PARTIAL / 15 WRONG / 28 DECLINED. The 15 WRONG that remain all drop real code: loopsw, interp, inloop (both C files) and the Swift loopSwitch. Ghidra is unaffected: it never prints a bare `return`, and its six `void` prototypes are explicit result claims.

**Phantom functions.**
- **Ghidra: 10.**
  - Eight are `switchD_000007b8::caseD_0` to `caseD_3`, in both csw_O2 and csw_Os. These are interior computed-goto labels of interp, each given its own prototype (`void caseD_0(byte *param_1,int param_2)`).
  - Two are the external `dyld_stub_binder` placeholder in the same two builds, decompiled as `halt_baddata()`.
- **swiftdc: 10.** All are ldrsw jump tables rendered as `sub_XXXX { trap() }`, and LC_FUNCTION_STARTS lists every one of these addresses (`_bias+244` and so on):
  - csw_O0: `sub_10ac`.
  - csw3_O0: `sub_604`, `sub_710`, `sub_824`, `sub_988`, `sub_ab0`, `sub_bd4`, `sub_d2c`.
  - ssw_Onone: `sub_17b4`, `sub_19c8`.

**Missing functions.** 0 for both tools.

## Telling examples

### Ghidra beats swiftdc

1. **csw3 bias at -O2/-Os: compressed jump table** (`adr; ldrb w11,[x9,x8]; add x10,x10,x11,lsl #2; br x10`; byte table at 0xd04; decoded by hand: index k goes to f(100+k), default fdef, then +1).
   - Ghidra: `switch(param_1) { case 100: iVar1 = _f100(); break; ... case 0x6f: iVar1 = _f111(); break; default: iVar1 = _fdef(); } return iVar1 + 1;`. This is exact.
   - swiftdc: `/* unresolved indirect branch @ 0x588 */ indirect_jump(?)` followed by unlabelled `loc_58c: f100(…) return`, `loc_594: f111(…) return`, and so on. No case values are shown and the +1 is lost.
   - The same holds for all six adr+ldrb tables in csw3 and both its builds. swiftdc decodes only wide64, which has no bias, and even there it prints `switch (?)`.
2. **loopsw at -O2** (truth: op 0 acc+=1, 1 continue, 2 break, 3 acc*=2, 4 acc-=3, default acc=ext(acc), then acc^=i).
   - Ghidra recovers all of it: `if (iVar1 == 0) { uVar2 = uVar2 + 1; goto LAB_0000072c; } ... uVar2 = uVar2 << 1; ... uVar2 = uVar2 - 3; ... LAB_0000072c: uVar2 = uVar2 ^ (uint)uVar3;`.
   - swiftdc: `if (w8 == 0) { loc_72c: } else { if (w8 != 1) { loc_780: ext(…) goto loc_72c } }` and then `return`. Case 0 reads as a no-op, and case 1 (continue, which skips the xor) looks the same as case 0. The Swift loopSwitch fails the same way in all three builds.
3. **opCode at -Onone** (ldrsw table at 0x19c8; case k returns k+1).
   - Ghidra: `switch(param_1.value) { case 0: local_18 = 1; ... case 9: local_18 = 10; }`.
   - swiftdc: `indirect_jump(?) ... return ?`, and it renders the table itself as a phantom function `sub_19c8 { trap() }`.

### swiftdc beats Ghidra

1. **area, rectWidth and triOr in ssw** (all builds; truth: rect returns w*h on full 64-bit words).
   - Ghidra: `uVar2 = (ulong)(byte)param_1.value; ... _Var1 = in_x1 * uVar2;`. The code is `mul x10, x1, x0`, but Ghidra truncates w to 8 bits, so rect(300, 2) would give 88. Its empty/dot test `in_x1 != 0 || uVar2 != 0` is truncated the same way.
   - swiftdc: `ssw.area(ssw.Shape) -> Swift.Int { if ((w2 & 0xff) > 1) { ... return ? } }`. It declines the values and its header is exact.
   - The same byte truncation makes tokValue and nested (ssw2) WRONG in every build. nested claims `(byte)n < 6`; the truth is a signed 64-bit n > 5.
2. **C at -O0: Ghidra adds call arguments** (truth: `bl _e0` with no argument set up; e0 is `int e0(void)`).
   - Ghidra: `local_14 = _e0(0);`, `_ext(0,1)`, `_ext(param_1 + -0xd,0)`, and in csw3 `_fdef(uVar1 - 0xb)`. A leftover `subs` result is rendered as an argument.
   - This makes 17 of Ghidra's 21 C bodies at -O0 WRONG. csw3_O0 chars also gets wrong case values: `switch(param_1) { case 0: _f0(); ...}` on the raw character, when the truth is 'a' (0x61) -> f0.
   - swiftdc: `e0(…)`, `fdef(…)`. It never invents an argument count, but it never shows one either.
3. **interp at -O2/-Os: function boundary.**
   - Ghidra: `void _interp(byte *param_1) { (**(code **)((ulong)*param_1 * 8 + 0x4000))(param_1 + 1,1); return; }`. It then emits four extra "functions" `switchD_000007b8::caseD_0..3` with invented parameters. The single computed-goto function is split into five, and its int result is claimed `void`.
   - swiftdc keeps one function `_interp` with four `indirect_jump(?)`. Since 445a6081 that body is PARTIAL: the halt return prints, and each jump names the registers its arm set, though not the values.
   - Runner-up: **ssw2 big at -O**. Ghidra renders "b0".."b9", "d0" and "e0" as `""` and drops the closing tail call t(…). swiftdc gets all 133 literals right.

## Observation

Ghidra decodes every jump-table form here (compressed ldrb, ldrsw, Swift enum tags at -Onone). Its C bodies at -O2/-Os are 31 of 33 CORRECT or PARTIAL, and its two WRONG there are `void` tail calls. Its 54 WRONG bodies come from fabrication, not from switch recovery:
- extra call arguments at -O0;
- byte-truncated enum payloads;
- misgrouped `print` arguments;
- `void` tail calls.

swiftdc has no compressed-table decoding in C (`indirect_jump(?)` with unlabelled blocks). At c7903f8 a bare `return` survives only where a tail call's result is lost (14 C rows); every `r + 1` and table value now ends in `return // x0 = ?`, which claims nothing. Of 63 C bodies, 1 is right (lookup at -O0), 38 are PARTIAL and 24 WRONG, and it still turns ldrsw tables at -O0 into phantom functions. In Swift it is never wrong about an interface, but it declines 23 bodies and empties the case arms of every loop switch.
