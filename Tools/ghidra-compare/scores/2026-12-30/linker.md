# Linker area: Ghidra 12.2 vs swiftdc (`disasm --structured`)

**Re-score 2026-11-13b (swiftdc columns only).** Ghidra's columns and renders are unchanged and copied from the 2026-11-13 table. swiftdc was re-scored for the 26 function-builds whose render text changed: real_add, leaf_noframe, cond_tail and fallthrough_b (four shapes builds each), calls_local (three), shared_b, hot, use_a/use_b/use_c, f3/f4 and fso exploded. Seven rows (15 function-builds) changed score. Previous swiftdc totals: interface 22/0/7/71 and body 9/41/12/38 (C/P/W/D), 1 MISSING. spec's `sub_bc8` also changed (`return // x0 = 0`) but is a compiler helper outside the scored set.

**Re-score 2026-11-30:** swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 16 rows (33 function-builds) were examined: outer, inner, calls_inner and fallthrough_a (four shapes builds each), local_helper (three), shared_a, adr_tail, tail_noreturn_cmp, one_arg, reg_call_stale and reg_tail_unknown (regcall and alias), hot, the folded twin, different_c, sink and applyTwice. Four rows (6 function-builds) changed score, all on the body axis. Three rows (5 function-builds) went up from WRONG to PARTIAL: reg_call_stale no longer passes the stale x1 (`one_arg(3)`), and reg_tail_unknown and adr_tail now show one declined argument (`one_arg(?)`, `shared_b(?)`) where they claimed none. One went down from CORRECT to PARTIAL: hot's cold call is now `hot.cold.1(?, …)` where it was `hot.cold.1(arg0)`, which was right. The other twelve rows keep their scores: the declined leaves only changed their comment text, calls_inner now names its argument (`inner(arg0)`) but still shows no result, and tail_noreturn_cmp still drops its branch. Previous swiftdc totals: interface 22/0/5/73 and body 24/41/10/25 (C/P/W/D), 1 MISSING. `Mg2.K.init()` and `Spec.Box.init()` also changed (now `self.v = 0` … `return self`) but were not rows in the earlier tables and are still not scored here.

**Re-score 2026-12-03:** swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 4 rows (4 function-builds) were examined: sumUp (merge2), call_mid (shapes2), calls_local (shapes_nofs_x) and the generic sumAll (spec). One changed score, upward: sumUp's body went from DECLINED to PARTIAL, because its two loops now show what each kept register becomes on a lap, and every update matches the binary; it still ends `return ?`. call_mid and calls_local gained `return // x0 = ?` after their call, which claims nothing new, and stay PARTIAL. sumAll now names the stack buffers in its two value-witness calls (`initializeWithTake(buffer1, buffer0)`, `destroy(buffer1)`), which agrees with `mov x0,x25; mov x1,x24; blr x27` and `mov x0,x25; blr x8`, and stays PARTIAL. The other changed renders are outside the scored set: the `Tf`/`Tg5` specializations (FSO deadFirst now `return ((arg1 + (arg1 << 2)) + arg2)`, the applyTwice clones gained an argument-numbering comment, the Int and Double sumAll clones gained lap updates), `K`/`Box` `__allocating_init` and deinit, `___swift_memcpy24_8` and OUTLINED_FUNCTION_0. Previous swiftdc body totals: 23/47/5/25 (C/P/W/D), 1 MISSING.

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 1 row (1 function-build) was examined: the generic applyTwice in spec. 0 rows changed score, 0 up and 0 down, and the totals stand. Its first indirect call now lists `recovered_args: [arg1, …]` where it listed `[arg1, ?, arg1, …]`: the one argument shown is right (`mov x0, x2` before `blr x19`), and the leftover copy of x in x2, which the `(Int) -> Int` callee does not take, is no longer printed as a third argument. Both callees and the result are still `?`, so the body stays PARTIAL. Two changed renders are outside the scored set: the `Tg5` Int clone of sumAll now ends `return x0` after its loop, where it ended `return ?` (x0 is the running sum, `adds x0, x0, x10`), and merge2's `___swift_instantiateConcreteTypeFromMangledNameV2` stores `?` to its cache where it stored `x0`.

**Re-score 2026-12-12: swiftdc columns re-scored at revision 852d82be for the functions whose render changed; Ghidra columns are copied unchanged.** 4 rows (9 function-builds) changed score, all body DECLINED to CORRECT: `inner` (four builds), `local_helper` (three), `different_c` and `sink` now end in `return // x0 = <value>`, each value checked against the disassembly. The interface stays DECLINED: the result is commented, not claimed.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 3 rows were examined: k1, k2 and k3 at merge2. None changed score: their thunks are unchanged, and the merged body only gained a true `swift_release(r0)` (0xab0).

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 2 rows were rewritten and 5 function-builds changed score (interface/body), none down: cond_tail (W/W to D/P); tail_noreturn_cmp (W/W to D/W). SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 11 rows were rewritten and 3 function-builds changed score (interface/body): k1 (C/P to C/C); k2 (C/P to C/C); k3 (C/P to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 15 functions changed text; 13 of them are scored function-builds in 7 rows, and 2 are outside the scored set (the Int clone of sumAll and the addTwice clone of applyTwice in spec, which gained `// traps on overflow` lines; each was checked and is right). 1 row (1 function-build) changed score, upward, and none went down: tail_noreturn_cmp at shapes2 goes from body WRONG to PARTIAL. Its dropped branch is back, `if (arg0 > 10) { shared_b(…); return // x0 = ? }` before `shared_a(?, …)`, which agrees with `cmp x0, #0xa; b.gt _shared_b; b _shared_a`; the arguments and results are declined. The other 6 rows keep their scores. got_caller and calls_inner (four shapes builds each), adr_call (shapes2), and reg_call_stale and direct_call_stale at regcall now end `return // x0 = ?` after their call, which declines the result where nothing was shown and stays DECLINED/PARTIAL; the alias renders of the last two did not change. The generic sumAll in spec now shows `self: ?` on its two `Array.subscript.getter` calls, `// carried between passes, updates not shown: x26` and `// traps on overflow: (x26 + 1)`, each right against the listing, and stays PARTIAL.

Inputs: abi2/linker (14 dylibs). The variants were identified from `nm -m`, `dyld_info -function_starts` and objdump:

- `shapes_x`: shapes.s with the local `_local_helper` symbol stripped. LC_FUNCTION_STARTS still marks 0x36c.
- `shapes_nofs`: no LC_FUNCTION_STARTS, with all symbols.
- `shapes_nofs_x`: no LC_FUNCTION_STARTS, and `_local_helper` is stripped. Only the `bl` from calls_local marks 0x364.
- `alias`: regcall.s plus a second symbol `_alias_one` at `_one_arg`'s address.
- `icf`: twin_a and twin_b are folded to one body at 0x2d0, with both symbols kept. `merge` was not merged by the compiler (three distinct bodies). `merge2` was merged into one `Tm` body with three thunks.

## Rubric as applied (same for both tools)

- **Interface.** Ghidra is judged on its decompiled prototype. swiftdc is judged on its demangled Swift signature where one exists. For C and assembly code, swiftdc prints no prototype, so its interface is the `argN` it uses plus its `return` lines. If it neither shows a result nor misuses a parameter, the interface is DECLINED.
- **Bare `return` (primary rule).** A bare `return` in a value-returning function claims no result, so it counts as WRONG. Ghidra's `void` prototype on a value-returning function is treated the same way. Secondary counts below re-score swiftdc's bare `return` as a decline.
- **`return // x0 = <value>` (2026-11-13b addendum).** swiftdc now ends a signatureless function with a comment stating x0 at the return. That is no result claim, so the interface result is DECLINED. The commented value is the shown result: right value and everything else right is CORRECT, a wrong value is WRONG, `?` pieces are PARTIAL. A value-returning path that still ends in a bare `return` (cond_tail's tail call) stays WRONG on both axes. The C and assembly sources declare no types, and swiftdc marks every unsigned compare `ᵁ`, so a plain `>=` on `argN` is read as signed.
- **Calls.** A call shown with fewer arguments than it passes (`f()`) or with extra arguments (`one_arg(3,7)`, `in_x2`) is WRONG. `?`, `…`, a raw register, or an unresolved indirect call is PARTIAL.
- **Missing returned value.** A swiftdc body with no `return` line at all, where the function returns a computed value, counts as PARTIAL (unshown, not claimed void). A body that shows nothing ("no non-runtime calls", or only `return ?`) is DECLINED.
- **Scope.** Compiler-generated helpers are not scored: Swift accessors, value witnesses, `Tm` bodies, `Tg5`/`Tf` specializations and OUTLINED_FUNCTION_0. hot.cold.1 is scored because it holds user code. A function in four builds counts four times. The total is 101 function-builds.
- **MISSING** means the function is absent from that tool's output. It is excluded from the C/P/W/D totals and counted separately.

## Scores

| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| real_add | shapes, shapes_x, shapes_nofs, shapes_nofs_x | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = (arg0 + arg1)`, exact (`add x0,x0,x1`); result not claimed (was a leaf comment) |
| tail_caller | shapes, shapes_x, shapes_nofs, shapes_nofs_x | WRONG | WRONG | DECLINED | PARTIAL | G: `void` + `_real_add(x<<1,7); return;` drops the tail-call result. S: `real_add((arg0 << 1), 7)`, result not shown; the tail call now ends `return // x0 = ?` |
| outer | shapes, shapes_x, shapes_nofs, shapes_nofs_x | CORRECT | CORRECT | DECLINED | DECLINED | G: x+3 (falls into inner) right. S: declines, notes "continues into" inner |
| inner | shapes, shapes_x, shapes_nofs, shapes_nofs_x | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = (arg0 + 2)`, right; the result is not claimed |
| got_caller | shapes, shapes_x, shapes_nofs, shapes_nofs_x | WRONG | WRONG | DECLINED | PARTIAL | G: `void _got_caller(void)`, `(*PTR__puts)()` drops the x0 argument. S: `puts(?)`, now followed by `return // x0 = ?` (x0 is what `puts` left): result declined |
| got_tail | shapes, shapes_x, shapes_nofs, shapes_nofs_x | MISSING | MISSING | DECLINED | PARTIAL | G: function absent from output. S: `puts(?)`; the tail call now ends `return // x0 = ?` |
| leaf_noframe | shapes, shapes_x, shapes_nofs | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = ((arg0 * arg0) + 1)`, exact; result not claimed (was a leaf comment) |
| local_helper | shapes, shapes_x, shapes_nofs | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = (arg0 - 5)`, right; the result is not claimed (named sub_36c when the local symbol is stripped) |
| calls_local | shapes, shapes_x, shapes_nofs | WRONG | WRONG | DECLINED | PARTIAL | G: `long _calls_local(void)`, `_local_helper()` drops the argument. S: now `let r0 = local_helper(?)` then `return // x0 = (r0 + 10)`: +10 right, argument still `?` |
| calls_inner | shapes, shapes_x, shapes_nofs, shapes_nofs_x | WRONG | WRONG | DECLINED | PARTIAL | G: `void _calls_inner(void)`, `_inner()`. S: `inner(arg0)`, argument right (x0 untouched before `bl _inner`), now followed by `return // x0 = ?`: the result (inner's) is declined, no longer absent |
| cond_tail | shapes, shapes_x, shapes_nofs, shapes_nofs_x | WRONG | WRONG | DECLINED | PARTIAL | G: one param, `_real_add()` with no args (truth real_add(0,x1)). S: `if (arg0 == 0) { real_add(arg0, ?); return // x0 = ? } else { return // x0 = 9 }`: the condition is named, arg0 is 0 on that path, x1 and the tail-call result are declined (the exit was a bare `return`) |
| fallthrough_a | shapes, shapes_x, shapes_nofs, shapes_nofs_x | CORRECT | CORRECT | DECLINED | DECLINED | G: x+0x65 right. S declines, notes "continues into" |
| fallthrough_b | shapes, shapes_x, shapes_nofs, shapes_nofs_x | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = (arg0 + 1)`, exact; result not claimed (was a leaf comment) |
| leaf_noframe | shapes_nofs_x | CORRECT | CORRECT | DECLINED | CORRECT | S: `return // x0 = ((arg0 * arg0) + 1)`, exact for leaf_noframe; the span still swallows local_helper, which stays MISSING below (the merge warning now goes to stderr, not the render) |
| local_helper | shapes_nofs_x | CORRECT | CORRECT | MISSING | MISSING | G finds FUN_00000364 from the bl target. S: merged into leaf_noframe |
| calls_local | shapes_nofs_x | WRONG | WRONG | DECLINED | PARTIAL | G: `_calls_local(void)`, `FUN_00000364()`. S: `sub_364(recovered_args: […])` |
| shared_b | shapes2 | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = ((arg0 << 2) + 9)`, exact; result not claimed (was a leaf comment) |
| shared_a | shapes2 | WRONG | WRONG | DECLINED | DECLINED | G: `void _shared_a`, `FUN_0000036c(x-1); return;` drops the result. S declines |
| call_mid | shapes2 | CORRECT | CORRECT | DECLINED | PARTIAL | S: `sub_36c(recovered_args: [5, …])`, result not shown |
| adr_tail | shapes2 | MISSING | MISSING | DECLINED | PARTIAL | G: absent. S: now `shared_b(?)`: one argument, declined (was zero-argument `shared_b()`); truth shared_b(x0), result not shown; the tail call now ends `return // x0 = ?` |
| adr_call | shapes2 | WRONG | WRONG | DECLINED | PARTIAL | G: `void _adr_call(void)` drops the returned shared_b(3). S: `shared_b(3)`, now followed by `return // x0 = ?`: result declined |
| stub_tail | shapes2 | MISSING | MISSING | DECLINED | PARTIAL | G: absent. S: `abs(?)`; the tail call now ends `return // x0 = ?` |
| tail_noreturn_cmp | shapes2 | CORRECT | WRONG | DECLINED | PARTIAL | G: condition right, `_shared_a()` drops x0. S: now `if (arg0 > 10) { shared_b(…); return // x0 = ? }` then `shared_a(?, …)`, `return // x0 = ?`: the branch is back and right (`cmp x0, #0xa; b.gt _shared_b; b _shared_a`), the arguments and both results declined |
| one_arg (=alias_one) | regcall, alias | CORRECT | CORRECT | DECLINED | DECLINED | S declines (alias: named sub_280, now listing both folded symbols as unattributable) |
| reg_call_stale | regcall, alias | WRONG | WRONG | DECLINED | PARTIAL | G shows the stale scratch x1: `void`, `_one_arg(3,7)`. S: `one_arg(3)` (alias: `sub_280(3)`), right; the stale 7 is gone. regcall now ends `return // x0 = ?` (result declined); alias is unchanged and shows no result |
| direct_call_stale | regcall, alias | WRONG | WRONG | DECLINED | PARTIAL | G: `void`, `_one_arg(3,7)`. S: `one_arg(3)` right. regcall now ends `return // x0 = ?` (result declined); alias (`sub_280(3)`) is unchanged and shows no result |
| reg_tail_unknown | regcall, alias | WRONG | WRONG | DECLINED | PARTIAL | G: `void(void)`, `_one_arg()` claims zero args. S: now `one_arg(?)` (alias: `sub_280(?)`): one argument, declined; truth one_arg(x0), result not shown; the tail call now ends `return // x0 = ?` |
| hot | cold | CORRECT | WRONG | DECLINED | PARTIAL | G: `_hot_cold_1()` drops the x argument. S: `if (arg0 >= 1000) { hot.cold.1(?, …); return // x0 = -1 } else { return // x0 = (arg0 + 1) }`: condition and both values right, but the call's argument is now `?` (was `arg0`, which is the truth: x0 untouched before `bl _hot.cold.1`); the tail call now ends `return // x0 = ?` |
| hot.cold.1 | cold | CORRECT | WRONG | DECLINED | PARTIAL | G: first `_report()` has no argument (truth report(x)). S: `report(…)` x3 |
| twin_a=twin_b | icf | CORRECT | CORRECT | DECLINED | DECLINED | one folded body; G names it _twin_b, S names it sub_2d0 and now lists both folded symbols. Neither misattributes |
| different_c | icf | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = ((arg0 + (arg0 << 1)) + 12)`, right (3x + 12); the result is not claimed |
| use_a | icf | WRONG | WRONG | DECLINED | PARTIAL | G: `long _use_a(void)`, `_twin_b()`. S: `let r0 = sub_2d0(?)` then `return // x0 = (r0 + 1)`: +1 now shown and right, argument `?` |
| use_b | icf | WRONG | WRONG | DECLINED | PARTIAL | as use_a; S now shows `return // x0 = (r0 + 2)`, right |
| use_c | icf | WRONG | WRONG | DECLINED | PARTIAL | G: `_different_c()` drops x. S: `let r0 = different_c(?)` then `return // x0 = (r0 + 3)`: +3 now shown and right, argument `?` |
| f1 | outl | WRONG | WRONG | DECLINED | PARTIAL | G: `void _f1(void)`, `_OUTLINED_FUNCTION_0(); _sink();`. S: `sink(OUTLINED_FUNCTION_0(?), ?, ?, ?)`; the tail call now ends `return // x0 = ?` |
| f2 | outl | WRONG | WRONG | DECLINED | PARTIAL | same as f1; the tail call now ends `return // x0 = ?` |
| f3 | outl | WRONG | WRONG | DECLINED | PARTIAL | G: `long _f3(void)`, `_sink()` with no args, +1 right. S: `let r0 = sink(OUTLINED_FUNCTION_0(?), ?, ?, ?)` then `return // x0 = (r0 + 1)`: +1 now shown and right, arguments `?` |
| f4 | outl | WRONG | WRONG | DECLINED | PARTIAL | as f3; S now shows `return // x0 = (r0 + 2)`, right |
| sink | outl | CORRECT | CORRECT | DECLINED | CORRECT | S: now `return // x0 = ((arg0 - arg1) + (arg3 * arg2))`, right; the result is not claimed |
| mA | merge | CORRECT | CORRECT | CORRECT | DECLINED | no merging happened. S: `return ?` |
| mB | merge | CORRECT | CORRECT | CORRECT | DECLINED | S: `return ?` |
| mC | merge | CORRECT | CORRECT | CORRECT | DECLINED | S: `return ?` |
| useM | merge | CORRECT | CORRECT | CORRECT | CORRECT |  |
| sumUp | merge2 | CORRECT | CORRECT | CORRECT | PARTIAL | S: `return 0` for an empty array, and the loops now show their lap updates, all right (vector `q0..q3 = ?; x8 += 64; x11 -= 8`, scalar `x8 = mem64[x10] + x8; x9 -= 1; x10 += 8`, as `ldr x11,[x10],#8; add x8,x11,x8`); registers raw, setup not shown, `return ?` (was empty loop bodies, DECLINED) |
| k1 | merge2 | CORRECT | WRONG | CORRECT | CORRECT | Tm thunk. G: `k1(param_1,param_2)` (Tm body demangles to the same name) and drops the constant 100. S: now `return merged ….k1(arg0, arg1, 100)`, exact |
| k2 | merge2 | CORRECT | WRONG | CORRECT | CORRECT | G: `k1(param_1,param_2)` reads as k2 == k1, constant 200 lost. S: now `return merged ….k1(arg0, arg1, 200)`, exact |
| k3 | merge2 | CORRECT | WRONG | CORRECT | CORRECT | as k2, constant 300: S now `return merged ….k1(arg0, arg1, 300)`, exact |
| deadFirst | fso | CORRECT | WRONG | CORRECT | CORRECT | G: `_deadFirst(param_2,param_3,param_3)` passes a third argument the FSO body does not take. S: `return …deadFirst(arg1, arg2)` |
| callDead | fso | CORRECT | WRONG | CORRECT | CORRECT | G: `_deadFirst(param_1,param_2,in_x2)` adds a garbage third argument |
| exploded | fso | CORRECT | CORRECT | CORRECT | CORRECT | S: now `return (arg0.c + (arg1 * arg0.b))`, exact (`madd x0, x3, x1, x2`); was `return ?` |
| callExploded | fso | CORRECT | WRONG | CORRECT | PARTIAL | G: `return PVar2.a + PVar2.a` (doubles the second call; truth first + second). S: `exploded(?, 9)` + `exploded(?, 11)` |
| constProp | fso | CORRECT | CORRECT | CORRECT | CORRECT |  |
| callConst | fso | CORRECT | CORRECT | CORRECT | CORRECT |  |
| sumAll (generic) | spec | WRONG | WRONG | CORRECT | PARTIAL | G: `void _sumAll(4 params)`, endIndex called on the witness, not the array. S: right structure with `?`, `return ?`; the two element reads are now `Array.subscript.getter(self: ?, 0)` and `(self: ?, ?)` (receiver x22 not proven), the loop is headed `// carried between passes, updates not shown: x26` and the index step reads `// traps on overflow: (x26 + 1)` (right: `adds x26, x26, #0x1; b.vc` back, else `brk`; x26 is the only register the loop changes) |
| useInt | spec | CORRECT | CORRECT | CORRECT | CORRECT |  |
| useDouble | spec | CORRECT | CORRECT | CORRECT | CORRECT |  |
| applyTwice (generic) | spec | WRONG | WRONG | CORRECT | PARTIAL | G: one param, `(*param_1)(); return (*param_1)();` with no arguments. S: two `indirect_call(?, …)`, return chained ?; the first now lists `recovered_args: [arg1, …]` (was `[arg1, ?, arg1, …]`): x0 = x right (`mov x0, x2`), and x2's leftover copy of x is no longer listed |
| tripleTwice | spec | CORRECT | CORRECT | CORRECT | CORRECT |  |
| addTwice | spec | CORRECT | CORRECT | CORRECT | CORRECT |  |
| mergeA | spec | CORRECT | CORRECT | CORRECT | PARTIAL | S: stores right, `return ?` |
| mergeB | spec | CORRECT | CORRECT | CORRECT | PARTIAL | S: stores right, `return ?` |

## Totals (101 function-builds)

| tool / axis | CORRECT | PARTIAL | WRONG | DECLINED | MISSING |
|---|---|---|---|---|---|
| Ghidra interface | 58 | 0 | 37 | 0 | 6 |
| Ghidra body | 49 | 0 | 46 | 0 | 6 |
| swiftdc interface | 22 | 0 | 5 | 73 | 1 |
| swiftdc body | 23 | 48 | 5 | 24 | 1 |
| swiftdc interface, bare `return` as decline | 22 | 0 | 0 | 78 | 1 |
| swiftdc body, bare `return` as decline | 23 | 52 | 1 | 24 | 1 |

Under the shared `ghidra/scores/RUBRIC.md`, a function missing from one tool's output scores DECLINED/DECLINED. With that rule the totals become:
- Ghidra interface 58/0/37/6 and body 49/0/46/6;
- swiftdc interface 22/0/5/74 and body 23/48/5/25 (each C/P/W/D).

Phantom functions (shown, but not real functions):
- Ghidra: 1. `FUN_0000036c` in shapes2 is the interior label `Lshared` inside shared_b, made into a function because call_mid `bl`s to it.
- swiftdc: 0. It names the same interior target `sub_36c` at the call site but renders no function there.

Missing real functions:
- Ghidra: 6. got_tail is absent in all four shapes builds, and adr_tail and stub_tail are absent in shapes2. All six are pure tail-jump functions (`br x16` / `b _abs`).
- swiftdc: 1. local_helper in shapes_nofs_x is merged into leaf_noframe. swiftdc prints a warning that functions may be merged, but the body is still one merged span.

The body WRONGs that survive the secondary rule:
- swiftdc's 1: tail_noreturn_cmp (dropped branch). The four that the secondary rule lifts are cond_tail's bare `return` after its tail call. reg_call_stale, reg_tail_unknown and adr_tail left this list on 2026-11-30.
- Ghidra's 46 are dominated by unprototyped callees rendered with zero arguments, and by tail calls rendered as `void` with the result dropped.

## Where Ghidra beats swiftdc

1. **Leaf arithmetic: swiftdc still declines part of it.** merge `mA`/`mB`/`mC` are still `return ?`, and merge2 `sumUp` shows its loops on raw registers but still ends `return ?`, where Ghidra's bodies are CORRECT. Of the hand-written leaves, outer, inner, local_helper, fallthrough_a, shared_a, one_arg, the folded twin, different_c and outl's sink still render as `// no non-runtime calls`. In this run real_add, leaf_noframe, fallthrough_b and shared_b gained an exact `return // x0 = …`, and fso `exploded` now reads `return (arg0.c + (arg1 * arg0.b))`, which matches `madd x0, x3, x1, x2`.
2. **No function starts plus a stripped local: swiftdc merges two functions.** shapes_nofs_x: Ghidra finds `FUN_00000364` (`return param_1 + -5;`) from the `bl` target. swiftdc now renders `_leaf_noframe { return // x0 = ((arg0 * arg0) + 1) }`, right for leaf_noframe, but the span still covers both bodies and local_helper has no function of its own. Truth: leaf_noframe = x*x+1 ends at `ret` 0x360, and local_helper = x-5 starts at 0x364.
3. **Conditional tail call: swiftdc drops a branch.** shapes2 `tail_noreturn_cmp`: Ghidra gives `if (param_1 < 0xb) { lVar1 = _shared_a(); return lVar1; } return param_1 * 4 + 9;`, which keeps the condition. swiftdc gives `shared_a(?, …)` then `return`, unconditionally. Truth: `cmp x0,#10; b.gt _shared_b; b _shared_a`.

## Where swiftdc beats Ghidra

1. **Merged-function (`Tm`) thunks.** merge2 `k2`: Ghidra gives `_Var1 = k1(param_1,param_2); return _Var1;`. The Tm body demangles to the same name as k1, so k2 reads as "returns k1" and the constant 200 in w2 is lost. swiftdc gives `merged ….k1(arg0, arg1, 200)`. Truth: `mov w2, #200; b k1Tm`.
2. **Stale and garbage registers become wrong values.** fso `callExploded`: Ghidra gives `PVar2.a = exploded(PVar1,9); … PVar2.a = exploded(PVar2,0xb); return PVar2.a + PVar2.a;`, which doubles the second call. swiftdc gives `let r0 = FSO.exploded(?, 9)` then `return (FSO.exploded(?, 11) + r0)`. Truth: exploded(…,9) + exploded(…,11). Ghidra also passes a garbage `in_x2` as a third argument to the FSO-specialized deadFirst in callDead, where swiftdc's `deadFirst(arg0, arg1)` is exact.
3. **Tail calls and unprototyped callees.** shapes `tail_caller`: Ghidra gives `void _tail_caller(long param_1) { _real_add(param_1 << 1,7); return; }`, with the result discarded. swiftdc gives `real_add((arg0 << 1), 7)`. Truth: `b _real_add`, so the function returns real_add(2x, 7). Ghidra also leaves out every pure tail-jump function (got_tail ×4, adr_tail, stub_tail). It renders most calls to unprototyped callees with zero arguments: `_twin_b()`, `_local_helper()`, `_sink()`, `_hot_cold_1()`, `_report()`. swiftdc writes `?` in the same places, now including adr_tail's `shared_b(?)`, reg_tail_unknown's `one_arg(?)` and the cold call in hot, `hot.cold.1(?, …)`.

ICF: neither tool misattributes the folded twin_a/twin_b body. Ghidra names it `_twin_b` at both call sites, which the fixture accepts. swiftdc declines to `sub_2d0`. On the alias pair, Ghidra picks `_alias_one` and swiftdc declines to `sub_280`.
