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
| `-[Kid value]` | rt1-O2 | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1-O2 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Kid fmt:s:]` | rt1-O2 | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1-O2 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-O2 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1-O2 | C | C | C | C |  |
| `-[Kid weakHash]` | rt1-O2 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid pool]` | rt1-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1-O2 | C | C | C | C |  |
| `-[Kid news]` | rt1-O2 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid resp:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid cls:]` | rt1-O2 | C | C | C | C |  |
| `-[Kid sum:]` | rt1-O2 | C | C | C | P | G: full sum loop; S: `[… integerValue]` (receiver unresolved, was spelled `?`), accumulator lost, `return ?` |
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
| `-[Kid setAname:] (synth)` | rt1-O2 | C | W | C | W | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0` |
| `-[Kid delegate] (synth)` | rt1-O2 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-O2 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1-Os | C | C | C | C |  |
| `-[Base rect]` | rt1-Os | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1-Os | C | C | C | C |  |
| `+[Kid initialize]` | rt1-Os | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1-Os | C | C | C | C |  |
| `-[Kid value]` | rt1-Os | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1-Os | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Kid fmt:s:]` | rt1-Os | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1-Os | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-Os | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1-Os | C | C | C | C |  |
| `-[Kid weakHash]` | rt1-Os | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1-Os | C | C | C | C |  |
| `-[Kid pool]` | rt1-Os | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1-Os | C | C | C | C |  |
| `-[Kid news]` | rt1-Os | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-Os | C | C | C | C |  |
| `-[Kid resp:]` | rt1-Os | C | C | C | C |  |
| `-[Kid cls:]` | rt1-Os | C | C | C | C |  |
| `-[Kid sum:]` | rt1-Os | C | C | C | P | G: full sum loop; S: `[… integerValue]` (receiver unresolved, was spelled `?`), accumulator lost, `return ?` |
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
| `-[Kid setAname:] (synth)` | rt1-Os | C | W | C | W | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0` |
| `-[Kid delegate] (synth)` | rt1-Os | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-Os | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-O2 | C | C | C | C |  |
| `-[Base rect]` | rt1c-O2 | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1c-O2 | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-O2 | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid value]` | rt1c-O2 | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1c-O2 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1c-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Kid fmt:s:]` | rt1c-O2 | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1c-O2 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-O2 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid weakHash]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid pool]` | rt1c-O2 | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid news]` | rt1c-O2 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid resp:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid cls:]` | rt1c-O2 | C | C | C | C |  |
| `-[Kid sum:]` | rt1c-O2 | C | C | C | P | G: full sum loop; S: `[? integerValue]`, accumulator lost, `return ?` |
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
| `-[Kid setAname:] (synth)` | rt1c-O2 | C | W | C | W | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0` |
| `-[Kid delegate] (synth)` | rt1c-O2 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-O2 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-Os | C | C | C | C |  |
| `-[Base rect]` | rt1c-Os | C | C | C | D | S: `return ?` for the {1,2,3,4} HFA |
| `-[Base scale]` | rt1c-Os | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-Os | C | C | C | P | S: `if (x19 == [Kid class])`, self left as raw x19 |
| `+[Kid load]` | rt1c-Os | C | C | C | C |  |
| `-[Kid value]` | rt1c-Os | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1c-Os | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1c-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Kid fmt:s:]` | rt1c-Os | C | W | C | C | G: `stringWithFormat_(NSString,&cf__d___)` drops the variadic n and s |
| `-[Kid locked:]` | rt1c-Os | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-Os | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?` |
| `-[Kid thrower]` | rt1c-Os | C | C | C | C |  |
| `-[Kid weakHash]` | rt1c-Os | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid pool]` | rt1c-Os | C | W | C | C | G: `arrayWithObjects_(NSArray,&cf_a)` drops @"b", nil; S: now shows `let r0 = objc_autoreleasePoolPush()` … `objc_autoreleasePoolPop(r0)` around the sends and `return r2` (the count); matches the asm (push result in x19 to pop, count in x21 returned). Was W for the hidden pool |
| `-[Kid allocs]` | rt1c-Os | C | C | C | C |  |
| `-[Kid news]` | rt1c-Os | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid resp:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid cls:]` | rt1c-Os | C | C | C | C |  |
| `-[Kid sum:]` | rt1c-Os | C | C | C | P | G: full sum loop; S: `[? integerValue]`, accumulator lost, `return ?` |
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
| `-[Kid setAname:] (synth)` | rt1c-Os | C | W | C | W | binary tail-calls objc_setProperty_atomic(self,_cmd,v,8); G: `*(param_1+8) = param_3`; S: `self->_aname = arg0` |
| `-[Kid delegate] (synth)` | rt1c-Os | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-Os | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1-O0 | C | C | C | C |  |
| `-[Base rect]` | rt1-O0 | C | P | C | D | G: fields from `_DAT_000020b8`.. constant-pool loads, not values; S: `return ?` |
| `-[Base scale]` | rt1-O0 | C | C | C | C |  |
| `+[Kid initialize]` | rt1-O0 | C | C | C | P | S: now shows the `[Kid class]` call (objc_opt_class) before the test; `if (x8 == 0)` (x8 = self - [Kid class]) is still a raw register |
| `+[Kid load]` | rt1-O0 | C | C | C | C |  |
| `-[Kid value]` | rt1-O0 | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1-O0 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1-O0 | C | C | C | C |  |
| `+[Kid fmt:s:]` | rt1-O0 | C | W | C | C | G: drops n, s; S: now `stringWithFormat:@"%d-%@", (arg0 & 0xffffffff), arg1` (was `?, ?`, P): the two variadic stack words are w2 zero-extended and the strong local holding s |
| `-[Kid locked:]` | rt1-O0 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1-O0 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?`; the try send is now `[arg0 description]` (receiver was `?`) |
| `-[Kid thrower]` | rt1-O0 | C | C | C | C |  |
| `-[Kid weakHash]` | rt1-O0 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1-O0 | C | W | C | C | G: `length(IStack_30)` reads the weak slot directly, drops objc_loadWeakRetained; S: now `objc_initWeak(local_30, arg0)` (was `?`, P), the body the O2 rows score C |
| `-[Kid pool]` | rt1-O0 | C | W | C | P | G: drops @"b", nil; S: now shows `objc_autoreleasePoolPush()` and `objc_autoreleasePoolPop(?)` (was hidden, W); pop argument, storeStrong operands and the result still `?` |
| `-[Kid allocs]` | rt1-O0 | C | C | C | C |  |
| `-[Kid news]` | rt1-O0 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid resp:]` | rt1-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid cls:]` | rt1-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid sum:]` | rt1-O0 | C | W | C | P | G: `_objc_enumerationMutation(*local_100 - lVar2, self)` invents a first argument; S: the enumeration receiver and the `objc_enumerationMutation` argument are now `arg0` (were `?`); `[… integerValue]` (receiver unresolved), `return ?` |
| `-[Kid avail]` | rt1-O0 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1-O0 | C | C | C | C | S: now `objc_setAssociatedObject(self, 0x83b8, arg0, 1)` (was `?, 0x83b8, ?, 1`, P), the render the O2 rows score C |
| `-[Kid getAssoc]` | rt1-O0 | C | C | C | C |  |
| `-[Kid perf:]` | rt1-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid arr]` | rt1-O0 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1-O0 | C | C | C | P | S: objects/keys buffers passed as `local_30`/`local_38`, @"k" and v stores not shown |
| `-[Kid boxed:]` | rt1-O0 | C | C | C | C |  |
| `+[Kid shared]` | rt1-O0 | C | W | C | P | G: `_dispatch_once(_shared_once + 1, &_shared_once, &block)` invents a first argument; S: now `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (block was raw `0x4020`), the once token still a raw address; `if (x8 != 0)`, `return ?` |
| `___13+[Kid shared]_block_invoke` | rt1-O0 | C | C | D | P | S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x8` |
| `-[Kid fl:]` | rt1-O0 | C | P | C | C | G: `extraout_s0`; S: receiver now `arg0` (was `?`, P) |
| `-[Kid rectW:]` | rt1-O0 | C | P | C | P | G: `return in_d2`; S: receiver now `arg0` (was `?`), `return ?` |
| `-[Kid aname] (synth)` | rt1-O0 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1-O0 | C | W | C | P | G: plain store; S: `objc_setProperty_atomic(self, ?, arg0, 8)` |
| `-[Kid delegate] (synth)` | rt1-O0 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1-O0 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[Base value]` | rt1c-O0 | C | C | C | C |  |
| `-[Base rect]` | rt1c-O0 | C | P | C | D | G: fields from `_DAT_000020b8`.. constant-pool loads, not values; S: `return ?` |
| `-[Base scale]` | rt1c-O0 | C | C | C | C |  |
| `+[Kid initialize]` | rt1c-O0 | C | C | C | P | S: now shows the `[Kid class]` call (objc_opt_class) before the test; `if (x8 == 0)` (x8 = self - [Kid class]) is still a raw register |
| `+[Kid load]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid value]` | rt1c-O0 | C | C | C | P | S: `[super value]` then `return (? + 1)` |
| `-[Kid rect]` | rt1c-O0 | C | C | C | P | S: `[super rect]; return ?`, doubling of x lost to `?` |
| `-[Kid scale]` | rt1c-O0 | C | C | C | C |  |
| `+[Kid fmt:s:]` | rt1c-O0 | C | W | C | C | G: drops n, s; S: now `stringWithFormat:@"%d-%@", (arg0 & 0xffffffff), arg1` (was `?, ?`, P): the two variadic stack words are w2 zero-extended and the strong local holding s |
| `-[Kid locked:]` | rt1c-O0 | C | W | C | P | G: `_objc_sync_enter()` with no argument (self is passed); S: `mem32[arg0] = w8`, `return ?` |
| `-[Kid tryit:flag:]` | rt1c-O0 | C | W | C | P | G: catch/finally landing pads omitted, no @"caught" path; S: handlers shown, return value `?`; the try send is now `[arg0 description]` (receiver was `?`) |
| `-[Kid thrower]` | rt1c-O0 | C | W | C | C | G: classic msgSend pointer `PTR__objc_msgSend` passed as an extra send argument |
| `-[Kid weakHash]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid weakLocal:]` | rt1c-O0 | C | W | C | C | G: `length(IStack_30)` reads the weak slot directly, drops objc_loadWeakRetained; S: now `objc_initWeak(local_30, arg0)` (was `?`, P), the body the O2 rows score C |
| `-[Kid pool]` | rt1c-O0 | C | W | C | C | G: drops @"b", nil; S: now `let r2 = [r1 count]` … `objc_autoreleasePoolPop(r0)`, `return r2` (the count was unbound and the result `return ?`, P): the count is kept in [x29-0x18] across the pop and returned |
| `-[Kid allocs]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid news]` | rt1c-O0 | C | C | C | C | S: now `return [NSMutableDictionary new]` for `bl _objc_opt_new` (was `[[… alloc] init]`, W) |
| `-[Kid isStr:]` | rt1c-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid resp:]` | rt1c-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid cls:]` | rt1c-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid sum:]` | rt1c-O0 | C | W | C | P | G: `_objc_enumerationMutation(*local_100 - lVar2, self)` invents a first argument; S: the enumeration receiver and the `objc_enumerationMutation` argument are now `arg0` (were `?`); `[? integerValue]`, `return ?` |
| `-[Kid avail]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid assoc:]` | rt1c-O0 | C | C | C | C | S: now `objc_setAssociatedObject(self, 0x83b8, arg0, 1)` (was `?, 0x83b8, ?, 1`, P), the render the O2 rows score C |
| `-[Kid getAssoc]` | rt1c-O0 | C | C | C | C |  |
| `-[Kid perf:]` | rt1c-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid arr]` | rt1c-O0 | C | P | C | P | both `return 0x41a8`: constant NSArray left as a raw address |
| `-[Kid dict:]` | rt1c-O0 | C | W | C | P | G: extra `PTR__objc_msgSend` argument; S: buffers opaque |
| `-[Kid boxed:]` | rt1c-O0 | C | W | C | C | G: extra `PTR__objc_msgSend` argument |
| `+[Kid shared]` | rt1c-O0 | C | W | C | P | G: `_dispatch_once(_shared_once + 1, &_shared_once, &block)` invents a first argument; S: now `dispatch_once(0x83c8, block(__13+[Kid shared]_block_invoke))` (block was raw `0x4020`), the once token still a raw address; `if (x8 != 0)`, `return ?` |
| `___13+[Kid shared]_block_invoke` | rt1c-O0 | C | C | D | P | S: no signature; now `[NSObject new]` (objc_opt_new, was alloc/init, W), the store of its result still raw `mem64[0x8000 + 0x3c0] = x8` |
| `-[Kid fl:]` | rt1c-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[Kid rectW:]` | rt1c-O0 | C | P | C | P | G: `return in_d2`; S: receiver now `arg0` (was `?`), `return ?` |
| `-[Kid aname] (synth)` | rt1c-O0 | C | W | C | P | G: `return *(ID *)(param_1 + 8)` but the binary tail-calls objc_getProperty(self,_cmd,8,1); S: `objc_getProperty(self, ?, 8, 1)` |
| `-[Kid setAname:] (synth)` | rt1c-O0 | C | W | C | P | G: plain store; S: `objc_setProperty_atomic(self, ?, arg0, 8)` |
| `-[Kid delegate] (synth)` | rt1c-O0 | C | W | C | C | G: plain load, drops objc_loadWeakRetained |
| `-[Kid setDelegate:] (synth)` | rt1c-O0 | C | W | C | C | G: plain store, drops objc_storeWeak |
| `-[P big:]` | rt2-O2 | C | P | C | P | G: k+`_DAT_00001880`.. constant-pool refs, not 1..4; S: `mem128[&result+0x8] = q1` |
| `-[P pair:]` | rt2-O2 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2-O2 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `-[P n] (synth)` | rt2-O2 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-O2 | C | C | C | C |  |
| `+[Q name]` | rt2-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Q selfName]` | rt2-O2 | D | W | C | C | G: function not emitted (single `b _objc_msgSend$name`) |
| `-[Q bigE:]` | rt2-O2 | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2-O2 | C | C | C | P | S: `[super big:arg0]; return ?` |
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
| `-[P initWithN:]` | rt2-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `-[P n] (synth)` | rt2-Os | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-Os | C | C | C | C |  |
| `+[Q name]` | rt2-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Q selfName]` | rt2-Os | D | W | C | C | G: function not emitted (single `b _objc_msgSend$name`) |
| `-[Q bigE:]` | rt2-Os | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2-Os | C | C | C | P | S: `[super big:arg0]; return ?` |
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
| `-[P initWithN:]` | rt2c-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `-[P n] (synth)` | rt2c-O2 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-O2 | C | C | C | C |  |
| `+[Q name]` | rt2c-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Q selfName]` | rt2c-O2 | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-O2 | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2c-O2 | C | C | C | P | S: `[super big:arg0]; return ?` |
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
| `-[P initWithN:]` | rt2c-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `-[P n] (synth)` | rt2c-Os | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-Os | C | C | C | C |  |
| `+[Q name]` | rt2c-Os | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `+[Q selfName]` | rt2c-Os | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-Os | C | W | C | P | G: `big_(param_3, auStack_38, 3)`: x8 sret buffer shown as the first selector argument; S: `[arg0 big:3]; return ?` |
| `-[Q superBigC:]` | rt2c-Os | C | C | C | P | S: `[super big:arg0]; return ?` |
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
| `-[P initWithN:]` | rt2-O0 | C | C | C | C | S: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, with the two `objc_storeStrong` of the -O0 local: exact (the guard was raw `x0 != 0`) |
| `-[P n] (synth)` | rt2-O0 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2-O0 | C | C | C | C |  |
| `+[Q name]` | rt2-O0 | C | C | C | C |  |
| `+[Q selfName]` | rt2-O0 | C | C | C | C |  |
| `-[Q bigE:]` | rt2-O0 | C | W | C | P | G: sret buffer as first selector argument; S: `[arg0 big:3]` (receiver was `?`), `if (x8 == 0)`, `return ?` |
| `-[Q superBigC:]` | rt2-O0 | C | C | C | P | S: `[super big:arg0]; return ?` |
| `-[Q pairB:]` | rt2-O0 | C | P | C | P | G: `extraout_x1`; S: receiver now `arg0` (was `?`), `return ?` |
| `-[Q vfmt:n:s:]` | rt2-O0 | C | W | C | C | G: drops d, n, s; S: now `@"%f %ld %@", arg0, arg1, arg2` (was `?, ?, ?`, P): the three variadic stack words are d0, x2 and the strong local holding s |
| `-[Q many:b:c:d:e:f:]` | rt2-O0 | C | W | C | P | G: keeps only param_3; S: the arguments are now `arg0, arg1, arg2, arg3, arg4, arg5, arg0, arg1, 0` (were `?`), right against the stack stores; the six releases are still `objc_storeStrong(?, ?)` and the result `return ?` |
| `-[Q dbl:]` | rt2-O0 | C | C | C | P | S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2-O0 | C | W | C | C | G: `setValue_forKey_(param_3)` drops value and key; S: receiver now `arg0` in both sends (was `?`, P) |
| `-[Q perf2:x:]` | rt2-O0 | C | C | C | C | S: now `[arg0 performSelector:@selector(isEqual:) withObject:arg1]` (receiver and object were `?`, P) |
| `-[Q future]` | rt2-O0 | C | W | C | P | G: `___isPlatformVersionAtLeast(1,99,0)` drops the fourth argument; S: result via `mem32[x29 - 0x4]`, `return ?` |
| `-[Q resp:]` | rt2-O0 | C | C | C | C |  |
| `-[Q make:]` | rt2-O0 | C | C | C | C |  |
| `-[Q nf:]` | rt2-O0 | C | C | C | P | S: `numberWithFloat:?` |
| `-[P big:]` | rt2c-O0 | C | C | C | P | S: stores right, `return ?` |
| `-[P pair:]` | rt2c-O0 | C | C | C | D | S: `return ?` |
| `+[P name]` | rt2c-O0 | C | P | C | C | G: `return 0x4000` (cfstring address) |
| `-[P initWithN:]` | rt2c-O0 | C | C | C | C | S: `self = [super init]`, `if (self != 0) { self->_n = arg0 }`, `return self`, with the two `objc_storeStrong` of the -O0 local: exact (the guard was raw `x0 != 0`) |
| `-[P n] (synth)` | rt2c-O0 | C | C | C | C |  |
| `-[P setN:] (synth)` | rt2c-O0 | C | C | C | C |  |
| `+[Q name]` | rt2c-O0 | C | C | C | C |  |
| `+[Q selfName]` | rt2c-O0 | C | C | C | C |  |
| `-[Q bigE:]` | rt2c-O0 | C | W | C | P | G: `objc_msgSend(auStack_50, param_3, big:, 3)`: sret buffer shown as the receiver; S: `[arg0 big:3]` (receiver was `?`), `if (x8 == 0)`, `return ?` |
| `-[Q superBigC:]` | rt2c-O0 | C | C | C | P | S: `[super big:arg0]; return ?` |
| `-[Q pairB:]` | rt2c-O0 | C | P | C | P | G: `extraout_x1`; S: receiver now `arg0` (was `?`), `return ?` |
| `-[Q vfmt:n:s:]` | rt2c-O0 | C | W | C | C | G: drops d, n, s; S: now `@"%f %ld %@", arg0, arg1, arg2` (was `?, ?, ?`, P): the three variadic stack words are d0, x2 and the strong local holding s |
| `-[Q many:b:c:d:e:f:]` | rt2c-O0 | C | W | C | C | G: keeps only param_3; S: now exact (was P): `let r0 = [NSArray arrayWithObjects:arg0, arg1, arg2, arg3, arg4, arg5, arg0, arg1, 0]`, six `objc_storeStrong(local_NN, 0)`, `return r0` |
| `-[Q dbl:]` | rt2c-O0 | C | W | C | P | G: `objc_msgSend(param_3 * 2.0, NSNumber, sel)`: the double shown as receiver; S: `numberWithDouble:?` |
| `-[Q kvc:n:]` | rt2c-O0 | C | W | C | C | G: `setValue_forKey_(param_3)` drops value and key; S: receiver now `arg0` in both sends (was `?`, P) |
| `-[Q perf2:x:]` | rt2c-O0 | C | C | C | C | S: now `[arg0 performSelector:@selector(isEqual:) withObject:arg1]` (receiver and object were `?`, P) |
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
| `-[L addInt:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_40f0`, S `0x40f0`; S receiver now `arg0` (was `?`) |
| `-[L addDbl:]` | rt3-O0 | C | P | C | C | G constant object unresolved `&NSConstantDoubleNumber_4150`; S now `@(3.5)` (was `0x4150`), receiver `arg0` |
| `-[L addYes:]` | rt3-O0 | C | C | C | C | S: now `[arg0 addObject:@YES]` (was `[? addObject:__kCFBooleanTrue]`, P): x2 is the address of `__kCFBooleanTrue`, the @YES object |
| `-[L addChar:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4108`, S `0x4108`; S receiver now `arg0` (was `?`) |
| `-[L addArr:]` | rt3-O0 | C | P | C | C | G `&NSConstantArray_4180` unresolved; S now `@[@"p", @"q"]` (was `0x4180`), receiver `arg0` |
| `-[L addDict:]` | rt3-O0 | C | P | C | C | G `&NSConstantDictionary_4198` unresolved; S now `@{@"k": @"v"}` (was `0x4198`), receiver `arg0` |
| `-[L addStr:]` | rt3-O0 | C | C | C | C | S: receiver now `arg0` (was `?`, P) |
| `-[L addUni:]` | rt3-O0 | C | W | C | C | UTF-16 @"héllo": G `&cf_h` (truncated); S `@"héllo"` byte-exact, receiver now `arg0` (was `?`, P) |
| `-[L addEmpty:]` | rt3-O0 | C | P | C | C | G `&cf___`: empty CFString unresolved; S `@""`, receiver now `arg0` (was `?`, P) |
| `-[L addNeg:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4120`, S `0x4120`; S receiver now `arg0` (was `?`) |
| `-[L addLL:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantIntegerNumber_4138`, S `0x4138`; S receiver now `arg0` (was `?`) |
| `-[L addF:]` | rt3-O0 | C | P | C | P | constant object unresolved: G `&NSConstantFloatNumber_41c0`, S `0x41c0`; S receiver now `arg0` (was `?`) |
| `-[S nulStr]` | rt4-O2 | C | P | C | C | UTF-16 @"a\0b": G `return 0x4000` (raw); S now `return @"a\0b"` (was `@"a"`, W): length 3, units 61 00 00 00 62 00 |
| `-[S cjk]` | rt4-O2 | C | P | C | C | UTF-16 @"日本": G `return 0x4020` (raw); S now `return @"日本"` (was `0x4020`): length 2, units e5 65 2c 67 = U+65E5 U+672C |
| `-[S ete]` | rt4-O2 | C | P | C | C | UTF-16 @"été": G `return 0x4040` (raw); S now `return @"été"` (was `0x4040`): length 3, units e9 00 74 00 e9 00 |
| `-[S plain]` | rt4-O2 | C | P | C | C | G: `return 0x4060` |
| `-[S eq:]` | rt4-O2 | C | P | C | C | argument @"été": G `&cf__` unresolved; S now `[arg0 isEqualToString:@"été"]` (was `0x4040`), same cfstring as ete |
| `-[T takeL3:]` | rt5-O2 | C | C | C | D | G: `param_3->field2_0x10` through the indirect pointer; S: `return ?` |
| `-[T takeR4:]` | rt5-O2 | C | C | C | D | G: `param_3.field2_0x10` (w in d2); S: `return ?` |
| `-[T hello]` | rt5-O2 | C | C | C | C |  |
| `-[T frame] (synth)` | rt5-O2 | C | C | C | P | S: `objc_copyStruct(local_30, &self->_frame, 32, 1, 0)` then `return ?` |
| `-[T setFrame:] (synth)` | rt5-O2 | C | C | C | P | S: now shows the d0 (and at -O2 d1) spill to `local_30` before the copy; d2, d3 still not shown |
| `-[T(Cat) description]` | rt5-O2 | C | C | C | C |  |
| `-[U callL3:]` | rt5-O2 | C | P | C | P | G: {1,2} as `_DAT_00000e40`/`_UNK_00000e48` constant-pool refs; S: `takeL3:?` |
| `-[U callR4:]` | rt5-O2 | C | P | C | P | G: 1.0..4.0 as integer bit patterns `0x3ff0000000000000`.., `return extraout_d0`; S: `takeR4:?` |
| `-[U weakBlock]` | rt5-O2 | C | W | C | C | G: `return (ID)&local_50`, a stack block address: drops objc_retainBlock; S: now `let r0 = objc_retainBlock(local_50)` … `return r0` (was hidden and `return ?`), right against the asm; the block literal is still only the raw slot `local_50` (invoke function not named), so P stays; S now retains `block(__14-[U weakBlock]_block_invoke)`, the invoke its stack block header holds |
| `___14-[U weakBlock]_block_invoke` | rt5-O2 | W | W | D | C | G: `hello(*(ID *)(param_1 + 0x20))` drops objc_loadWeakRetained, and `return 0` on a void block; S: no signature, body exact |
| `-[U byName]` | rt5-O2 | C | C | C | C |  |
| `-[U superLen]` | rt5-O2 | C | C | C | P | S: now prints the objc_super pair before the send, `mem64[local] = self; mem64[local + 0x8] = x8`: true, but the class word is a raw register |
| `-[T takeL3:]` | rt5-O0 | C | C | C | D | G: `param_3->field2_0x10` through the indirect pointer; S: `return ?` |
| `-[T takeR4:]` | rt5-O0 | C | C | C | D | G: `param_3.field2_0x10` (w in d2); S: `return ?` |
| `-[T hello]` | rt5-O0 | C | C | C | C |  |
| `-[T frame] (synth)` | rt5-O0 | C | C | C | P | S: `objc_copyStruct(local_30, &self->_frame, 32, 1, 0)` then `return ?` |
| `-[T setFrame:] (synth)` | rt5-O0 | C | C | C | P | S: now shows the d0 (and at -O2 d1) spill to `local_30` before the copy; d2, d3 still not shown |
| `-[T(Cat) description]` | rt5-O0 | C | C | C | C |  |
| `-[U callL3:]` | rt5-O0 | C | P | C | P | G: constant-pool refs; S: `[arg0 takeL3:?]` (receiver was `?`) |
| `-[U callR4:]` | rt5-O0 | C | P | C | P | G: `_DAT_00001168`.. constant-pool refs, `extraout_d0`; S: `[arg0 takeR4:?]` (receiver was `?`) |
| `-[U weakBlock]` | rt5-O0 | C | W | C | C | G: `return (ID)&local_50`, a stack block address: drops objc_retainBlock; S: now `let r0 = objc_retainBlock(local_50)` … `return r0` (was hidden and `return ?`), right against the asm; the block literal is still only the raw slot `local_50` (invoke function not named), so P stays; S now retains `block(__14-[U weakBlock]_block_invoke)`, the invoke its stack block header holds |
| `___14-[U weakBlock]_block_invoke` | rt5-O0 | C | W | D | C | G: drops objc_loadWeakRetained; S: no signature, body exact |
| `-[U byName]` | rt5-O0 | C | C | C | C |  |
| `-[U superLen]` | rt5-O0 | C | C | C | C |  |
