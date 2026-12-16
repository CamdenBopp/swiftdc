# Frames area: Ghidra 12.2 vs swiftdc (`disasm --structured`)

Scope: 34 builds of five fixtures (frames.c, frames2.c, callers.c, cond.c, sframes.swift). Every user-written function in every build is scored; compiler helpers (`OUTLINED_FUNCTION_*`, `.cold.*`, `Big` accessors, value witnesses, sanitizer ctors) are skipped. Ground truth: fixture comments plus `llvm-objdump` of each dylib. Where -O2 folds undefined-behaviour reads (frames2.c at -O2: `big_frame` returns `n`, `mid_frame` returns 0, `vla`/`aligned64` return garbage), the binary is the truth.

Rules applied to both tools:

- Ghidra's interface is the decompiled C prototype; `undefined1[16]` results or parameters count as DECLINED, `undefined8` with a shown value counts as typed. swiftdc's C output has no prototype line, so its interface is read from the `argN` it uses and the `return` it prints. Swift functions take the demangled header.
- A value shown as `___chkstk_darwin`'s return (`uVar1 = chkstk()`, `extraout_x1`) when the binary uses the preserved argument register is WRONG: it misattributes the value. A bare `extraout_*`/`unaff_*`/raw `xN` is a DECLINED piece (PARTIAL).
- **`W*`** marks a swiftdc cell that is WRONG only because a value-returning C function renders a bare `return` (or no return), with the value silently absent. It counts as WRONG in the main totals; the alternative totals read it as a decline (interface DECLINED, body PARTIAL).
- Instrumented builds: instrumentation calls may be shown or hidden, but shown with a missing, extra or fabricated argument is WRONG. Both tools omit `__tsan_func_entry`'s return-address argument; that omission is tolerated for both.
- A folded volatile reload (`return x + 3` for `g_sink = x; return g_sink + 3`) is WRONG. A silently dropped store (`buf[63] = 0`, `var x = 0`) is WRONG.
- 2026-11-13b re-score, swiftdc columns only (RUBRIC.md addendum). `return // x0 = <value>` states what x0 holds and claims no result: the interface result is DECLINED, and the commented value is scored as the shown result value in the body (right: CORRECT, or PARTIAL with raw or `?` pieces elsewhere; wrong: WRONG). A value-returning function that still shows a bare `return` or no value stays `W*`. Only rows whose function text changed between the two swiftdc renders were re-scored.
- Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 113 rows were examined and 31 changed score. Interface: 23 rows went down from CORRECT to DECLINED (`lj` in 10 frames.c builds now prints `longjmp(0x…, ?)` where it printed `arg0`; `vla` and `aligned64` in six frames2.c builds now end in `return // x0 = <buffer address>`, a true statement that claims no result, where a bare `return` had been read as the garbage result; `vla` at f2_pcg now prints `sink(?, ?, …)`), and 7 rows went up from WRONG to DECLINED (`big_fp`, same `x0` comment). Body: 1 row went up from WRONG to PARTIAL (`two_args` at f2_asan: `use(?, …)` replaces the two-argument `use(arg0, arg1)`); the 7 `big_fp` rows stay WRONG but lose their `W*`, because the `x0` comment is not the result (d0). Two body cells gain the `W*` mark without changing score (`caller_f`, `vla` at frames_ubsan: the calls now elide their arguments instead of printing `()`). No row went down on the body axis. In the pcg, tsan and asan builds of frames2.c every call to an in-image callee now prints its arguments as `?` (`sink(?, ?, …)`, `use(?, …)`); that lowers no score beyond the one `vla` interface.
- Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 193 rows were examined and 156 changed score, every one upward; 5 more keep their score but gain the `W*` mark. Interface: 116 rows went up from WRONG to DECLINED, almost all because a bare `return` (or no return) became `return // x0 = ?` or `return // d0 = ?`, which claims no result. 16 rows went up from DECLINED to CORRECT: `lj` in all ten frames.c builds now passes `(arg0 << 32) >>ˢ 32`, the int `v`, to longjmp where it printed `?`, and `vla` in six frames2.c builds (O2, Os, bti, omit, cov, nosp) lost its `x0 = <buffer address>` comment and is back to the bare `return` this table reads as the garbage result, as at f2_sp. Body: 136 rows went up from WRONG to PARTIAL. Most are the same `x0 = ?` comment. The rest are sanitizer rows: every runtime hook now elides its arguments (`__tsan_func_exit(…)`, `__sanitizer_cov_trace_pc_guard(…)`, `__asan_report_store8(…)`), which removes the fabricated or dropped arguments that made them WRONG. No row went down. Two renders got worse on a line without moving the score: `big_args` at f2_ubsan no longer shows the `use(a)` call (`bl _use` at 0x9ec), and stays WRONG for that instead of the missing ubsan arguments; `vla` at the six frames2.c builds above dropped a true x0 comment. Rows still WRONG on the body for a reason other than `W*`: the dropped `buf[63] = 0` store in `protected` (frames_O2 through frames_ubsan) and the dropped `x = 0` in `fpKeep`; `fuse` storing `d0` where the binary stores `fcvtzs(d0)`; `OUTLINED_FUNCTION_0()` with no arguments in `vla` at f2_ubsan; and `let r1 = __stack_chk_fail()` feeding `_Unwind_Resume(r1)` in `tempAlloc` at sf_tsan, where x0 is the landing pad's exception. The pattern-fill and `withUnsafeTemporaryAllocation` loops now print as `do { … } while`, with no per-lap updates in any scored function, which moves no score.

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 11 rows were examined and 8 changed score: 2 up, 6 down. Down, interface only, CORRECT to DECLINED: `vla` in six frames2.c builds (f2_O2, f2_Os, f2_bti, f2_omit, f2_cov, f2_nosp) ends in `return // x0 = buffer0` again, where the 2026-12-03 render had a bare `return` (no return at f2_nosp) that this table reads as the garbage result. The comment is true (`sub x0, x9, x8; mov sp, x0; bl _sink`, and sink writes only x8 and x9), and it is the value the binary returns, so the render gained a true statement; the score falls only because the rubric reads an `x0` comment as no result claim. This is the 2026-11-30 state of the same six rows, scored the same way. Their body cells do not move (P, and C at f2_nosp). Up, body only, WRONG to PARTIAL, both at f2_ubsan: `big_args` shows the `use(?, …)` call again (`bl _use` at 0x9ec, missing at 2026-12-03), and `vla` prints `OUTLINED_FUNCTION_0(…)` where it printed `OUTLINED_FUNCTION_0()`, so it no longer denies the helper's inputs. Three rows keep their score: `vla_cond` (cond) also regains a true `return // x0 = buffer0` on a void function, which claims nothing; `bigTuple` at sf_tsan prints `_consumeAndCreateNew(?)` for a callee that takes the buffer in x0 (was `()`); `big3` at callers_O2 prints the stored byte as `?` where it printed the raw `w1`, which was the argument b, a small loss that stays inside `W*`.

**Re-score 2026-12-12: swiftdc columns re-scored at revision 852d82be for the functions whose render changed; Ghidra columns are copied unchanged.** 123 rows had a changed render and 60 changed score, all up. Body PARTIAL to CORRECT, 25: `sink` in ten builds and `lj` in seven, whose one global is now named (`mem64[&g_sink] = …`, `longjmp(&jb, …)`), and `sj` in the eight f2 builds, where `setjmp(&jb)`, `sink(0, arg0)` and the commented x0 are all right. Interface and body WRONG to DECLINED and PARTIAL, 17: `use` in eleven builds, `fuse` in three and `big3`, `small1`, `bigf`, which showed no return and now end in `return // x0 = ?` or `// d0 = ?`. Interface WRONG to DECLINED with the body still WRONG, 9: `fuse` where the store still shows d0 for fcvtzs(d0). Body WRONG to PARTIAL, 9: `big_fp` in eight builds, whose `return // x0 = <buf>` (the argument sink left in x0) is `return // d0 = ?` from 852d82be, and `tempAlloc` at sf_tsan, where `__stack_chk_fail()` no longer feeds `_Unwind_Resume`. At 44baa409 `big_fp` at f2_O0 and f2_pat0 had regressed from `d0 = ?` to the same leftover x0; 852d82be fixed it before this table was written, so those two rows are unchanged. Rows whose score did not move keep their 2026-12-08 note: where one says `&jb` or `g_sink` is raw, the render now names it, and another unresolved piece keeps the row PARTIAL.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 9 rows were examined: tempAlloc at sf_O, sf_Onone, sf_Osize, sf_asan, sf_cov, sf_prof, sf_tsan, tempFixed at sf_Onone, and vla_cond at cond. None changed score. The tempAlloc and tempFixed calls now name the closure in full (`closure #1 in Swift.withUnsafeTemporaryAllocation<…>(of:capacity:_:)`), which swift-demangle confirms. vla_cond's guard reads `if (? != 0)` where it read the raw, true `x1`: less precise, still PARTIAL.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 2 rows were rewritten and 2 function-builds changed score (interface/body), none down: cbig (C/P to C/C); csmall (C/P to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 17 rows were rewritten and 17 function-builds changed score (interface/body): fpKeep (C/W to C/P); fuse (D/W to D/P); protected (D/W to D/P). SUMMARY.md has the classes of change.

| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| big_frame | frames_O2 | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_O2 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_O2 | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_O2 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_O2 | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_O2 | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_O2 | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_O2 | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_O2 | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| big_frame | frames_bti | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_bti | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_bti | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_bti | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_bti | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_bti | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_bti | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_bti | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_bti | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| big_frame | frames_omit | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_omit | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_omit | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_omit | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_omit | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_omit | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_omit | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_omit | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_omit | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| big_frame | frames_clash | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_clash | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_clash | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_clash | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_clash | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_clash | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_clash | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_clash | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_clash | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| big_frame | frames_cov | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_cov | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_cov | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_cov | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_cov | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_cov | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_cov | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb and cov counters raw, `sink(…)` |
| lj | frames_cov | C | C | C | P | swiftdc: now longjmp(0x…, (arg0 << 32) >>ˢ 32): v as an int (binary `mov x1, x0`); &jb raw |
| two_args | frames_cov | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided, cov counter raw |
| big_frame | frames_pat | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_pat | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_pat | C | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); memset(buffer0, 170, n << 3) under a raw x0 guard; sink(…) unresolved |
| aligned64 | frames_pat | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_pat | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_pat | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_pat | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_pat | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_pat | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| big_frame | frames_pcg | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_pcg | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_pcg | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_pcg | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_pcg | C | C | D | W | swiftdc: trace_pc_guard(…) now elided; `return // x0 = (r0 + 1)` right; still drops the buf[63]=0 store |
| fpsaved | frames_pcg | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_pcg | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_pcg | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_pcg | C | C | D | P | swiftdc: trace_pc_guard(…) now elided (was extra arg1); `let r0 = use(…)`, `return // x0 = (r0 + arg1)` right; result not claimed |
| big_frame | frames_sp | W | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| mid_frame | frames_sp | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| vla | frames_sp | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| aligned64 | frames_sp | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`): result declined, no longer read as void; sink(…) and stack-guard compare unresolved |
| protected | frames_sp | C | C | D | W | swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_sp | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return): the use(a) * a + b result is declined; use(…) arguments elided |
| sj | frames_sp | W | W | D | P | Ghidra: sj shown void, return value dropped; swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb and stack-guard compare raw, `sink(…)` |
| lj | frames_sp | C | C | C | C | swiftdc: now `longjmp(&jb, (arg0 << 32) >>ˢ 32)`: the buffer named, v as an int (binary `mov x1, x0`) |
| two_args | frames_sp | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided, stack-guard compare raw |
| big_frame | frames_tsan | W | W | D | P | swiftdc: tsan hooks now elided (`__tsan_func_exit(…)`, was fed a value); `return // x0 = ?` (was bare `return`); sink(…) unresolved |
| mid_frame | frames_tsan | C | C | D | P | swiftdc: tsan hooks now elided (`__tsan_func_exit(…)`, was fed a value); `return // x0 = ?` (was bare `return`); sink(…) unresolved |
| vla | frames_tsan | C | P | D | P | swiftdc: tsan hooks now elided (`__tsan_func_exit(…)`, was fed a value); `return // x0 = ?` (was bare `return`); sink(…) unresolved |
| aligned64 | frames_tsan | C | C | D | P | swiftdc: tsan hooks now elided (`__tsan_func_exit(…)`, was fed a value); `return // x0 = ?` (was bare `return`); sink(…) unresolved |
| protected | frames_tsan | C | C | D | P | swiftdc: the buf[63]=0 store is now shown (`mem8[local_29] = 0`); tsan hook arguments `…`, guard test on raw x9/x8; x0 comment right (r0 + 1) |
| fpsaved | frames_tsan | D | C | D | P | swiftdc: tsan hooks now elided (`__tsan_func_exit(…)`, was fed a value); `return // d0 = ?` (was bare `return`); use(…) unresolved |
| sj | frames_tsan | C | C | D | P | swiftdc: sink(…) no longer bound as a value, func_exit(…) elided; `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)` right; &jb raw |
| lj | frames_tsan | C | C | C | P | swiftdc: now longjmp(0x…, (arg0 << 32) >>ˢ 32): v as an int (binary `mov x1, x0`); &jb raw |
| two_args | frames_tsan | C | C | D | P | swiftdc: func_entry/func_exit now elided (were extra arg1 and r0); x0 comment right (r0 + arg1) |
| big_frame | frames_ubsan | W | W | D | P | swiftdc: ubsan handler arguments now elided (were dropped or extra); `return // x0 = ?` (was bare `return`); checks `if (?)` |
| mid_frame | frames_ubsan | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); cold call `mid_frame.cold.1(?, …)` |
| vla | frames_ubsan | C | W | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); OUTLINED_FUNCTION_0(…) and ubsan handlers elided; Ghidra: OUTLINED_FUNCTION_0() with no arguments, unaff_x20 |
| aligned64 | frames_ubsan | W | W | D | P | Ghidra: void, return value moved into ___stack_chk_fail(x[1]+k); swiftdc: now `return // x0 = ?` (was bare `return`), add_overflow(…) elided |
| protected | frames_ubsan | W | W | D | W | Ghidra: void, strlen+1 passed to ___stack_chk_fail; swiftdc: now `let r0 = strlen(…)`, `return // x0 = (r0 + 1)`, right (was bare return); still drops the buf[63]=0 store |
| fpsaved | frames_ubsan | D | C | D | P | swiftdc: ubsan handler arguments now elided (were dropped or extra); `return // d0 = ?` (was bare `return`); checks `if (?)` |
| sj | frames_ubsan | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); setjmp(0x…) raw, sink(…), add_overflow(…); overflow test on n + 1 right |
| lj | frames_ubsan | C | C | C | P | swiftdc: now longjmp(0x…, (arg0 << 32) >>ˢ 32): v as an int (binary `mov x1, x0`); &jb raw |
| two_args | frames_ubsan | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `return // x0 = (r0 + arg1)`, right (was bare return); `use(…)`, overflow guard `if (?)` |
| big_frame | frames_asan | C | C | W* | W* | swiftdc: sink(…), no return value |
| mid_frame | frames_asan | C | C | W* | W* | swiftdc: bare `return`, value missing |
| vla | frames_asan | C | W | W* | W* | swiftdc: asan hooks now elided (report_load8 was missing its address); still a bare `return`, value missing |
| aligned64 | frames_asan | C | C | W* | W* | swiftdc: the fabricated `if (error == nil)` is now `if (x21 == 0)` (the fake-stack pointer, true) and `if (!__asan_stack_malloc_2(…))`; still a bare `return` |
| protected | frames_asan | C | C | W* | W* | swiftdc: strncpy(?, …), no return value |
| fpsaved | frames_asan | D | C | D | P | swiftdc: now `return // d0 = ?` (was no return); use(…) unresolved |
| sj | frames_asan | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw, `sink(…)` |
| lj | frames_asan | C | C | C | P | swiftdc: __asan_handle_no_return(…) now elided (was extra arg0); longjmp(0x…, (arg0 << 32) >>ˢ 32) shows v; &jb raw |
| two_args | frames_asan | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(…)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed, argument elided |
| sink | f2_O2 | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_O2 | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_O2 | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_O2 | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_O2 | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_O2 | C | W | D | P | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: ends in `return // x0 = buffer0` again (was a bare `return`): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; sink(buffer0, arg0); stack-guard compare raw `x9 != x8` |
| alloca_after | f2_O2 | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_O2 | C | C | D | P | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw `x9 != x8` |
| big_args | f2_O2 | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_O2 | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_O2 | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_O2 | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_O2 | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_O2 | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_Os | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_Os | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_Os | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_Os | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_Os | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_Os | C | W | D | P | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: ends in `return // x0 = buffer0` again (was a bare `return`): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; sink(buffer0, arg0); stack-guard compare raw `x9 != x8` |
| alloca_after | f2_Os | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_Os | C | C | D | P | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw `x9 != x8` |
| big_args | f2_Os | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_Os | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_Os | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_Os | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_Os | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_Os | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_bti | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_bti | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_bti | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_bti | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_bti | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_bti | C | W | D | P | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: ends in `return // x0 = buffer0` again (was a bare `return`): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; sink(buffer0, arg0); stack-guard compare raw `x9 != x8` |
| alloca_after | f2_bti | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_bti | C | C | D | P | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw `x9 != x8` |
| big_args | f2_bti | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_bti | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_bti | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_bti | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_bti | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_bti | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_omit | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_omit | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_omit | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_omit | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_omit | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_omit | C | W | D | P | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: ends in `return // x0 = buffer0` again (was a bare `return`): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; sink(buffer0, arg0); stack-guard compare raw `x9 != x8` |
| alloca_after | f2_omit | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_omit | C | C | D | P | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw `x9 != x8` |
| big_args | f2_omit | C | W | W* | W* | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: sink(buf, ?), use(?), no return |
| fpsaved | f2_omit | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_omit | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_omit | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_omit | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_omit | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_cov | C | C | C | P | swiftdc: g_sink raw and raw cov counter x9 |
| use | f2_cov | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_cov | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_cov | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_cov | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; cov counter and stack-guard compare raw |
| vla | f2_cov | C | W | D | P | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: ends in `return // x0 = buffer0` again (was a bare `return`): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; sink(buffer0, arg0); stack-guard compare raw `x9 != x8` |
| alloca_after | f2_cov | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_cov | C | C | D | P | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw `x9 != x8` |
| big_args | f2_cov | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_cov | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_cov | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_cov | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb and cov counters raw |
| two_args | f2_cov | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed; cov counter store raw |
| konst | f2_cov | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; cov counter and stack-guard compare raw |
| sink | f2_nosp | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_nosp | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_nosp | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_nosp | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was no return); sink(buf, ?) |
| mid_frame | f2_nosp | C | C | D | C | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed |
| vla | f2_nosp | C | W | D | C | Ghidra: _sink() with no arguments; binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now ends in `return // x0 = buffer0` (was no return at all): true, since sink leaves x0, but a comment that claims no result, so interface C -> D as at 2026-11-30; body exact: sink(buffer0, arg0) and the x0 value |
| alloca_after | f2_nosp | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_nosp | C | C | D | C | binary returns garbage (UB fold): x0 is left as sink's first argument; swiftdc: now `return // x0 = <buffer address>`, true (was bare return, read as returning nothing); result not claimed, so interface C -> D |
| big_args | f2_nosp | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was no return); sink(buf, ?), use(?) |
| fpsaved | f2_nosp | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_nosp | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_nosp | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_nosp | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_nosp | C | C | D | C | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed |
| sink | f2_sp | C | C | C | P | swiftdc: g_sink as raw mem64[0x…] |
| use | f2_sp | C | W | D | P | Ghidra folds the volatile g_sink reload; swiftdc: now `return // x0 = ?` (was bare `return`); g_sink raw |
| fuse | f2_sp | D | C | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_sp | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_sp | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_sp | C | W | C | P | Ghidra: _sink() with no arguments; swiftdc: swiftdc: stack-guard compare as raw `x9 != x8` |
| alloca_after | f2_sp | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_sp | C | C | C | P | binary returns garbage (UB fold); swiftdc: swiftdc: stack-guard compare as raw `x9 != x8` |
| big_args | f2_sp | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_sp | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_sp | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (was bare `return`) |
| sj | f2_sp | W | W | D | P | Ghidra: sj shown void, return value dropped; swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb and stack-guard compare raw |
| two_args | f2_sp | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed; stack-guard compare raw `x9 != x8` |
| konst | f2_sp | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_pcg | C | C | C | P | swiftdc: trace_pc_guard(…) now elided (was extra arg1); g_sink raw |
| use | f2_pcg | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_pcg | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_pcg | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: trace_pc_guard(…) elided, `return // x0 = ?` (was bare `return`); sink(?, ?, …) |
| mid_frame | f2_pcg | C | C | D | P | binary returns 0 (UB fold); swiftdc: now `return // x0 = 0`, right (was bare return); result not claimed; stack-guard compare raw; sink arguments now `sink(?, ?, …)` |
| vla | f2_pcg | C | P | D | P | Ghidra: extraout_x8 size; swiftdc: now `sink(?, ?, …)` (was sink(<a>, arg0)), so n is no longer shown; bare return (binary returns garbage); stack-guard compare raw |
| alloca_after | f2_pcg | W | W | W* | W* | Ghidra: void sig, use(k) result dropped; swiftdc: in-image callee arguments now all `?` (`sink(?, ?, …)`, `use(?, …)`, `fuse(?, …)`); no return |
| aligned64 | f2_pcg | C | C | C | P | binary returns garbage (UB fold); swiftdc: swiftdc: stack-guard compare as raw `x9 != x8`; sink arguments now `sink(?, ?, …)` |
| big_args | f2_pcg | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(?, ?, …), use(?, …) |
| fpsaved | f2_pcg | D | C | D | P | Ghidra result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?, …) |
| big_fp | f2_pcg | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (was bare `return`); sink(?, ?, …) |
| sj | f2_pcg | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw; sink arguments now `sink(?, ?, …)` |
| two_args | f2_pcg | C | C | D | P | swiftdc: trace_pc_guard(…) now elided (was extra arg1); `use(?, …)`, x0 comment right (r0 + arg1) |
| konst | f2_pcg | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8`; sink arguments now `sink(?, ?, …)` |
| sink | f2_pat | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_pat | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_pat | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_pat | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_pat | C | C | D | P | binary returns -172 (0xAA pattern * 2); swiftdc: now `return // x0 = -172`, right (was bare return); result not claimed; stack-guard compare raw |
| vla | f2_pat | C | W | D | P | Ghidra: memset guard on chkstk 'return' (truth n != 0); swiftdc: now `return // x0 = ?` (was bare `return`); memset(buffer0, …) under raw x0 guard |
| alloca_after | f2_pat | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_pat | C | C | D | P | binary returns k + 0xAAAA… pattern; swiftdc: now `return // x0 = (arg0 + 0xaaaaaaaaaaaaaaaa)`, right (was bare return); result not claimed; stack-guard compare raw |
| big_args | f2_pat | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_pat | D | W | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_pat | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_pat | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_pat | C | W | D | C | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_pat | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_O0 | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_O0 | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_O0 | D | W | D | P | Ghidra folds volatile reload; swiftdc: now `mem64[&g_sink] = x9`, `return // d0 = ?` (was a bare `return`): the stored value a raw register, the result not claimed |
| big_frame | f2_O0 | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_O0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| vla | f2_O0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| alloca_after | f2_O0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| aligned64 | f2_O0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| big_args | f2_O0 | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_O0 | D | C | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_O0 | D | W | D | P | swiftdc: now `return // d0 = ?` (was bare `return`); stack-guard compare raw |
| sj | f2_O0 | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_O0 | C | C | D | C | swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_O0 | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x8 != 0` |
| sink | f2_pat0 | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_pat0 | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_pat0 | D | W | D | P | Ghidra folds volatile reload; swiftdc: now `mem64[&g_sink] = x9`, `return // d0 = ?` (was a bare `return`): the stored value a raw register, the result not claimed |
| big_frame | f2_pat0 | W | W | D | P | binary returns n; Ghidra: void sig, n = chkstk 'return'; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), stack-guard compare raw |
| mid_frame | f2_pat0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| vla | f2_pat0 | C | P | D | P | swiftdc: now `return // x0 = ?` (was bare `return`), sink(buffer0, arg0) (was sink(?, ?)); pattern fill as do-while over raw x9 |
| alloca_after | f2_pat0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); stack-guard compare raw |
| aligned64 | f2_pat0 | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); sink(?, ?) |
| big_args | f2_pat0 | C | W | D | P | Ghidra: a and b taken from chkstk's 'return' pair; swiftdc: now `return // x0 = ?` (was bare `return`); sink(buf, ?), use(?) |
| fpsaved | f2_pat0 | D | C | D | P | Ghidra: _fuse() with no argument or result undefined1[16]; swiftdc: now `return // d0 = ?` (was no return); fuse(?) |
| big_fp | f2_pat0 | D | W | D | P | swiftdc: now `return // d0 = ?` (was bare `return`); stack-guard compare raw |
| sj | f2_pat0 | C | C | D | C | swiftdc: now `let r0 = setjmp(&jb)` with the buffer named, `sink(0, arg0)`, `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`: all right; the result is not claimed |
| two_args | f2_pat0 | C | C | D | C | swiftdc: now `let r0 = use(arg0)`, `return // x0 = (r0 + arg1)`, right (was no return); result not claimed |
| konst | f2_pat0 | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x8 != 0` |
| sink | f2_tsan | C | C | C | P | swiftdc: tsan hooks now elided (were func_entry(?, arg1), func_exit(r0)); g_sink raw |
| use | f2_tsan | C | C | D | P | swiftdc: tsan hooks now elided (func_exit was fed read8); return ? |
| fuse | f2_tsan | D | C | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_tsan | W | W | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| mid_frame | f2_tsan | C | C | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| vla | f2_tsan | C | P | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| alloca_after | f2_tsan | C | C | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| aligned64 | f2_tsan | C | C | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| big_args | f2_tsan | C | W | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // x0 = ?` (was bare `return`); in-image call arguments `?` |
| fpsaved | f2_tsan | D | C | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // d0 = ?` (was bare `return`); in-image call arguments `?` |
| big_fp | f2_tsan | D | W | D | P | swiftdc: tsan hooks now elided (func_exit was fed a value); `return // d0 = ?` (was bare `return`); in-image call arguments `?` |
| sj | f2_tsan | C | C | D | P | swiftdc: sink no longer bound as a value, func_exit(…) elided; x0 comment right ((r0 == 0) ? arg0 + 1 : -1) |
| two_args | f2_tsan | C | C | D | P | swiftdc: func_entry/func_exit now elided; `use(?, …)`, x0 comment right (r0 + arg1) |
| konst | f2_tsan | C | C | D | P | swiftdc: func_exit(…) elided, sink no longer fed to it; x0 comment right (42); stack-guard compare raw |
| sink | f2_ubsan | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| use | f2_ubsan | C | W | D | P | Ghidra folds volatile reload; swiftdc: raw `x1 overflow -3`, return ? |
| fuse | f2_ubsan | D | W | D | P | Ghidra as before; swiftdc: now `mem64[&g_sink] = ?` (was `= d0`, where the binary stores fcvtzs(d0)): the stored value is declined; `return // d0 = ?` |
| big_frame | f2_ubsan | W | W | D | P | Ghidra: void sig, return in ___stack_chk_fail; swiftdc: ubsan arguments now elided, `return // x0 = ?` (was bare `return`) |
| mid_frame | f2_ubsan | W | W | D | P | Ghidra: void, return moved into ___stack_chk_fail(lVar1); swiftdc: now `return // x0 = ?` (was bare `return`) |
| vla | f2_ubsan | C | W | D | P | Ghidra: OUTLINED_FUNCTION_0() with no arguments; swiftdc: now `OUTLINED_FUNCTION_0(…)` (was `()`, W): its inputs are elided, not denied; the ubsan checks and their order are right; raw x19 and stack-guard compare, `return // x0 = ?` |
| alloca_after | f2_ubsan | W | W | W* | W* | Ghidra: void sig (returns use(k)), size = chkstk 'return'; swiftdc: no return |
| aligned64 | f2_ubsan | C | C | D | P | binary returns -1 (UB fold); swiftdc: now `return // x0 = -1`, right (was bare return, read as returning nothing); result not claimed, so interface C -> D; stack-guard compare raw |
| big_args | f2_ubsan | W | W | D | P | Ghidra: void sig, a/b from chkstk; swiftdc: the call `use(?, …)` (bl _use at 0x9ec) is shown again (was missing, W); sink(buf, ?), add_overflow(…) elided, overflow tests `?`, `return // x0 = ?` |
| fpsaved | f2_ubsan | D | W | D | P | Ghidra: _fuse() with no argument, result undefined1[16]; swiftdc: now `return // d0 = ?`; fuse(?, …) |
| big_fp | f2_ubsan | D | W | D | P | Ghidra: a taken from chkstk 'return', param undefined1[16]; swiftdc: now `return // d0 = ?` (852d82be; was `return // x0 = <buf>`, the argument sink left in x0): the result register is right, its value unresolved; stack-guard compare raw |
| sj | f2_ubsan | C | C | D | P | swiftdc: now `return // x0 = ?` (was bare `return`); setjmp(0x…) raw |
| two_args | f2_ubsan | C | W | D | P | Ghidra: _use() with no argument; swiftdc: `return // x0 = (r0 + arg1)`, right; now `use(?, …)`, overflow guard still `if (?)` |
| konst | f2_ubsan | C | C | D | P | swiftdc: now `return // x0 = 42`, right (was bare return); result not claimed; stack-guard compare raw `x9 != x8` |
| sink | f2_asan | C | C | C | P | swiftdc: report_store8(…) now elided (was extra arg1); g_sink raw |
| use | f2_asan | C | W | D | P | Ghidra folds the volatile g_sink reload (returns x+3 / (double)(long)x); swiftdc: now `mem64[&g_sink] = arg0`, `return // x0 = ?` (was a bare `return`): the result is written and not claimed, its value unresolved |
| fuse | f2_asan | D | W | D | P | Ghidra folds volatile reload; swiftdc: now `mem64[&g_sink] = x9`, `return // d0 = ?` (was a bare `return`): the stored value a raw register, the result not claimed |
| big_frame | f2_asan | C | C | W* | W* | no chkstk under asan; swiftdc: now `sink(?, ?, …)` (was sink(buf, arg0)), no return |
| mid_frame | f2_asan | C | C | W* | W* | binary returns 0 (UB fold); swiftdc: no return value |
| vla | f2_asan | C | W | W* | W* | swiftdc: asan hooks now elided (report_load8 was missing its address); still a bare `return` |
| alloca_after | f2_asan | C | C | W* | W* | swiftdc: no return value |
| aligned64 | f2_asan | C | C | W* | W* | swiftdc: the fabricated `if (error == nil)` is now `if (x21 == 0)` (the fake-stack pointer, true); still a bare `return` |
| big_args | f2_asan | C | C | W* | W* | swiftdc: set_shadow_f8(…) now elided (was extra arg2); still a bare `return` |
| fpsaved | f2_asan | D | W | D | P | Ghidra: _fuse() with no argument, result undefined1[16]; swiftdc: now `return // d0 = ?`; fuse(?, …) |
| big_fp | f2_asan | D | C | W* | W* | Ghidra result undefined1[16]; swiftdc: no return |
| sj | f2_asan | C | C | D | P | swiftdc: now `return // x0 = ((r0 == 0) ? (arg0 + 1) : -1)`, right (was bare return); result not claimed, &jb raw `setjmp(0x…)` |
| two_args | f2_asan | C | W | D | P | Ghidra: _use() with no argument; swiftdc: now `let r0 = use(?, …)` (was use(arg0, arg1), an extra argument), `return // x0 = (r0 + arg1)`, right; result not claimed, a declined |
| konst | f2_asan | C | C | W* | W* | swiftdc: return 42 missing |
| big3 | callers_O2 | C | W | D | P | Ghidra: a and b taken from chkstk 'return'/extraout_w1; swiftdc: now `return // x0 = ?` (was no return), `mem64[&g] = <buf>`; the index a raw x8 and the stored byte `?` |
| small1 | callers_O2 | C | C | D | P | swiftdc: now `return // x0 = ?` (was no return); the stores are named (buf[a & 15] = 1, `mem64[&g] = buf`), the result value unresolved |
| bigf | callers_O2 | D | W | D | P | Ghidra: a taken from chkstk 'return' (a*b+1 shown as chk*b+1); swiftdc: now `mem64[&g] = <buf>`, `return // d0 = ?` (was no return): the result not claimed, `buf[3] = 1` not shown as a named store |
| caller_big | callers_O2 | C | C | D | P | swiftdc: now `let r0 = big3(…)` (arguments elided; was `big3(?, ?, 5)`), `return // x0 = (r0 + 1)`, right; result not claimed |
| caller_small | callers_O2 | W | W | D | P | Ghidra: (void) sig, _small1() with no arg; swiftdc: now `let r0 = small1(?)`, `return // x0 = (r0 + 1)`, right (was no return); p still `?` |
| caller_f | callers_O2 | D | P | D | P | Ghidra: double param as undefined8, 2.0 as 0x4000000000000000; swiftdc: now `return // d0 = ?` (was no return); bigf(…) |
| sink | cond | C | C | C | C | swiftdc: the global is now named, `mem64[&g] = (arg1 ^ arg0)` (`&g_sink` in f2): nothing unresolved |
| cbig | cond | C | W | C | C | Ghidra: sink's n = chkstk 'return'; swiftdc: now `if (arg0 != 0) { sink(local_11190, arg0) } return`, exact (the condition was raw x0) |
| csmall | cond | C | C | C | C | swiftdc: now `if (arg0 != 0) { sink(local_20, arg0) } return`, exact (the condition was raw x0) |
| vla_cond | cond | W | W | D | P | Ghidra: misses param m, extraout_x1 guard, _sink() no args; swiftdc: raw x1 guard, sink(buffer0, ?); ends in `return // x0 = buffer0` again (was a bare `return`): true on both paths, since sink leaves x0, and no result claim for this void function |
| consume | sf_O | C | P | C | P | Ghidra: beginAccess(0x8000) raw; swiftdc: mem64[0x8000] = x8 |
| tempAlloc | sf_O | C | P | C | P | Ghidra: extraout_x8, _DAT_ constants; swiftdc: raw regs, return ? |
| tempAlloc closure (spec) | sf_O | C | P | D | P | swiftdc header is the generic closure type; consume(?, ?), return ? |
| tempFixed | sf_O | C | C | C | P | swiftdc: raw x0 store base, return ? |
| bigTuple | sf_O | C | W | C | P | Ghidra: _allocateBufferUninitialized(a, …) (truth: capacity 4); swiftdc: consume(?, arg0) |
| fpKeep | sf_O | C | C | C | P | swiftdc omits the `x = 0` store to the escaping local; swiftdc: the `x = 0` store is now shown (`mem64[local_30] = 0`); the stack-guard test is on raw registers |
| consume | sf_Onone | C | W | C | P | Ghidra writes *param_1 (addressor result lost); swiftdc: mem64[x9] = x8 |
| tempAlloc | sf_Onone | C | W | C | P | Ghidra: swift_slowAlloc(size-0x401, size, -1) 3 bogus args, slowDealloc 2 args; swiftdc raw |
| tempAlloc closure #1 | sf_Onone | C | C | C | P | swiftdc: consume(?, ?), return ? |
| tempFixed | sf_Onone | C | W | C | P | Ghidra: swift_slowDealloc(p, -1) drops third arg; swiftdc return ? |
| tempFixed closure #1 | sf_Onone | C | C | C | P | swiftdc: initialize(repeating:)(?), return ? |
| bigTuple | sf_Onone | C | W | C | P | Ghidra: *(MACH_HEADER+1) = b and calls a stack buffer as code; swiftdc: Array.init(?, ?) |
| bigTuple closure #1 | sf_Onone | C | C | C | P | swiftdc: consume(r0, ?), return ? |
| fpKeep | sf_Onone | C | C | C | P | swiftdc omits the `x = 0` store to the escaping local; swiftdc: the `x = 0` store is now shown (`mem64[local_30] = 0`); the stack-guard test is on raw registers |
| consume | sf_Osize | C | P | C | P | both: blackHole as raw 0x8000 |
| tempAlloc | sf_Osize | C | W | C | P | Ghidra: stack-check condition built from a stale loop compare; swiftdc `if (cond !=)`, return ? |
| tempAlloc closure (spec) | sf_Osize | C | C | D | P | swiftdc header is the generic closure type; consume(?, ?), return ? |
| tempFixed | sf_Osize | C | C | C | P | swiftdc: return ? |
| bigTuple | sf_Osize | C | W | C | W | Ghidra: _allocateBufferUninitialized(a, …); swiftdc: return a+b missing (tail OUTLINED_FUNCTION_1) |
| fpKeep | sf_Osize | C | P | C | P | Ghidra: `if ((bool)in_ZR)`; swiftdc omits the `x = 0` store; swiftdc: the `x = 0` store is now shown (`mem64[local_30] = 0`); the stack-guard test is on raw registers |
| consume | sf_asan | C | C | C | P | swiftdc: __asan_stack_malloc_1(…) now elided (was extra arg1); blackHole raw |
| tempAlloc | sf_asan | C | W | C | P | Ghidra drops asan args (alloca_poison(p), report_store8()); swiftdc: asan arguments now elided (handle_no_return had extra args); return ? |
| tempAlloc closure (spec) | sf_asan | C | W | D | P | Ghidra: report_* calls without the address; swiftdc: report_* now elided, machine_return() claims nothing; generic header |
| tempFixed | sf_asan | C | W | C | P | Ghidra: __asan_report_store16() without the address; swiftdc: now elided; return ? |
| bigTuple | sf_asan | C | W | C | P | Ghidra: _allocateBufferUninitialized(a, …); swiftdc return ? |
| fpKeep | sf_asan | C | C | C | P | swiftdc: consume(?, 1), return ? |
| consume | sf_cov | C | C | C | P | swiftdc: trace_pc_guard(…) now elided (was extra arg1); blackHole raw |
| tempAlloc | sf_cov | C | W | C | P | Ghidra: alloca_poison(p), report_store8() missing args; swiftdc: `if (error == nil)` is now `if (x21 == 0)` (n == 0, true); hooks elided; return ? |
| tempAlloc closure (spec) | sf_cov | C | W | D | P | Ghidra: report_* calls without the address; swiftdc: now elided; generic header |
| tempFixed | sf_cov | C | W | C | P | Ghidra: __asan_report_store16() without the address; swiftdc: now elided; return ? |
| bigTuple | sf_cov | C | W | C | P | Ghidra: _allocateBufferUninitialized(a, …); swiftdc: trace_pc_guard(…) now elided (was extra arg1); return ? |
| fpKeep | sf_cov | C | C | C | P | swiftdc: consume(?, 1) |
| consume | sf_prof | C | P | C | P | both: blackHole/its access as raw address |
| tempAlloc | sf_prof | C | W | C | P | Ghidra: n replaced by chkstk 'return' (uVar3) for the loop and consume; swiftdc return ? |
| tempAlloc closure (spec) | sf_prof | C | C | D | P | swiftdc header is the generic closure type; consume(?, ?) |
| tempFixed | sf_prof | C | C | C | P | swiftdc: return ? |
| bigTuple | sf_prof | C | W | C | P | Ghidra: _allocateBufferUninitialized(a, …); swiftdc consume(?, arg0) |
| fpKeep | sf_prof | C | C | C | P | swiftdc omits the `x = 0` store to the escaping local; swiftdc: the `x = 0` store is now shown (`mem64[local_30] = 0`); the stack-guard test is on raw registers |
| consume | sf_tsan | C | C | C | P | swiftdc: __tsan_func_entry(…) now elided (was extra arg1); blackHole raw |
| tempAlloc | sf_tsan | C | C | C | P | swiftdc: `__stack_chk_fail()` no longer feeds `_Unwind_Resume`; the landing pad is its own block, `_Unwind_Resume(?)`. tsan arguments elided, loop registers raw, `return ?` |
| tempAlloc closure (spec) | sf_tsan | C | C | D | P | swiftdc: __tsan_write8(…) now elided (was missing its address) |
| tempFixed | sf_tsan | C | C | C | P | swiftdc: return ? |
| bigTuple | sf_tsan | C | W | C | P | Ghidra: _allocateBufferUninitialized(a, …); swiftdc: tsan hooks now elided; `return (arg1 + arg0)` right; consume(?, arg0); `_consumeAndCreateNew(?)` now shows its one argument (x0, the buffer) as unresolved (was `()`) |
| fpKeep | sf_tsan | C | C | C | P | swiftdc omits the `x = 0` store to the escaping local; swiftdc: the `x = 0` store is now shown (`mem64[local_30] = 0`); the stack-guard test is on raw registers |

## Totals (349 function-builds)

Order: CORRECT / PARTIAL / WRONG / DECLINED. Ghidra's rows are copied from the 2026-11-13 table.

| tool | axis | totals |
|---|---|---|
| Ghidra | interface | C 253 / P 0 / W 41 / D 55 |
| Ghidra | body | C 177 / P 18 / W 154 / D 0 |
| swiftdc | interface | C 69 / P 0 / W 50 / D 230 |
| swiftdc | body | C 12 / P 260 / W 77 / D 0 |

Previous swiftdc totals (2026-12-03): interface C 75 / P 0 / W 50 / D 224, body C 12 / P 258 / W 79 / D 0. 8 rows changed score. Before that (2026-11-30): interface C 59 / P 0 / W 166 / D 124, body C 12 / P 122 / W 215 / D 0. 156 rows changed score. Before that (2026-11-13b): interface C 82 / P 0 / W 173 / D 94, body C 12 / P 121 / W 216 / D 0. Before that (2026-11-13): interface C 83 / P 0 / W 257 / D 9, body C 2 / P 66 / W 281 / D 0.

All 50 swiftdc interface WRONGs and 41 body WRONGs are `W*` (the bare-`return` defect alone). Read as declines instead:

| tool | axis | alternative totals |
|---|---|---|
| swiftdc | interface | C 69 / P 0 / W 0 / D 280 |
| swiftdc | body | C 12 / P 301 / W 36 / D 0 |

### Body totals by fixture

| fixture | rows | Ghidra body C/P/W/D | swiftdc body C/P/W(of which W*)/D |
|---|---|---|---|
| frames.c | 99 | 66/8/25/0 | 0/84/15(5)/0 |
| frames2.c | 196 | 87/3/106/0 | 12/132/52(33)/0 |
| callers.c | 6 | 2/1/3/0 | 0/3/3(3)/0 |
| cond.c | 4 | 2/0/2/0 | 0/4/0(0)/0 |
| sframes.swift | 44 | 20/6/18/0 | 0/37/7(0)/0 |

## Where Ghidra beats swiftdc

1. **Return values of C functions (mid_frame, frames_O2).** Truth: `ldrsb x8, [sp, #0x3]`, `lsl x0, x8, #1`, `ret`, so it returns buf[3] * 2.
   Ghidra: `_sink(auStack_13b0,7); … return (long)local_13ad << 1;`
   swiftdc: `sink(…)` then `if (x10 != x9) { __stack_chk_fail() } else { return // x0 = ? }` (a bare `return` until 2026-12-03). It no longer reads as void, but the value is still declined. 41 body rows still end in a bare `return` (`W*`), mostly asan builds and `alloca_after`.
   swiftdc now ends a function with `return // x0 = <value>` when it can trace x0 (konst shows `x0 = 42`, two_args `x0 = (r0 + arg1)`), which cleared `W*` from 84 interface cells and 66 body cells at the 2026-11-13b re-score. A value loaded from the frame or a global still prints a bare `return` with no `?`, and a result in d0 prints either that or an `x0` comment that is not the result.
2. **Call arguments to an in-image double callee (caller_f, callers_O2).** Truth: `fmov d1, #2.0; bl _bigf`, so the call is bigf(x, 2.0).
   Ghidra: `dVar1 = (double)_bigf(param_1,0x4000000000000000);` (right values, but 2.0 is shown as raw bits).
   swiftdc: `bigf(…)` then `return // d0 = ?` (it was `bigf()` before 2026-11-30, with no return before 2026-12-03). Nothing is wrong now, but the arguments, the `+ 1.0` and the result are all declined.
3. **Sanitizer calls with fabricated arguments (sink, f2_tsan).** Truth: `mov x0, x30; bl __tsan_func_entry; … bl __tsan_write8; str; bl __tsan_func_exit`. func_exit takes no arguments.
   Ghidra: `___tsan_func_entry(); ___tsan_write8(&_g_sink); _g_sink = param_2 ^ param_1; ___tsan_func_exit();`
   swiftdc: `__tsan_func_entry(?, arg1)`, `let r0 = __tsan_write8(0x80c0)`, `__tsan_func_exit(r0)`.
   swiftdc treated the void runtime hooks as taking leftover argument registers and producing values, which made every swiftdc tsan body WRONG, and the asan, cov and pcg hooks the same (`trace_pc_guard(0x8000, arg1)`, `report_store8(0x8148, arg1)`). Fixed at c7903f8: every hook now prints `(…)`, so `sink` at f2_tsan reads `__tsan_func_entry(…)`, `__tsan_write8(…)`, the store, `__tsan_func_exit(…)` (PARTIAL: g_sink raw). Ghidra still names the write8 address; swiftdc no longer claims anything false.

## Where swiftdc beats Ghidra

1. **Arguments that survive `___chkstk_darwin` (cbig, cond).** Truth: `cbz x0`, then chkstk (preserves x0), then `mov x1, x0; mov x0, sp; bl _sink`, so the call is sink(buf, n).
   Ghidra: `uVar1 = (*(code *)PTR____chkstk_darwin_00004000)(); _sink(auStack_11190,uVar1);`
   swiftdc: `if (x0 != 0) { sink(local_11190, arg0) }`.
   Ghidra models chkstk as an ordinary call that clobbers x0/x1 and returns a value. In every large-frame function at every optimisation level, it turns the preserved argument into "chkstk's result". That is the cause of most of Ghidra's 154 body WRONGs (big_frame, big_args, big_fp, alloca_after, big3, bigf, cbig, prof `tempAlloc`). It also drops parameters from the prototype (`long _big_frame(void)`, `void _vla_cond(long)` with `m` missing). swiftdc keeps `arg0`, or declines with `?`.
2. **Global identity at -Onone (consume, sf_Onone).** Truth: `bl blackHole.unsafeMutableAddressor; mov x8, x0; …; ldr x8, [x9]; adds; str x8, [x9]`, so blackHole += p + n.
   Ghidra: `blackHole::unsafeMutableAddressor(); … _swift_beginAccess(UVar1.unknown,…); *(undefined **)UVar1.unknown = local_60.unknown + *(long *)UVar1.unknown + param_2;` with `UVar1 = param_1`. This writes through the pointer argument instead of the global.
   swiftdc: `SF.blackHole.unsafeMutableAddressor()` then `mem64[x9] = x8` (raw registers, but nothing claimed that is false).
3. **Runtime call arguments (bigTuple, all -O/-Osize/sanitizer Swift builds).** Truth: `mov w0, #0x4; bl Array._allocateBufferUninitialized(minimumCapacity:)`.
   Ghidra: `Swift::Array<undefined>::_allocateBufferUninitialized(param_1, PTR___type_metadata_for_Swift_Int…)`. The capacity is shown as the caller's `a`.
   swiftdc: `static Swift.Array._allocateBufferUninitialized(minimumCapacity:)(4)`.
   At -Onone, Ghidra's `bigTuple` is worse still: `*(MACH_HEADER+1) = param_2` and `(*pcVar4)(auStack_70,0)` (calling a stack buffer). It also shows `swift_slowAlloc(size-0x401, size, -1)` in `tempAlloc`.
