# objcrt: Ghidra 12.2 vs swiftdc, scored against the binaries

Fixtures: `abi2/objcrt/rt1..rt5.m`. Builds: rt1, rt1c, rt2, rt2c at O0/O2/Os (the `c` builds use classic `objc_msgSend` with selrefs instead of `objc_msgSend$sel` stubs); rt3 at O0/O2; rt4 at O2; rt5 at O0/O2. Truth: source comments plus `otool -tV` (stub-symbolised) disassembly, `__cfstring`/`__ustring`/`__cstring` bytes. 389 function-builds scored.

Re-score 2026-11-13b: swiftdc columns re-scored at revision 5f012f8 under the rubric addendum, for the functions whose render changed; Ghidra columns are copied unchanged. 25 rows changed score, all on the swiftdc body axis and all upward: `-[Kid pool]` (W to C in the four O2/Os builds, W to P in the two O0 builds), `-[Kid news]` (W to C, six builds), the `+[Kid shared]` block (W to P, six builds), `-[L addUni:]` (W to C at O2, W to P at O0), `-[L addEmpty:]` at O2 and `-[S cjk]`, `-[S ete]`, `-[S eq:]` (P to C), `-[S nulStr]` (W to C). `-[L addEmpty:]` at O0 and `-[U weakBlock]` (both builds) changed text only. Previous swiftdc body totals: 177/171/25/16 with synthesized accessors, 153/159/21/16 without.

Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 13 rows were examined and none changed score on either axis, so the totals stand. `-[Kid fl:]` (six builds) now spells the addend `Float(1.0)`, which matches `fmov s1, #1.0; fadd s0, s0, s1`. `-[Kid sum:]` in the three stub builds (rt1-O0/O2/Os) spells the unresolved element receiver `…` where it was `?`; the accumulator and result are still missing, so it stays partial. `-[P initWithN:]` at O0 (rt2, rt2c) now reads `let r0 = [super init]; objc_storeStrong(local_18, r0)` where it read `self = [super init]`; both agree with the binary, and the guarded store and the result are still raw (`mem64[x9 + 0x8] = x8`, `return ?`). `-[T hello]` (rt5-O0, rt5-O2) changed only its empty-body comment.

Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 6 rows were examined, `-[Kid sum:]` in all six rt1 and rt1c builds, and none changed score on either axis, so the totals stand. Each render only lost an unreachable `break` after an inner `while (true)` whose every path already ends in `break` or `continue`; the loop structure, the `[… integerValue]` call and `return ?` are unchanged, so the body stays PARTIAL. The other six changed renders are `___isOSVersionAtLeast` (one exit now `return // x0 = ?` where it was a bare `return`), a compiler-rt helper outside the scope.

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 56 rows were examined, all of them in the O0 builds except `-[L addYes:]` at rt3-O2. 28 changed score, all on the swiftdc body axis and all upward from P to C; none went down and no interface cell moved. The cause is one change: an argument reloaded from its O0 strong local (`objc_storeStrong(local, argN)` then a load of that slot) is now named `argN` where it read `?`, as a receiver, a fixed argument or a variadic stack word. That completes `+[Kid fmt:s:]`, `-[Kid weakLocal:]`, `-[Kid isStr:]`, `-[Kid resp:]`, `-[Kid cls:]`, `-[Kid assoc:]`, `-[Kid perf:]` and `-[Kid fl:]` (rt1-O0 and rt1c-O0), `-[Q vfmt:n:s:]`, `-[Q kvc:n:]` and `-[Q perf2:x:]` (rt2-O0 and rt2c-O0), `-[Q many:b:c:d:e:f:]` (rt2c-O0 only: the stub build still shows `objc_storeStrong(?, ?)` and `return ?`), and `-[L addYes:]`, `-[L addStr:]`, `-[L addUni:]`, `-[L addEmpty:]` (rt3-O0). `-[Kid pool]` at rt1c-O0 now binds the count and returns it (`let r2 = [r1 count]` … `return r2`). Each new name was checked against the load it stands for. The other 28 rows gained true detail and stay P for a piece still raw or `?`: `-[P initWithN:]` now reads `self = [super init]`, `self->_n = arg0`, `return self` behind a raw `if (x0 != 0)`; `+[Kid shared]` shows `dispatch_once(0x83c8, 0x4020)`; `+[Kid initialize]` shows the `[Kid class]` call; `-[L addYes:]` spells the boxed boolean `@YES`. Previous swiftdc body totals: 193/176/4/16 with synthesized accessors, 169/164/0/16 without.

**Re-score 2026-12-07: swiftdc columns re-scored at revision f5d702d3 for the functions whose render changed; Ghidra columns are copied unchanged.** 14 rows were examined: `-[Kid scale]` and `+[Kid shared]` in the six rt1 and rt1c builds (at O2/Os the change is in `+[Kid shared].cold.1`, scored with its owner) and `-[L addDbl:]` at rt3-O0 and rt3-O2. 8 changed score, all on the swiftdc body axis and all upward from P to C; none went down and no interface cell moved. `-[Kid scale]` (six builds) now reads `return ([super scale] * 3.0)` where it read `[super scale]; return (? * 3.0)`: the super send's d0 result feeds `fmov d1, #3.0; fmul d0, d0, d1`. `-[L addDbl:]` (two builds) now passes `@(3.5)` where it passed `0x4150`; 0x4150 is an `__objc_doubleobj` record bound to `NSConstantDoubleNumber` whose value word is 0x400c000000000000, 3.5. `+[Kid shared]` (six builds) now names the global block `block(__13+[Kid shared]_block_invoke)` where it showed `0x4020`; 0x4020 is `___block_literal_global` (isa bound to `_NSConcreteGlobalBlock`, invoke rebased to the block_invoke function), so the claim holds, but the once token `0x83c8` is still raw and the result is still `return ?`, so it stays P. Example 3 under "Where Ghidra beats swiftdc" quotes the older `-[Kid scale]` render. Previous swiftdc body totals: 221/148/4/16 with synthesized accessors, 197/136/0/16 without.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 6 rows were examined, and 6 changed score, all up on the body, none down; no interface cell moved. `-[L addArr:]` (rt3-O0, rt3-O2) now passes `@[@"p", @"q"]` (0x4180 in `__objc_arrayobj`, count 2, elements the CFStrings "p" and "q"), and `-[L addDict:]` passes `@{@"k": @"v"}` (0x4198 in `__objc_dictobj`): PARTIAL to CORRECT. `-[U weakBlock]` (rt5-O0, rt5-O2) now retains `block(__14-[U weakBlock]_block_invoke)`, the invoke its stack block header holds (stored at 0xcc4 at O0, 0xb68 at O2): PARTIAL to CORRECT.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 2 rows were rewritten and 2 function-builds changed score (interface/body), none down: `-[P initWithN:]` (C/P to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 15 rows were rewritten and 13 function-builds changed score (interface/body): +[Q name] (C/C to C/P); -[Kid scale] (C/C to C/P); -[P initWithN:] (C/C to C/P); -[U superLen] (C/C to C/P). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 109 scored rows changed text and 13 changed score, all on the swiftdc body axis and all up from P to C; none went down and no interface cell moved. The cause is one change: the objc_super pair a super send builds (`mem64[local] = self; mem64[local + 0x8] = x8`) is no longer printed, which removes the raw class word the 2026-12-16 re-score marked these rows down for and leaves the `[super …]` send to say it: `-[Kid scale]` (rt1-O2, rt1-Os, rt1c-O2, rt1c-Os), `-[P initWithN:]` and `+[Q name]` (rt2-O2, rt2-Os, rt2c-O2, rt2c-Os) and `-[U superLen]` (rt5-O2). The same line left `-[Kid value]`, `-[Kid rect]`, `-[Q superBigC:]` and `-[T(Cat) description]`, which keep their scores. 77 rows gained `// N stores not shown and not explained`; each count matches `swiftdc audit`, and each store was read in the listing. In the rows that were C (the -O0 builds, and `-[U weakBlock]` at rt5-O2) the counted stores are the self and _cmd spills, the landing pad's exception and selector spills in `-[Kid weakLocal:]`, the two spills of the block argument in the block invoke, and in `-[U weakBlock]` the flags, reserved, invoke and descriptor words of the stack block that `block(…)` names: all hidden when the rows were scored C, so they stay C. In the rows that were P the line now covers what was dropped: d1 to d3 in `-[T setFrame:]`, the third word of the struct in `-[U callL3:]`, the result slot in `-[Kid tryit:flag:]`. `-[Kid sum:]` at O2/Os (four builds) also gained `// carried between passes, updates not shown: …` on both loops; the lists name the accumulator, the count and the index, checked against `add x20, x0, x20`, `mov x21, x0` and `add x23, x23, #0x1` (x21, x22, x26 in the classic builds), and the row stays P for `[? integerValue]` and `return ?`. `-[Kid thrower]` (six builds) gained `// no fall-through` after `objc_exception_throw`, where the function ends. The 12 other changed renders are `___isPlatformOrVariantPlatformVersionAtLeast` and its `.cold.1`, compiler-rt helpers outside the scope. Previous swiftdc body totals: 235/134/4/16 with synthesized accessors, 211/122/0/16 without.

**Re-score 2026-12-30, third pass at 47708f49: swiftdc columns re-scored for the functions whose render changed since f62df494; Ghidra columns are copied unchanged.** 62 functions changed text and all 62 are scored rows; four more rows, `-[Kid setAname:]` at rt1-O2, rt1-Os, rt1c-O2 and rt1c-Os, were re-scored on unchanged text against a new docs/NOTATION.md row. 5 rows changed score, all on the swiftdc body axis: 4 up, 1 down; no interface cell moved. Up, WRONG to CORRECT, 4: `-[Kid setAname:]` in the four O2/Os builds. The render is still `self->_aname = arg0` for `mov w3, #0x8; b _objc_setProperty_atomic`; the notation now defines `self->_ivar = v` in an Objective-C method as also standing for `objc_setProperty…(self, _cmd, v, offset)` on that ivar. The claim holds under that row: x0 and x2 reach the helper untouched, offset 8 is `_aname`, and the helper is the retain one, so no `[v copy]` is owed. The line does not show that the store is atomic, which the notation says it does not. Ghidra's `*(param_1+8) = param_3` for the same instructions keeps its W, since Ghidra documents no such reading; the two tools are scored differently on the same text for that reason alone. Down, CORRECT to PARTIAL, 1: `___14-[U weakBlock]_block_invoke` at rt5-O0 now opens with `mem64[local_28] = x0`, the store of the `objc_loadWeakRetained` result to the strong local (`str x0, [sp, #0x18]` at 0xd38). The store is real, but its value is a raw register, which the 2026-12-16 addendum scores as an unresolved piece, and the line is printed before the statement that holds the call whose result it stores. The other 61 changed rows keep their scores. The cause is one change, a store to a frame slot whose address a call is given is now printed even when the slot is loaded back. 52 rows at -O0 (rt1-O0, rt1c-O0, rt2-O0, rt2c-O0, rt3-O0, rt5-O0) gained the zero fill of each strong local before its first `objc_storeStrong`, `mem64[local_28] = 0` and the like; every one was matched to a `str xzr` or `stur xzr` to that slot ahead of the call, and a constant is a resolved piece, so the rows that were C stay C. `-[Kid weakHash]` (rt1-O0, rt1c-O0) and `-[Kid pool]` (rt1c-O0) gained `mem64[local_28] = r0` and `mem64[local_30] = r1`, the retained send result written to its strong local, named by its call: C. `-[P initWithN:]` (rt2-O0, rt2c-O0) gained the three direct writes of the self slot (`= self`, `= 0`, and `= self` after `self = [super init]`), each matched to its `stur`: C. `-[Kid sum:]` at O2/Os (four builds) now prints the first half of the zeroed enumeration state, `mem128[local_110] = (0, 0); mem128[local_110 + 0x10] = (0, 0)` (`movi.2d v0, #0; stp q0, q0, [sp]`); the header still counts the second half, and the row stays P. The "swiftdc defects found" section above predates this pass: it still lists the four `-[Kid setAname:]` rows. Previous swiftdc body totals are in the totals tables, which this pass does not edit.

Scope: every hand-written method and block body. Synthesized property accessors are included and marked `(synth)` because the fixture comments state their lowering (objc_getProperty, objc_setProperty_atomic, weak load/store, objc_copyStruct); totals are given with and without them. Skipped: `.cxx_destruct`, `.cold` outlined parts (scored as part of their owner), block copy/destroy helpers, compiler-rt availability helpers.

Conventions applied to both tools: hidden ARC retain/release noise is not penalised; a raw register name or Ghidra `in_`/`extraout_`/`unaff_` for a value is an unresolved piece (PARTIAL), as is a raw address or constant-pool reference standing in for a literal object or value; a call shown with an argument missing or an extra argument invented is WRONG; a send whose selector is not the one in the binary is WRONG. A function that only returns a value and shows `return ?` is DECLINED.

## Totals

### All 389 (synth included)

| tool / axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|
| Ghidra interface | 382 | 0 | 5 | 2 |
| Ghidra body | 226 | 62 | 101 | 0 |
| swiftdc interface | 381 | 0 | 0 | 8 |
| swiftdc body | 235 | 134 | 4 | 16 |

### Without synthesized accessors (349)

| tool / axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|
| Ghidra interface | 342 | 0 | 5 | 2 |
| Ghidra body | 210 | 62 | 77 | 0 |
| swiftdc interface | 341 | 0 | 0 | 8 |
| swiftdc body | 211 | 122 | 0 | 16 |

## Most telling examples

### Where Ghidra beats swiftdc

1. **Fast enumeration, `-[Kid sum:]` (rt1-O2).** Truth: sums `[x integerValue]` over the array. Ghidra recovers the whole loop: `IVar2 = objc_stub::integerValue(*(ID *)(lStack_108 + IVar5 * 8)); lVar3 = IVar2 + lVar3; ... return lVar3;`. swiftdc: `[… integerValue]` (receiver unresolved; `[? integerValue]` in the rt1c builds) inside a loop on raw registers (`if (x21 == x23)`), ending `return ?`. Same in all six rt1 builds.
2. **Struct values in FP registers, `-[T takeR4:]` and `-[Kid rect]`.** Truth: `takeR4:` returns r.w (`mov v0, v2`); `-[Kid rect]` doubles x of `[super rect]`. Ghidra: `return param_3.field2_0x10;` and `AVar2.field0_0x0 = AVar1.field0_0x0 + AVar1.field0_0x0;`. swiftdc: `return ?` and `[super rect]; return ?`. swiftdc never shows an HFA or indirect-struct value (takeL3/takeR4/pair/Base rect are DECLINED in every build).
3. **Scalar results of sends and super sends.** `-[Kid scale]` truth `[super scale] * 3.0`: Ghidra `dVar1 = Base::scale(...); return dVar1 * 3.0;`, swiftdc `[super scale]; return (? * 3.0)`. `-[Q superBigC:]`: Ghidra `P::big_(&AStack_38, &super, big:, param_3); return AStack_38.field2_0x10;`, swiftdc `[super big:arg0]; return ?`. swiftdc declines rather than errs, but leaves the answer out.

### Where swiftdc beats Ghidra

1. **Variadic sends.** `-[Q many:b:c:d:e:f:]` (rt2-O2), truth `arrayWithObjects:a,b,c,d,e,f,a,b,nil`. swiftdc: `[NSArray arrayWithObjects:arg0, arg1, arg2, arg3, arg4, arg5, arg0, arg1, 0]` (exact, from the stack stores). Ghidra: `NSArray::arrayWithObjects_((ID)PTR__OBJC_CLASS___NSArray_00004178)`, every argument silently gone. The same loss hits `+[Kid fmt:s:]`, `-[Q vfmt:n:s:]` and `-[Kid pool]` in every build, and Ghidra also drops fixed arguments (`performSelector_withObject_` without x, `numberWithFloat_` without f, `_objc_sync_enter()` without self).
2. **Weak references.** `___14-[U weakBlock]_block_invoke` (rt5-O2), truth `[objc_loadWeakRetained(&block->ws) hello]`. swiftdc: `[objc_loadWeakRetained((arg0 + 32)) hello]`. Ghidra: `objc_stub::hello(*(ID *)(param_1 + 0x20)); return 0;`: it reads the weak slot as a strong pointer and gives the void block a result. Ghidra makes the same substitution in `-[Kid weakLocal:]` at O0, the weak `delegate`/`setDelegate:` accessors (plain load/store), and the `aname` getter (plain load instead of objc_getProperty).
3. **Exceptions.** `-[Kid tryit:flag:]` truth: @try description, @catch NSException returns @"caught", @finally sets *flag. Ghidra (every build): `IVar1 = objc_stub::description(param_3); *param_4 = 1; return IVar1;`: the catch and rethrow paths are gone with no marker. swiftdc shows `objc_begin_catch`, the selector-index test `if (w21 != 2)`, the rethrow and (at O0) `mem64[x29 - 0x8] = @"caught"`, with the return value left as `?`.

## swiftdc defects found (all WRONG cells)

- `-[Kid setAname:]` at O2/Os (4 builds): the tail call `mov w3,#8; b _objc_setProperty_atomic` renders as `self->_aname = arg0`. At O0, where it is a `bl`, it renders correctly.

Fixed since the previous table (no longer WRONG): the hidden `objc_autoreleasePoolPush`/`Pop` pair in `-[Kid pool]` (6 builds), `objc_opt_new` rendered as `[[C alloc] init]` (`-[Kid news]`, `+[Kid shared]` block; 12 builds), and UTF-16 CFStrings cut to their ASCII prefix (`-[L addUni:]`, `-[S nulStr]`; 3 builds). UTF-16 and empty CFStrings now decode, and each was checked against the `__cfstring` length and `__ustring` bytes.

## Ghidra defect classes (101 WRONG body cells)

Dropped variadic and fixed send arguments; sret buffers, the classic `objc_msgSend` pointer or an FP argument placed in a receiver/selector-argument slot (`objc_msgSend(auStack_50, param_3, big:, 3)`, `objc_msgSend(param_3 * 2.0, NSNumber, sel)`); invented arguments (`_dispatch_once(_shared_once + 1, ...)`, `_objc_enumerationMutation(*local_100 - lVar2, self)`); weak/property runtime calls replaced by plain loads and stores; exception handlers omitted; `+[Q selfName]` (a lone `b _objc_msgSend$name`) missing from the output entirely in rt2-O2/Os.

## Changed renders outside the totals

- `___isOSVersionAtLeast` (rt2 and rt2c, all six builds): four exits changed from a bare `return` to `return // x0 = 0` or `return // x0 = 1`. It is a compiler-rt availability helper, skipped by the scope above.

## Per-function table

Codes: C correct, P partial, W wrong, D declined. G = Ghidra, S = swiftdc.

| function | level | G iface | G body | S iface | S body | note |
|---|---|---|---|---|---|---|
| `-[Base value]` | rt1-O2 | C | C | C | C |  |
| `-[Base rect]` | rt1-O2 | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1-O2 | C | C | C | C |  |
| `+[Kid initialize]` | rt1-O2 | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1-O2 | C | C | C | C |  |
| `-[Kid value]` | rt1-O2 | C | C | C | P | S: `[super value]` then `return (? + 1)`; the objc_super pair is no longer printed |
| `-[Kid rect]` | rt1-O2 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the objc_super pair is no longer printed |
| `-[Kid scale]` | rt1-O2 | C | C | C | C | S: the objc_super pair `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` is no longer printed, so the raw class word is gone: `return ([super scale] * 3.0)`, exact (was P) |
| `+[Kid fmt:s:]` | rt1-O2 | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1-O2 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-O2 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1-O2 | C | C | C | C | S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1-O2 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid pool]` | rt1-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1-O2 | C | C | C | C |  |
| `-[Kid news]` | rt1-O2 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid resp:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid cls:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid sum:]` | rt1-O2 | C | C | C | P | G: full sum loop; S: `[? integerValue]`, `return ?`; the loops now say `// carried between passes, updates not shown: x20, x21` (outer) and `x20, x23` (inner), which covers the accumulator `add x20, x0, x20`, the count `mov x21, x0` and the index `add x23, x23, #0x1`; headed `// 1 store not shown and not explained`: the second half of the zeroed enumeration state, `stp q0, q0, [sp, #0x20]`; third pass: the first half of the zeroed enumeration state is now printed, `mem128[local_110] = (0, 0); mem128[local_110 + 0x10] = (0, 0)` (`movi.2d v0, #0; stp q0, q0, [sp]` at 0x1060), true; the one store the header counts is still the second half |
| `-[Kid avail]` | rt1-O2 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid getAssoc]` | rt1-O2 | C | C | C | C |  |
| `-[Kid perf:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid arr]` | rt1-O2 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1-O2 | C | C | C | P | S: objects/keys buffers passed as `local_30`/`local_38`, @"k" and v stores not shown |
| `-[Kid boxed:]` | rt1-O2 | C | C | C | C |  |
| `+[Kid shared]` | rt1-O2 | C | C | C | P | S: `if (x8 != -1) cold.1()`, `return ?`; cold.1 now names the block `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (was `0x4020`), the once token still raw |
| `___13+[Kid shared]_block_invoke` | rt1-O2 | W | W | D | P | G: `undefined8 ... return 0` for a void block; S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x0` |
| `-[Kid fl:]` | rt1-O2 | C | P | C | C | G: `extraout_s0 + 1.0` |
| `-[Kid rectW:]` | rt1-O2 | C | P | C | P | G: `return in_d2`; S: `return ?` |
| `-[Kid aname] (synth)` | rt1-O2 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1-O2 | C | W | C | C | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8) (`mov w3, #0x8; b _objc_setProperty_atomic`); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0`, text unchanged, re-scored in the third pass against the docs/NOTATION.md row that makes `self->_ivar = v` in an Objective-C method stand for `objc_setProperty…(self, _cmd, v, offset)` on that ivar: x0 and x2 reach the helper untouched, offset 8 is `_aname` (`_OBJC_IVAR_$_Kid._aname` = 8), and the helper is the retain one, not `_copy`, so no `[v copy]` is owed; the line does not show that the store is atomic, which the notation says it does not (was W, now C) |
| `-[Kid delegate] (synth)` | rt1-O2 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-O2 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1-Os | C | C | C | C |  |
| `-[Base rect]` | rt1-Os | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1-Os | C | C | C | C |  |
| `+[Kid initialize]` | rt1-Os | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1-Os | C | C | C | C |  |
| `-[Kid value]` | rt1-Os | C | C | C | P | S: `[super value]` then `return (? + 1)`; the objc_super pair is no longer printed |
| `-[Kid rect]` | rt1-Os | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the objc_super pair is no longer printed |
| `-[Kid scale]` | rt1-Os | C | C | C | C | S: the objc_super pair `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` is no longer printed, so the raw class word is gone: `return ([super scale] * 3.0)`, exact (was P) |
| `+[Kid fmt:s:]` | rt1-Os | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1-Os | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-Os | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1-Os | C | C | C | C | S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1-Os | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1-Os | C | C | C | C |  |
| `-[Kid pool]` | rt1-Os | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1-Os | C | C | C | C |  |
| `-[Kid news]` | rt1-Os | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-Os | C | C | C | C |  |
| `-[Kid resp:]` | rt1-Os | C | C | C | C |  |
| `-[Kid cls:]` | rt1-Os | C | C | C | C |  |
| `-[Kid sum:]` | rt1-Os | C | C | C | P | G: full sum loop; S: `[? integerValue]`, `return ?`; the loops now say `// carried between passes, updates not shown: x20, x21` (outer) and `x20, x23` (inner), which covers the accumulator `add x20, x0, x20`, the count `mov x21, x0` and the index `add x23, x23, #0x1`; headed `// 1 store not shown and not explained`: the second half of the zeroed enumeration state, `stp q0, q0, [sp, #0x20]`; third pass: the first half of the zeroed enumeration state is now printed, `mem128[local_110] = (0, 0); mem128[local_110 + 0x10] = (0, 0)` (`movi.2d v0, #0; stp q0, q0, [sp]` at 0x1060), true; the one store the header counts is still the second half |
| `-[Kid avail]` | rt1-Os | C | C | C | C |  |
| `-[Kid assoc:]` | rt1-Os | C | C | C | C |  |
| `-[Kid getAssoc]` | rt1-Os | C | C | C | C |  |
| `-[Kid perf:]` | rt1-Os | C | C | C | C |  |
| `-[Kid arr]` | rt1-Os | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1-Os | C | C | C | P | S: objects/keys buffers passed as `local_30`/`local_38`, @"k" and v stores not shown |
| `-[Kid boxed:]` | rt1-Os | C | C | C | C |  |
| `+[Kid shared]` | rt1-Os | C | C | C | P | S: `if (x8 != -1) cold.1()`, `return ?`; cold.1 now names the block `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (was `0x4020`), the once token still raw |
| `___13+[Kid shared]_block_invoke` | rt1-Os | W | W | D | P | G: `undefined8 ... return 0` for a void block; S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x0` |
| `-[Kid fl:]` | rt1-Os | C | P | C | C | G: `extraout_s0 + 1.0` |
| `-[Kid rectW:]` | rt1-Os | C | P | C | P | G: `return in_d2`; S: `return ?` |
| `-[Kid aname] (synth)` | rt1-Os | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1-Os | C | W | C | C | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8) (`mov w3, #0x8; b _objc_setProperty_atomic`); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0`, text unchanged, re-scored in the third pass against the docs/NOTATION.md row that makes `self->_ivar = v` in an Objective-C method stand for `objc_setProperty…(self, _cmd, v, offset)` on that ivar: x0 and x2 reach the helper untouched, offset 8 is `_aname` (`_OBJC_IVAR_$_Kid._aname` = 8), and the helper is the retain one, not `_copy`, so no `[v copy]` is owed; the line does not show that the store is atomic, which the notation says it does not (was W, now C) |
| `-[Kid delegate] (synth)` | rt1-Os | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-Os | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-O2 | C | C | C | C |  |
| `-[Base rect]` | rt1c-O2 | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1c-O2 | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-O2 | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid value]` | rt1c-O2 | C | C | C | P | S: `[super value]` then `return (? + 1)`; the objc_super pair is no longer printed |
| `-[Kid rect]` | rt1c-O2 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the objc_super pair is no longer printed |
| `-[Kid scale]` | rt1c-O2 | C | C | C | C | S: the objc_super pair `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` is no longer printed, so the raw class word is gone: `return ([super scale] * 3.0)`, exact (was P) |
| `+[Kid fmt:s:]` | rt1c-O2 | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1c-O2 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-O2 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1c-O2 | C | C | C | C | S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid pool]` | rt1c-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid news]` | rt1c-O2 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid resp:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid cls:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid sum:]` | rt1c-O2 | C | C | C | P | G: full sum loop; S: `[? integerValue]`, `return ?`; the loops now say `// carried between passes, updates not shown: x21, x22` (outer) and `x21, x26` (inner), which covers the accumulator `add x21, x0, x21`, the count `mov x22, x0` and the index `add x26, x26, #0x1`; headed `// 1 store not shown and not explained`: the second half of the zeroed enumeration state, `stp q0, q0, [sp, #0x20]`; third pass: the first half of the zeroed enumeration state is now printed, `mem128[local_130] = (0, 0); mem128[local_130 + 0x10] = (0, 0)` (`movi.2d v0, #0; stp q0, q0, [sp]` at 0x1058), true; the one store the header counts is still the second half |
| `-[Kid avail]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid getAssoc]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid perf:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid arr]` | rt1c-O2 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1c-O2 | C | C | C | P | S: objects/keys buffers passed as `local_30`/`local_38`, @"k" and v stores not shown |
| `-[Kid boxed:]` | rt1c-O2 | C | C | C | C |  |
| `+[Kid shared]` | rt1c-O2 | C | C | C | P | S: `if (x8 != -1) cold.1()`, `return ?`; cold.1 now names the block `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (was `0x4020`), the once token still raw |
| `___13+[Kid shared]_block_invoke` | rt1c-O2 | W | W | D | P | G: `undefined8 ... return 0` for a void block; S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x0` |
| `-[Kid fl:]` | rt1c-O2 | C | P | C | C | G: `extraout_s0 + 1.0` |
| `-[Kid rectW:]` | rt1c-O2 | C | P | C | P | G: `return in_d2`; S: `return ?` |
| `-[Kid aname] (synth)` | rt1c-O2 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1c-O2 | C | W | C | C | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8) (`mov w3, #0x8; b _objc_setProperty_atomic`); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0`, text unchanged, re-scored in the third pass against the docs/NOTATION.md row that makes `self->_ivar = v` in an Objective-C method stand for `objc_setProperty…(self, _cmd, v, offset)` on that ivar: x0 and x2 reach the helper untouched, offset 8 is `_aname` (`_OBJC_IVAR_$_Kid._aname` = 8), and the helper is the retain one, not `_copy`, so no `[v copy]` is owed; the line does not show that the store is atomic, which the notation says it does not (was W, now C) |
| `-[Kid delegate] (synth)` | rt1c-O2 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-O2 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-Os | C | C | C | C |  |
| `-[Base rect]` | rt1c-Os | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1c-Os | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-Os | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1c-Os | C | C | C | C |  |
| `-[Kid value]` | rt1c-Os | C | C | C | P | S: `[super value]` then `return (? + 1)`; the objc_super pair is no longer printed |
| `-[Kid rect]` | rt1c-Os | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the objc_super pair is no longer printed |
| `-[Kid scale]` | rt1c-Os | C | C | C | C | S: the objc_super pair `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` is no longer printed, so the raw class word is gone: `return ([super scale] * 3.0)`, exact (was P) |
| `+[Kid fmt:s:]` | rt1c-Os | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1c-Os | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-Os | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1c-Os | C | C | C | C | S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1c-Os | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid pool]` | rt1c-Os | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1c-Os | C | C | C | C |  |
| `-[Kid news]` | rt1c-Os | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid resp:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid cls:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid sum:]` | rt1c-Os | C | C | C | P | G: full sum loop; S: `[? integerValue]`, `return ?`; the loops now say `// carried between passes, updates not shown: x21, x22` (outer) and `x21, x26` (inner), which covers the accumulator `add x21, x0, x21`, the count `mov x22, x0` and the index `add x26, x26, #0x1`; headed `// 1 store not shown and not explained`: the second half of the zeroed enumeration state, `stp q0, q0, [sp, #0x20]`; third pass: the first half of the zeroed enumeration state is now printed, `mem128[local_130] = (0, 0); mem128[local_130 + 0x10] = (0, 0)` (`movi.2d v0, #0; stp q0, q0, [sp]` at 0x1058), true; the one store the header counts is still the second half |
| `-[Kid avail]` | rt1c-Os | C | C | C | C |  |
| `-[Kid assoc:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid getAssoc]` | rt1c-Os | C | C | C | C |  |
| `-[Kid perf:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid arr]` | rt1c-Os | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1c-Os | C | C | C | P | S: objects/keys buffers passed as `local_30`/`local_38`, @"k" and v stores not shown |
| `-[Kid boxed:]` | rt1c-Os | C | C | C | C |  |
| `+[Kid shared]` | rt1c-Os | C | C | C | P | S: `if (x8 != -1) cold.1()`, `return ?`; cold.1 now names the block `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (was `0x4020`), the once token still raw |
| `___13+[Kid shared]_block_invoke` | rt1c-Os | W | W | D | P | G: `undefined8 ... return 0` for a void block; S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x0` |
| `-[Kid fl:]` | rt1c-Os | C | P | C | C | G: `extraout_s0 + 1.0` |
| `-[Kid rectW:]` | rt1c-Os | C | P | C | P | G: `return in_d2`; S: `return ?` |
| `-[Kid aname] (synth)` | rt1c-Os | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1c-Os | C | W | C | C | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8) (`mov w3, #0x8; b _objc_setProperty_atomic`); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0`, text unchanged, re-scored in the third pass against the docs/NOTATION.md row that makes `self->_ivar = v` in an Objective-C method stand for `objc_setProperty…(self, _cmd, v, offset)` on that ivar: x0 and x2 reach the helper untouched, offset 8 is `_aname` (`_OBJC_IVAR_$_Kid._aname` = 8), and the helper is the retain one, not `_copy`, so no `[v copy]` is owed; the line does not show that the store is atomic, which the notation says it does not (was W, now C) |
| `-[Kid delegate] (synth)` | rt1c-Os | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-Os | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1-O0 | C | C | C | C |  |
| `-[Base rect]` | rt1-O0 | C | P | C | D | G: fields from `_DAT_000020b8`.. constant-pool loads, not values; S: `return ?` |
| `-[Base scale]` | rt1-O0 | C | C | C | C |  |
| `+[Kid initialize]` | rt1-O0 | C | C | C | P | S: now shows the `[Kid class]` call (objc_opt_class) before the test; `if (x8 == 0)` (x8 = self - [Kid class]) is still a raw register |
| `+[Kid load]` | rt1-O0 | C | C | C | C |  |
| `-[Kid value]` | rt1-O0 | C | C | C | P | S: `[super value]` then `return (? + 1)`; the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Kid rect]` | rt1-O0 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the `mem64[local_50] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Kid scale]` | rt1-O0 | C | C | C | C | S: `return ([super scale] * 3.0)`; the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill (`str x1, [sp, #0x10]`): hidden plumbing, stays C |
| `+[Kid fmt:s:]` | rt1-O0 | C | W | C | C | G: drops n, s; S: `stringWithFormat:@"%d-%@", (arg0 & 0xffffffff), arg1`, exact; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x20]` at 0xe58), true, stays C |
| `-[Kid locked:]` | rt1-O0 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-O0 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, the try send is `[arg0 description]`, return value `?`; now headed `// 13 stores not shown and not explained`: the self and _cmd spills, the write of the try result to the return slot [x29-0x8], and the exception, selector and cleanup-destination slots; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x20]` at 0xf4c), true |
| `-[Kid thrower]` | rt1-O0 | C | C | C | C | S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1-O0 | C | C | C | C | S: now headed `// 1 store not shown and not explained`: the _cmd spill, stays C; third pass: now also shows the strong local written directly, `mem64[local_28] = r0` (`str x0, [sp, #0x18]` at 0x1154, x0 the retained `[self delegate]` result), true and named, stays C |
| `-[Kid weakLocal:]` | rt1-O0 | C | W | C | C | G: `length(IStack_30)` reads the weak slot directly, drops objc_loadWeakRetained; S: `objc_initWeak(local_30, arg0)`, `[objc_loadWeakRetained(local_30) length]`; now headed `// 4 stores not shown and not explained`: the self and _cmd spills and the landing pad's exception and selector spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x11a4), true, stays C |
| `-[Kid pool]` | rt1-O0 | C | W | C | P | G: drops @"b", nil; S: now shows `objc_autoreleasePoolPush()` and `objc_autoreleasePoolPop(?)` (was hidden, W); pop argument, storeStrong operands and the result still `?` |
| `-[Kid allocs]` | rt1-O0 | C | C | C | C |  |
| `-[Kid news]` | rt1-O0 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x134c), true, stays C |
| `-[Kid resp:]` | rt1-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x13c8), true, stays C |
| `-[Kid cls:]` | rt1-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x1434), true, stays C |
| `-[Kid sum:]` | rt1-O0 | C | W | C | P | G: `_objc_enumerationMutation(*local_100 - lVar2, self)` invents a first argument; S: the enumeration receiver and the `objc_enumerationMutation` argument are `arg0`; `[? integerValue]`, raw `if (x8 != 0)`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_c0] = 0` (`str xzr, [sp, #0xa0]` at 0x14a4), true |
| `-[Kid avail]` | rt1-O0 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1-O0 | C | C | C | C | S: `objc_setAssociatedObject(self, &gInit, arg0, 1)`, exact; now headed `// 1 store not shown and not explained`: the _cmd spill, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x1688), true, stays C |
| `-[Kid getAssoc]` | rt1-O0 | C | C | C | C |  |
| `-[Kid perf:]` | rt1-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x171c), true, stays C |
| `-[Kid arr]` | rt1-O0 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1-O0 | C | C | C | P | S: `mem64[local_28] = @"k"`, `mem64[local_20] = arg0`, `dictionaryWithObjects:local_20 forKeys:local_28 count:1`, `return r0` behind a raw stack-guard test `if (x8 == 0)`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_40] = 0` (`str xzr, [sp, #0x20]` at 0x17bc), true |
| `-[Kid boxed:]` | rt1-O0 | C | C | C | C |  |
| `+[Kid shared]` | rt1-O0 | C | W | C | P | G: `_dispatch_once(_shared_once + 1, &_shared_once, &block)` invents a first argument; S: now `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (block was raw `0x4020`), the once token still a raw address; `if (x8 != 0)`, `return ?`; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_20] = 0` (`str xzr, [sp, #0x10]` at 0x18a0), true |
| `___13+[Kid shared]_block_invoke` | rt1-O0 | C | C | D | P | S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x8` |
| `-[Kid fl:]` | rt1-O0 | C | P | C | C | G: `extraout_s0`; S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x1970), true, stays C |
| `-[Kid rectW:]` | rt1-O0 | C | P | C | P | G: `return in_d2`; S: `[arg0 rect]`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x19d8), true |
| `-[Kid aname] (synth)` | rt1-O0 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1-O0 | C | W | C | P | G: plain store; S: `objc_setProperty_atomic(self, ?, arg0, 8)` |
| `-[Kid delegate] (synth)` | rt1-O0 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-O0 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-O0 | C | C | C | C |  |
| `-[Base rect]` | rt1c-O0 | C | P | C | D | G: fields from `_DAT_000020b8`.. constant-pool loads, not values; S: `return ?` |
| `-[Base scale]` | rt1c-O0 | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-O0 | C | C | C | P | S: now shows the `[Kid class]` call (objc_opt_class) before the test; `if (x8 == 0)` (x8 = self - [Kid class]) is still a raw register |
| `+[Kid load]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid value]` | rt1c-O0 | C | C | C | P | S: `[super value]` then `return (? + 1)`; the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Kid rect]` | rt1c-O0 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?`; the `mem64[local_50] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Kid scale]` | rt1c-O0 | C | C | C | C | S: `return ([super scale] * 3.0)`; the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill (`str x1, [sp, #0x10]`): hidden plumbing, stays C |
| `+[Kid fmt:s:]` | rt1c-O0 | C | W | C | C | G: drops n, s; S: `stringWithFormat:@"%d-%@", (arg0 & 0xffffffff), arg1`, exact; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x20]` at 0xe08), true, stays C |
| `-[Kid locked:]` | rt1c-O0 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-O0 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, the try send is `[arg0 description]`, return value `?`; now headed `// 13 stores not shown and not explained`: the self and _cmd spills, the write of the try result to the return slot [x29-0x8], and the exception, selector and cleanup-destination slots; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x20]` at 0xf08), true |
| `-[Kid thrower]` | rt1c-O0 | C | W | C | C | G: classic msgSend pointer `PTR__objc_msgSend` passed as an extra send argument; S: `objc_exception_throw(r0)` is now followed by `// no fall-through`: the function ends on `bl _objc_exception_throw` |
| `-[Kid weakHash]` | rt1c-O0 | C | C | C | C | S: now headed `// 1 store not shown and not explained`: the _cmd spill, stays C; third pass: now also shows the strong local written directly, `mem64[local_28] = r0` (`str x0, [sp, #0x18]` at 0x1130, x0 the retained `[self delegate]` result), true and named, stays C |
| `-[Kid weakLocal:]` | rt1c-O0 | C | W | C | C | G: `length(IStack_30)` reads the weak slot directly, drops objc_loadWeakRetained; S: `objc_initWeak(local_30, arg0)`, `[objc_loadWeakRetained(local_30) length]`; now headed `// 4 stores not shown and not explained`: the self and _cmd spills and the landing pad's exception and selector spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x1190), true, stays C |
| `-[Kid pool]` | rt1c-O0 | C | W | C | C | G: drops @"b", nil; S: `let r2 = [r1 count]` … `objc_autoreleasePoolPop(r0)`, `return r2`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the strong local written directly, `mem64[local_30] = r1` (`stur x0, [x29, #-0x20]` at 0x1290, x0 the retained array), true and named, stays C |
| `-[Kid allocs]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid news]` | rt1c-O0 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x135c), true, stays C |
| `-[Kid resp:]` | rt1c-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x13d8), true, stays C |
| `-[Kid cls:]` | rt1c-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x1444), true, stays C |
| `-[Kid sum:]` | rt1c-O0 | C | W | C | P | G: `_objc_enumerationMutation(*local_100 - lVar2, self)` invents a first argument; S: the enumeration receiver and the `objc_enumerationMutation` argument are `arg0`; `[? integerValue]`, raw `if (x8 != 0)`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_c0] = 0` (`str xzr, [sp, #0xa0]` at 0x14b4), true |
| `-[Kid avail]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1c-O0 | C | C | C | C | S: `objc_setAssociatedObject(self, &gInit, arg0, 1)`, exact; now headed `// 1 store not shown and not explained`: the _cmd spill, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x16bc), true, stays C |
| `-[Kid getAssoc]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid perf:]` | rt1c-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x1750), true, stays C |
| `-[Kid arr]` | rt1c-O0 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1c-O0 | C | W | C | P | G: extra `PTR__objc_msgSend` argument; S: `mem64[local_28] = @"k"`, `mem64[local_20] = arg0`, `dictionaryWithObjects:local_20 forKeys:local_28 count:1`, `return r0` behind a raw stack-guard test `if (x8 == 0)`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_40] = 0` (`str xzr, [sp, #0x20]` at 0x17fc), true |
| `-[Kid boxed:]` | rt1c-O0 | C | W | C | C | G: extra `PTR__objc_msgSend` argument |
| `+[Kid shared]` | rt1c-O0 | C | W | C | P | G: `_dispatch_once(_shared_once + 1, &_shared_once, &block)` invents a first argument; S: now `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (block was raw `0x4020`), the once token still a raw address; `if (x8 != 0)`, `return ?`; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_20] = 0` (`str xzr, [sp, #0x10]` at 0x18f8), true |
| `___13+[Kid shared]_block_invoke` | rt1c-O0 | C | C | D | P | S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x8` |
| `-[Kid fl:]` | rt1c-O0 | C | C | C | C | S: receiver `arg0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0x19c8), true, stays C |
| `-[Kid rectW:]` | rt1c-O0 | C | P | C | P | G: `return in_d2`; S: `[arg0 rect]`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x1a3c), true |
| `-[Kid aname] (synth)` | rt1c-O0 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1c-O0 | C | W | C | P | G: plain store; S: `objc_setProperty_atomic(self, ?, arg0, 8)` |
| `-[Kid delegate] (synth)` | rt1c-O0 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-O0 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[P big:]` | rt2-O2 | C | P | C | P | G: k+`_DAT_00001880`.. constant-pool refs, not 1..4; S: `mem128[&result+0x8] = q1` |
| `-[P pair:]` | rt2-O2 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2-O2 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2-O2 | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, exact (was P) |
| `-[P n] (synth)` | rt2-O2 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-O2 | C | C | C | C |  |
| `+[Q name]` | rt2-O2 | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `[super name]` then `stringByAppendingString:@"Q"`, exact (was P) |
| `+[Q selfName]` | rt2-O2 | D | W | C | C | G: function not emitted (single `b _objc_msgSend$name`) |
| `-[Q bigE:]` | rt2-O2 | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2-O2 | C | C | C | P | S: `[super big:arg0]; return ?`; the objc_super pair is no longer printed |
| `-[Q pairB:]` | rt2-O2 | C | P | C | P | G: `return extraout_x1`; S: `return ?` |
| `-[Q vfmt:n:s:]` | rt2-O2 | C | W | C | C | G: drops d, n, s |
| `-[Q many:b:c:d:e:f:]` | rt2-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray)` drops all nine variadic arguments |
| `-[Q dbl:]` | rt2-O2 | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2-O2 | C | C | C | C |  |
| `-[Q perf2:x:]` | rt2-O2 | C | W | C | C | G: `performSelector_withObject_(param_3, isEqual:)` drops x |
| `-[Q future]` | rt2-O2 | C | C | C | C |  |
| `-[Q resp:]` | rt2-O2 | C | C | C | C |  |
| `-[Q make:]` | rt2-O2 | C | C | C | C |  |
| `-[Q nf:]` | rt2-O2 | C | W | C | P | G: `numberWithFloat_(NSNumber)` drops f; S: `numberWithFloat:?` |
| `-[P big:]` | rt2-Os | C | P | C | P | G: k+`_DAT_00001880`.. constant-pool refs, not 1..4; S: `mem128[&result+0x8] = q1` |
| `-[P pair:]` | rt2-Os | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2-Os | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2-Os | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, exact (was P) |
| `-[P n] (synth)` | rt2-Os | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-Os | C | C | C | C |  |
| `+[Q name]` | rt2-Os | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `[super name]` then `stringByAppendingString:@"Q"`, exact (was P) |
| `+[Q selfName]` | rt2-Os | D | W | C | C | G: function not emitted (single `b _objc_msgSend$name`) |
| `-[Q bigE:]` | rt2-Os | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2-Os | C | C | C | P | S: `[super big:arg0]; return ?`; the objc_super pair is no longer printed |
| `-[Q pairB:]` | rt2-Os | C | P | C | P | G: `return extraout_x1`; S: `return ?` |
| `-[Q vfmt:n:s:]` | rt2-Os | C | W | C | C | G: drops d, n, s |
| `-[Q many:b:c:d:e:f:]` | rt2-Os | C | W | C | C | G: `arrayWithObjects_(NSArray)` drops all nine variadic arguments |
| `-[Q dbl:]` | rt2-Os | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2-Os | C | C | C | C |  |
| `-[Q perf2:x:]` | rt2-Os | C | W | C | C | G: `performSelector_withObject_(param_3, isEqual:)` drops x |
| `-[Q future]` | rt2-Os | C | C | C | C |  |
| `-[Q resp:]` | rt2-Os | C | C | C | C |  |
| `-[Q make:]` | rt2-Os | C | C | C | C |  |
| `-[Q nf:]` | rt2-Os | C | W | C | P | G: `numberWithFloat_(NSNumber)` drops f; S: `numberWithFloat:?` |
| `-[P big:]` | rt2c-O2 | C | P | C | P | G: k+`_DAT_00001880`.. constant-pool refs, not 1..4; S: `mem128[&result+0x8] = q1` |
| `-[P pair:]` | rt2c-O2 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2c-O2 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2c-O2 | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, exact (was P) |
| `-[P n] (synth)` | rt2c-O2 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-O2 | C | C | C | C |  |
| `+[Q name]` | rt2c-O2 | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `[super name]` then `stringByAppendingString:@"Q"`, exact (was P) |
| `+[Q selfName]` | rt2c-O2 | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-O2 | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2c-O2 | C | C | C | P | S: `[super big:arg0]; return ?`; the objc_super pair is no longer printed |
| `-[Q pairB:]` | rt2c-O2 | C | P | C | P | G: `return extraout_x1`; S: `return ?` |
| `-[Q vfmt:n:s:]` | rt2c-O2 | C | W | C | C | G: drops d, n, s |
| `-[Q many:b:c:d:e:f:]` | rt2c-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray)` drops all nine variadic arguments |
| `-[Q dbl:]` | rt2c-O2 | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2c-O2 | C | C | C | C |  |
| `-[Q perf2:x:]` | rt2c-O2 | C | W | C | C | G: `performSelector_withObject_(param_3, isEqual:)` drops x |
| `-[Q future]` | rt2c-O2 | C | C | C | C |  |
| `-[Q resp:]` | rt2c-O2 | C | C | C | C |  |
| `-[Q make:]` | rt2c-O2 | C | C | C | C |  |
| `-[Q nf:]` | rt2c-O2 | C | W | C | P | G: `numberWithFloat_(NSNumber)` drops f; S: `numberWithFloat:?` |
| `-[P big:]` | rt2c-Os | C | P | C | P | G: k+`_DAT_00001880`.. constant-pool refs, not 1..4; S: `mem128[&result+0x8] = q1` |
| `-[P pair:]` | rt2c-Os | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2c-Os | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2c-Os | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, exact (was P) |
| `-[P n] (synth)` | rt2c-Os | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-Os | C | C | C | C |  |
| `+[Q name]` | rt2c-Os | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `[super name]` then `stringByAppendingString:@"Q"`, exact (was P) |
| `+[Q selfName]` | rt2c-Os | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-Os | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2c-Os | C | C | C | P | S: `[super big:arg0]; return ?`; the objc_super pair is no longer printed |
| `-[Q pairB:]` | rt2c-Os | C | P | C | P | G: `return extraout_x1`; S: `return ?` |
| `-[Q vfmt:n:s:]` | rt2c-Os | C | W | C | C | G: drops d, n, s |
| `-[Q many:b:c:d:e:f:]` | rt2c-Os | C | W | C | C | G: `arrayWithObjects_(NSArray)` drops all nine variadic arguments |
| `-[Q dbl:]` | rt2c-Os | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2c-Os | C | C | C | C |  |
| `-[Q perf2:x:]` | rt2c-Os | C | W | C | C | G: `performSelector_withObject_(param_3, isEqual:)` drops x |
| `-[Q future]` | rt2c-Os | C | C | C | C |  |
| `-[Q resp:]` | rt2c-Os | C | C | C | C |  |
| `-[Q make:]` | rt2c-Os | C | C | C | C |  |
| `-[Q nf:]` | rt2c-Os | C | W | C | P | G: `numberWithFloat_(NSNumber)` drops f; S: `numberWithFloat:?` |
| `-[P big:]` | rt2-O0 | C | C | C | P | S: stores right, `return ?` |
| `-[P pair:]` | rt2-O0 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2-O0 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2-O0 | C | C | C | C | S: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, with the two `objc_storeStrong` of the -O0 local: exact; the `mem64[local_38] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C; third pass: now also shows the three direct writes of the -O0 self slot, `mem64[local_18] = self` (`stur x0, [x29, #-0x8]` at 0xacc), `mem64[local_18] = 0` (`stur xzr, [x29, #-0x8]` at 0xadc, before the super send consumes self) and, after `self = [super init]`, `mem64[local_18] = self` (`stur x1, [x29, #-0x8]` at 0xb0c, x1 the send's result): all true and named, stays C |
| `-[P n] (synth)` | rt2-O0 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-O0 | C | C | C | C |  |
| `+[Q name]` | rt2-O0 | C | C | C | C | S: the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C |
| `+[Q selfName]` | rt2-O0 | C | C | C | C |  |
| `-[Q bigE:]` | rt2-O0 | C | W | C | P | G: sret buffer as first selector argument; S: `if (arg0 == 0) { memset(local_50, 0, 40) } else { [arg0 big:3] }`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xc7c), true |
| `-[Q superBigC:]` | rt2-O0 | C | C | C | P | S: `[super big:arg0]; return ?`; the `mem64[local_60] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Q pairB:]` | rt2-O0 | C | P | C | P | G: `extraout_x1`; S: `[arg0 pair:5]`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xd64), true |
| `-[Q vfmt:n:s:]` | rt2-O0 | C | W | C | C | G: drops d, n, s; S: `@"%f %ld %@", arg0, arg1, arg2`, exact; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_38] = 0` (`stur xzr, [x29, #-0x28]` at 0xde4), true, stays C |
| `-[Q many:b:c:d:e:f:]` | rt2-O0 | C | W | C | P | G: keeps only param_3; S: the arguments are `arg0, arg1, arg2, arg3, arg4, arg5, arg0, arg1, 0`, right against the stack stores; the six releases are still `objc_storeStrong(?, ?)` and the result `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of each -O0 strong local before its `objc_storeStrong`, `mem64[local_38] = 0`, `mem64[local_40] = 0`, `mem64[local_48] = 0`, `mem64[local_50] = 0`, `mem64[local_58] = 0`, `mem64[local_60] = 0` (`stur xzr, [x29, #-0x28]` at 0xe90, `stur xzr, [x29, #-0x30]` at 0xea4, `stur xzr, [x29, #-0x38]` at 0xeb8, `stur xzr, [x29, #-0x40]` at 0xecc, `stur xzr, [x29, #-0x48]` at 0xee0, `stur xzr, [x29, #-0x50]` at 0xef4), all true |
| `-[Q dbl:]` | rt2-O0 | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2-O0 | C | W | C | C | G: `setValue_forKey_(param_3)` drops value and key; S: receiver `arg0` in both sends; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x102c), true, stays C |
| `-[Q perf2:x:]` | rt2-O0 | C | C | C | C | S: `[arg0 performSelector:@selector(isEqual:) withObject:arg1]`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of each -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x18]` at 0x10fc, `stur xzr, [x29, #-0x20]` at 0x1110), all true, stays C |
| `-[Q future]` | rt2-O0 | C | W | C | P | G: `___isPlatformVersionAtLeast(1,99,0)` drops the fourth argument; S: result via `mem32[x29 - 0x4]`, `return ?` |
| `-[Q resp:]` | rt2-O0 | C | C | C | C |  |
| `-[Q make:]` | rt2-O0 | C | C | C | C |  |
| `-[Q nf:]` | rt2-O0 | C | C | C | P | S: `numberWithFloat:?` |
| `-[P big:]` | rt2c-O0 | C | C | C | P | S: stores right, `return ?` |
| `-[P pair:]` | rt2c-O0 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2c-O0 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2c-O0 | C | C | C | C | S: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, with the two `objc_storeStrong` of the -O0 local: exact; the `mem64[local_38] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C; third pass: now also shows the three direct writes of the -O0 self slot, `mem64[local_18] = self` (`stur x0, [x29, #-0x8]` at 0xa7c), `mem64[local_18] = 0` (`stur xzr, [x29, #-0x8]` at 0xa8c, before the super send consumes self) and, after `self = [super init]`, `mem64[local_18] = self` (`stur x1, [x29, #-0x8]` at 0xabc, x1 the send's result): all true and named, stays C |
| `-[P n] (synth)` | rt2c-O0 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-O0 | C | C | C | C |  |
| `+[Q name]` | rt2c-O0 | C | C | C | C | S: the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C |
| `+[Q selfName]` | rt2c-O0 | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-O0 | C | W | C | P | G: `objc_msgSend(auStack_50, param_3, big:, 3)`: sret buffer shown as the receiver; S: `if (arg0 == 0) { memset(local_50, 0, 40) } else { [arg0 big:3] }`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xc44), true |
| `-[Q superBigC:]` | rt2c-O0 | C | C | C | P | S: `[super big:arg0]; return ?`; the `mem64[local_60] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill |
| `-[Q pairB:]` | rt2c-O0 | C | P | C | P | G: `extraout_x1`; S: `[arg0 pair:5]`, `return ?`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xd38), true |
| `-[Q vfmt:n:s:]` | rt2c-O0 | C | W | C | C | G: drops d, n, s; S: `@"%f %ld %@", arg0, arg1, arg2`, exact; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_38] = 0` (`stur xzr, [x29, #-0x28]` at 0xdc4), true, stays C |
| `-[Q many:b:c:d:e:f:]` | rt2c-O0 | C | W | C | C | G: keeps only param_3; S: exact: `let r0 = [NSArray arrayWithObjects:arg0, arg1, arg2, arg3, arg4, arg5, arg0, arg1, 0]`, six `objc_storeStrong(local_NN, 0)`, `return r0`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of each -O0 strong local before its `objc_storeStrong`, `mem64[local_38] = 0`, `mem64[local_40] = 0`, `mem64[local_48] = 0`, `mem64[local_50] = 0`, `mem64[local_58] = 0`, `mem64[local_60] = 0` (`stur xzr, [x29, #-0x28]` at 0xe7c, `stur xzr, [x29, #-0x30]` at 0xe90, `stur xzr, [x29, #-0x38]` at 0xea4, `stur xzr, [x29, #-0x40]` at 0xeb8, `stur xzr, [x29, #-0x48]` at 0xecc, `stur xzr, [x29, #-0x50]` at 0xee0), all true, stays C |
| `-[Q dbl:]` | rt2c-O0 | C | W | C | P | G: `objc_msgSend(param_3 * 2.0, NSNumber, sel)`: the double shown as receiver; S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2c-O0 | C | W | C | C | G: `setValue_forKey_(param_3)` drops value and key; S: receiver `arg0` in both sends; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0x1030), true, stays C |
| `-[Q perf2:x:]` | rt2c-O0 | C | C | C | C | S: `[arg0 performSelector:@selector(isEqual:) withObject:arg1]`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of each -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0`, `mem64[local_30] = 0` (`stur xzr, [x29, #-0x18]` at 0x1124, `stur xzr, [x29, #-0x20]` at 0x1138), all true, stays C |
| `-[Q future]` | rt2c-O0 | C | W | C | P | G: `___isPlatformVersionAtLeast(1,99,0)` drops the fourth argument; S: result via `mem32[x29 - 0x4]`, `return ?` |
| `-[Q resp:]` | rt2c-O0 | C | C | C | C |  |
| `-[Q make:]` | rt2c-O0 | C | C | C | C |  |
| `-[Q nf:]` | rt2c-O0 | C | W | C | P | G: float shown as receiver; S: `numberWithFloat:?` |
| `-[L addInt:]` | rt3-O2 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_40f0`, S `0x40f0` |
| `-[L addDbl:]` | rt3-O2 | C | P | C | C | G constant object unresolved `&NSConstantDoubleNumber_4150`; S now `@(3.5)` (was `0x4150`) |
| `-[L addYes:]` | rt3-O2 | C | C | C | C | S: the argument now reads `@YES` (was `__kCFBooleanTrue`): the same object, the address of `__kCFBooleanTrue` |
| `-[L addChar:]` | rt3-O2 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4108`, S `0x4108` |
| `-[L addArr:]` | rt3-O2 | C | P | C | C | G `&NSConstantArray_4180` unresolved; S now `@[@"p", @"q"]` (was `0x4180`) |
| `-[L addDict:]` | rt3-O2 | C | P | C | C | G `&NSConstantDictionary_4198` unresolved; S now `@{@"k": @"v"}` (was `0x4198`) |
| `-[L addStr:]` | rt3-O2 | C | C | C | C |  |
| `-[L addUni:]` | rt3-O2 | C | W | C | C | UTF-16 @"héllo": G `&cf_h` (truncated at the first UTF-16 NUL byte); S now `@"héllo"` (was `@"h"`, W): cfstring 0x40a0 flags 0x7d0, length 5, units 68 00 e9 00 6c 00 6c 00 6f 00 |
| `-[L addEmpty:]` | rt3-O2 | C | P | C | C | G `&cf___`: empty CFString unresolved; S now `@""` (was raw `0x40c0`): cfstring 0x40c0 has length 0 |
| `-[L addNeg:]` | rt3-O2 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4120`, S `0x4120` |
| `-[L addLL:]` | rt3-O2 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4138`, S `0x4138` |
| `-[L addF:]` | rt3-O2 | C | P | C | P | constant object unresolved: G `&NSConstantFloatNumber_41c0`, S `0x41c0` |
| `-[L addInt:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_40f0`, S `0x40f0`; S receiver now `arg0` (was `?`); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xb2c), true |
| `-[L addDbl:]` | rt3-O0 | C | P | C | C | G constant object unresolved `&NSConstantDoubleNumber_4150`; S now `@(3.5)` (was `0x4150`), receiver `arg0`; S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xb8c), true, stays C |
| `-[L addYes:]` | rt3-O0 | C | C | C | C | S: now `[arg0 addObject:@YES]` (was `[? addObject:__kCFBooleanTrue]`, P): x2 is the address of `__kCFBooleanTrue`, the @YES object; S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xbec), true, stays C |
| `-[L addChar:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4108`, S `0x4108`; S receiver now `arg0` (was `?`); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xc4c), true |
| `-[L addArr:]` | rt3-O0 | C | P | C | C | G `&NSConstantArray_4180` unresolved; S now `@[@"p", @"q"]` (was `0x4180`), receiver `arg0`; S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xcac), true, stays C |
| `-[L addDict:]` | rt3-O0 | C | P | C | C | G `&NSConstantDictionary_4198` unresolved; S now `@{@"k": @"v"}` (was `0x4198`), receiver `arg0`; S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xd0c), true, stays C |
| `-[L addStr:]` | rt3-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xd6c), true, stays C |
| `-[L addUni:]` | rt3-O0 | C | W | C | C | UTF-16 @"héllo": G `&cf_h` (truncated); S `@"héllo"` byte-exact, receiver now `arg0` (was `?`, P); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xdcc), true, stays C |
| `-[L addEmpty:]` | rt3-O0 | C | P | C | C | G `&cf___`: empty CFString unresolved; S `@""`, receiver now `arg0` (was `?`, P); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills, stays C; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xe2c), true, stays C |
| `-[L addNeg:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4120`, S `0x4120`; S receiver now `arg0` (was `?`); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xe8c), true |
| `-[L addLL:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4138`, S `0x4138`; S receiver now `arg0` (was `?`); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xeec), true |
| `-[L addF:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantFloatNumber_41c0`, S `0x41c0`; S receiver now `arg0` (was `?`); S now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`str xzr, [sp, #0x18]` at 0xf4c), true |
| `-[S nulStr]` | rt4-O2 | C | P | C | C | UTF-16 @"a\0b": G `return 0x4000` (raw); S now `return @"a\0b"` (was `@"a"`, W): length 3, units 61 00 00 00 62 00 |
| `-[S cjk]` | rt4-O2 | C | P | C | C | UTF-16 @"日本": G `return 0x4020` (raw); S now `return @"日本"` (was `0x4020`): length 2, units e5 65 2c 67 = U+65E5 U+672C |
| `-[S ete]` | rt4-O2 | C | P | C | C | UTF-16 @"été": G `return 0x4040` (raw); S now `return @"été"` (was `0x4040`): length 3, units e9 00 74 00 e9 00 |
| `-[S plain]` | rt4-O2 | C | P | C | C | G: `return 0x4060` |
| `-[S eq:]` | rt4-O2 | C | P | C | C | argument @"été": G `&cf__` unresolved; S now `[arg0 isEqualToString:@"été"]` (was `0x4040`), same cfstring as ete |
| `-[T takeL3:]` | rt5-O2 | C | C | C | D | G: `param_3->field2_0x10` through the indirect pointer; S: `return ?` |
| `-[T takeR4:]` | rt5-O2 | C | C | C | D | G: `param_3.field2_0x10` (w in d2); S: `return ?` |
| `-[T hello]` | rt5-O2 | C | C | C | C |  |
| `-[T frame] (synth)` | rt5-O2 | C | C | C | P | S: `objc_copyStruct(local_30, &self->_frame, 32, 1, 0)` then `return ?` |
| `-[T setFrame:] (synth)` | rt5-O2 | C | C | C | P | S: shows `mem64[local_30] = d0; mem64[local_30 + 0x8] = d1` before the copy; d2, d3 are now covered by `// 1 store not shown and not explained` (`stp d2, d3, [sp, #0x10]`) |
| `-[T(Cat) description]` | rt5-O2 | C | C | C | C | S: `let r0 = [super description]`, `return r0`; the objc_super pair `mem64[local_20] = self; mem64[local_20 + 0x8] = x8` is no longer printed |
| `-[U callL3:]` | rt5-O2 | C | P | C | P | G: {1,2} as `_DAT_00000e40`/`_UNK_00000e48` constant-pool refs; S: `mem128[local_30] = (1, 2)`, `takeL3:?`; now headed `// 1 store not shown and not explained`: the third word, 3 (`str x8, [sp, #0x10]`) |
| `-[U callR4:]` | rt5-O2 | C | P | C | P | G: 1.0..4.0 as integer bit patterns `0x3ff0000000000000`.., `return extraout_d0`; S: `takeR4:?` |
| `-[U weakBlock]` | rt5-O2 | C | W | C | C | G: `return (ID)&local_50`, a stack block address: drops objc_retainBlock; S: `mem64[local_50] = &_NSConcreteStackBlock`, `objc_copyWeak`, `let r0 = objc_retainBlock(block(__14-[U weakBlock]_block_invoke))`, `return r0`; now headed `// 2 stores not shown and not explained`: the block header's flags word (`str d0, [sp, #0x8]`) and its invoke and descriptor pair, the header `block(…)` stands for and the 2026-12-08 scoring accepted hidden, stays C |
| `___14-[U weakBlock]_block_invoke` | rt5-O2 | W | W | D | C | G: `hello(*(ID *)(param_1 + 0x20))` drops objc_loadWeakRetained, and `return 0` on a void block; S: no signature, body exact |
| `-[U byName]` | rt5-O2 | C | C | C | C |  |
| `-[U superLen]` | rt5-O2 | C | C | C | C | S: the objc_super pair `mem64[local_30] = self; mem64[local_30 + 0x8] = x8` is no longer printed, so the raw class word is gone: `[super description]` then `[r0 length]`, `return r1`, exact (was P) |
| `-[T takeL3:]` | rt5-O0 | C | C | C | D | G: `param_3->field2_0x10` through the indirect pointer; S: `return ?` |
| `-[T takeR4:]` | rt5-O0 | C | C | C | D | G: `param_3.field2_0x10` (w in d2); S: `return ?` |
| `-[T hello]` | rt5-O0 | C | C | C | C |  |
| `-[T frame] (synth)` | rt5-O0 | C | C | C | P | S: `objc_copyStruct(local_30, &self->_frame, 32, 1, 0)` then `return ?` |
| `-[T setFrame:] (synth)` | rt5-O0 | C | C | C | P | S: shows the d0 spill `mem64[local_30] = d0` before the copy; d1, d2, d3 are now covered by `// 3 stores not shown and not explained` (`str d1`/`d2`/`d3` to [sp, #0x18..0x28]) |
| `-[T(Cat) description]` | rt5-O0 | C | C | C | C | S: `return [super description]`; the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C |
| `-[U callL3:]` | rt5-O0 | C | P | C | P | G: constant-pool refs; S: `mem128[local_60] = (1, 2)`, `[arg0 takeL3:?]`; now headed `// 3 stores not shown and not explained`: the self and _cmd spills and the third word of the L3 copy (`str x8, [sp, #0x30]`); third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xb88), true |
| `-[U callR4:]` | rt5-O0 | C | P | C | P | G: `_DAT_00001168`.. constant-pool refs, `extraout_d0`; S: `[arg0 takeR4:?]`; now headed `// 2 stores not shown and not explained`: the self and _cmd spills; third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_28] = 0` (`stur xzr, [x29, #-0x18]` at 0xc18), true |
| `-[U weakBlock]` | rt5-O0 | C | W | C | C | G: `return (ID)&local_50`, a stack block address: drops objc_retainBlock; S: `mem64[local_50] = &_NSConcreteStackBlock`, `objc_copyWeak`, `let r0 = objc_retainBlock(block(__14-[U weakBlock]_block_invoke))`, `return r0`; now headed `// 5 stores not shown and not explained`: the _cmd spill and the block header's flags, reserved, invoke and descriptor words, the header `block(…)` stands for and the 2026-12-08 scoring accepted hidden, stays C |
| `___14-[U weakBlock]_block_invoke` | rt5-O0 | C | W | D | P | G: drops objc_loadWeakRetained; S: no signature; headed `// 2 stores not shown and not explained`: two spills of the block argument x0; third pass: now opens with `mem64[local_28] = x0`, the store of the `objc_loadWeakRetained` result to the strong local (`str x0, [sp, #0x18]` at 0xd38, after the `bl` at 0xd28): a true store with a raw register for its value, an unresolved piece, and it is printed before the statement that holds the call whose result it stores; the send and the `objc_storeStrong(local_28, 0)` are right (was C, now P) At 6b883577 the stored value prints `?` in place of the raw register (`mem64[local_N] = ?`): still an unresolved piece, and it no longer reads as the entry value; score unchanged. |
| `-[U byName]` | rt5-O0 | C | C | C | C |  |
| `-[U superLen]` | rt5-O0 | C | C | C | C | S: the `mem64[local_30] = self` line is gone and the body is headed `// 1 store not shown and not explained`, the _cmd spill, stays C |
