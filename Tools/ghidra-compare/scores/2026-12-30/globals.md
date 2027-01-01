# Globals area: Ghidra 12.2 vs swiftdc (`disasm --structured`)

Scope: 13 builds from five fixtures: cglob.c, cglob2.c and cglob3.m at -O0/-O2/-Os, sglob.swift at -Onone/-O/-Osize, and libext.dylib. Every user-written function in every build is scored: 151 function-builds. libext (extdef.c) defines data only. Both tools correctly report no functions for it, so it gets no rows. Skipped as compiler-generated: addressors, one-time initializers, synthesized getters/setters/modify/init, the `merged bumpCount` helper, OUTLINED_FUNCTION_*, value witnesses and metadata accessors. The static `helper` in cglob.c is user code, so it is scored where it survives (-O0). Ground truth: the fixture comments, plus `llvm-objdump -d`, `nm -m` and `dyld_info -fixups` for every build. -O2 and -Os produce byte-identical text for cglob, cglob2 and cglob3, and both tools emit identical output for those pairs.

Rules, applied identically to both tools. They match the frames scoring (ghidra/scores/frames.md):

- Ghidra's interface is the decompiled prototype; an `in_x0`/`unaff_*` parameter counts as DECLINED. `undefined4`/`undefined8` with a value shown counts as typed. swiftdc C output has no prototype, so its interface comes from the `argN` it uses and the `return` it prints. Swift functions take the demangled header, for both tools.
- A raw address for a global, such as `DAT_00008010`, `0x7c8` or `mem32[0x8000]`, or a raw register value (`w0`, `x8`, `unaff_x19`, `in_x0`), is a declined piece and makes the body PARTIAL. A named global through its GOT slot (`PTR__extVal_00004080`) is a correct identity.
- **`W*`** marks a swiftdc cell that is WRONG only because a value-returning function renders a bare `return`, or no return at all, with the value silently absent. It counts as WRONG in the main totals. The alternative totals read it as a decline: interface DECLINED, body PARTIAL.
- 2026-11-13b re-score, swiftdc columns only (RUBRIC.md addendum). `return // x0 = <value>` states what x0 holds and claims no result: the interface result is DECLINED, and the commented value is scored as the shown result value in the body. A value-returning function that still shows a bare `return` on any path, or no value, stays `W*`. Only rows whose function text changed between the two swiftdc renders were re-scored.
- swiftdc's leaf placeholder `// no non-runtime calls (leaf / pure computation)`, spelled `// no statement recovered from N instructions` from revision c2d82b6, makes no claim about the body, so it is DECLINED on both axes. It does not count as WRONG.
- A misattributed value is WRONG: a value shown as another call's "return", or a parameter dereferenced as if it were a global's address. A call shown without an argument the binary passes, with no `?`/`…`, is also WRONG.
- swiftdc writes loads as `mem64[…]`, so a bare symbol (`use(extVal)`, `(extArr + 16)`) is that symbol's address. It never uses a bare name for a value in these outputs. So `use(extVal)` for `use(&extVal)` scores CORRECT, though a reader expecting C syntax would misread it.


| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| bump | cglob_O0 | W | W | D | P | Ghidra `void _bump(void)` drops the returned ++gCounter; swiftdc `mem32[0x8000] = w0` (raw value), now `return // x0 = ?`: result not claimed |
| readOther | cglob_O0 | C | C | D | D | swiftdc leaf placeholder (`// no non-runtime calls`) |
| readHidden | cglob_O0 | C | C | D | D | swiftdc leaf placeholder |
| tableAt | cglob_O0 | C | P | D | D | Ghidra reads kTable as raw `0x7c8`; swiftdc placeholder |
| setY | cglob_O0 | C | P | D | P | Ghidra `DAT_0000800c`/`DAT_00008010` for gPoint.y/.z; swiftdc store right (raw address), now `return // x0 = ?` |
| tlsBump | cglob_O0 | W | W | D | P | Ghidra `void`, drops the result; swiftdc unresolved TLV thunk, `mem32[x8] = w0`, now `return // x0 = ?` |
| tlsLongGet | cglob_O0 | C | C | D | P | swiftdc unresolved TLV thunk call (descriptor 0x8048 right), now `return // x0 = ?` |
| weakRead | cglob_O0 | C | C | D | D | swiftdc only `return // x0 = ?` (was bare `return`) |
| weakDefRead | cglob_O0 | C | C | D | D | swiftdc placeholder |
| nameGet | cglob_O0 | C | C | D | D | swiftdc placeholder |
| bssSet | cglob_O0 | C | C | C | P | swiftdc `mem32[0x8070 + …]` raw address for bss |
| bssPtr | cglob_O0 | C | P | D | P | Ghidra `&DAT_00008080` for &bss[4]; swiftdc: now `return // x0 = 0x8080`, right (&bss[4]) but a raw address (was placeholder); result not claimed |
| callHelper | cglob_O0 | C | C | D | C | swiftdc: now `let r0 = helper(a)`, `let r1 = helper(a + 1)`, `return // x0 = (r0 + r1)` masked to 32 bits, right (was no sum, no return); result not claimed |
| helper | cglob_O0 | C | C | D | D | swiftdc placeholder |
| bump | cglob_O2 | W | W | D | P | Ghidra `void _bump(void)` drops the returned ++gCounter; swiftdc `mem32[0x8000] = w0`, now `return // x0 = ?` |
| readOther | cglob_O2 | C | C | D | D | swiftdc placeholder |
| readHidden | cglob_O2 | C | C | D | C | swiftdc: now `return // x0 = 6`, right (folded sHidden * 2; was placeholder); result not claimed |
| tableAt | cglob_O2 | C | P | D | D | Ghidra raw `0x718` for kTable |
| setY | cglob_O2 | C | P | D | P | Ghidra raw DAT_ for gPoint fields; swiftdc store right, now `return // x0 = ?` |
| tlsBump | cglob_O2 | C | C | D | P | swiftdc unresolved TLV thunk, `mem32[x0] = w8`, now `return // x0 = ?` |
| tlsLongGet | cglob_O2 | C | C | D | P | swiftdc unresolved TLV thunk (descriptor 0x8040 right), now `return // x0 = ?` |
| weakRead | cglob_O2 | C | C | D | P | swiftdc: `if (&weakExt == 0)` (was raw `x8 == 0`; 4782cc29 read `weakExt == 0`, a test of the value, fixed in 233e9c48), null branch `return // x0 = 0xffffffff` (right, -1), weakExt branch `return // x0 = ?` |
| weakDefRead | cglob_O2 | C | C | D | D | swiftdc placeholder |
| nameGet | cglob_O2 | C | C | D | D | swiftdc placeholder |
| bssSet | cglob_O2 | C | C | D | D | swiftdc placeholder hides the store; it is now headed `// 1 store not shown and not explained (see swiftdc audit)`, which is the `str w1, [x8, w0, sxtw #2]` at 0x6e4 the audit lists, so the store is no longer silently absent, but nothing is recovered |
| bssPtr | cglob_O2 | C | P | D | P | Ghidra `&DAT_00008078`; swiftdc: now `return // x0 = 0x8078`, right (&bss[4]) but a raw address (was placeholder); result not claimed |
| callHelper | cglob_O2 | C | C | D | D | swiftdc placeholder (helper inlined) |
| bump | cglob_Os | W | W | D | P | Ghidra `void _bump(void)` drops the returned ++gCounter; swiftdc `mem32[0x8000] = w0`, now `return // x0 = ?` |
| readOther | cglob_Os | C | C | D | D | swiftdc placeholder |
| readHidden | cglob_Os | C | C | D | C | swiftdc: now `return // x0 = 6`, right (folded sHidden * 2; was placeholder); result not claimed |
| tableAt | cglob_Os | C | P | D | D | Ghidra raw `0x718` for kTable |
| setY | cglob_Os | C | P | D | P | Ghidra raw DAT_ for gPoint fields; swiftdc store right, now `return // x0 = ?` |
| tlsBump | cglob_Os | C | C | D | P | swiftdc unresolved TLV thunk, `mem32[x0] = w8`, now `return // x0 = ?` |
| tlsLongGet | cglob_Os | C | C | D | P | swiftdc unresolved TLV thunk (descriptor 0x8040 right), now `return // x0 = ?` |
| weakRead | cglob_Os | C | C | D | P | swiftdc: `if (&weakExt == 0)` (was raw `x8 == 0`; 4782cc29 read `weakExt == 0`, a test of the value, fixed in 233e9c48), null branch `return // x0 = 0xffffffff` (right, -1), weakExt branch `return // x0 = ?` |
| weakDefRead | cglob_Os | C | C | D | D | swiftdc placeholder |
| nameGet | cglob_Os | C | C | D | D | swiftdc placeholder |
| bssSet | cglob_Os | C | C | D | D | swiftdc placeholder hides the store; it is now headed `// 1 store not shown and not explained (see swiftdc audit)`, which is the `str w1, [x8, w0, sxtw #2]` at 0x6e4 the audit lists, so the store is no longer silently absent, but nothing is recovered |
| bssPtr | cglob_Os | C | P | D | P | Ghidra `&DAT_00008078`; swiftdc: now `return // x0 = 0x8078`, right (&bss[4]) but a raw address (was placeholder); result not claimed |
| callHelper | cglob_Os | C | C | D | D | swiftdc placeholder (helper inlined) |
| use | cglob2_O0 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| use2 | cglob2_O0 | C | C | C | C | swiftdc: now `mem64[&sink1]` and `mem64[&sink2]`, both globals named |
| passMut | cglob2_O0 | C | C | C | P | swiftdc `use(?)` (declines the gMut load, does not render 5) |
| passMutTwice | cglob2_O0 | C | C | C | P | swiftdc `mutate(…)`, `use2(?, ?)` |
| passPtr | cglob2_O0 | C | C | C | P | swiftdc `use(?)` |
| passGPtr | cglob2_O0 | C | C | C | P | swiftdc `use(?)` |
| passKStr | cglob2_O0 | C | P | D | C | Ghidra `_use(0x890)` raw cstring address; swiftdc `use("const-str")`, now followed by `return // x0 = "const-str"`: true of x0 (`use` leaves it alone) but the function is void, so the result is no longer shown as absent |
| passGStr | cglob2_O0 | C | C | C | P | swiftdc `use(?)`; neither renders "mut-str" |
| passArr | cglob2_O0 | C | P | D | P | Ghidra raw kArr address; swiftdc `use(?)`, parameter i never shown |
| passField | cglob2_O0 | C | P | C | P | Ghidra `DAT_00008028` for gS.b; swiftdc `use(?)` |
| storeThenUse | cglob2_O0 | C | C | C | P | swiftdc `mem64[0x8000 + 0x20] = 9` raw for gS.a, `use(?)` (O0 reloads gS.a) |
| passVol | cglob2_O0 | C | C | C | P | swiftdc `use(?)` |
| aliasStore | cglob2_O0 | C | C | C | P | swiftdc `mem64[x10] = 4` raw register for *gPtr, `use(?)` |
| use | cglob2_O2 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| use2 | cglob2_O2 | C | C | C | C | swiftdc: now `mem64[&sink1]` and `mem64[&sink2]`, both globals named |
| passMut | cglob2_O2 | C | C | D | P | swiftdc `use(?)` (declines the gMut load, does not render 5); the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passMutTwice | cglob2_O2 | C | C | D | P | swiftdc `mutate(…)`, `use2(?, ?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passPtr | cglob2_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passGPtr | cglob2_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passKStr | cglob2_O2 | C | P | D | P | Ghidra `_use(0x7a8)` raw cstring address; swiftdc `use("const-str")`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passGStr | cglob2_O2 | C | C | D | P | swiftdc `use(?)`; neither renders "mut-str"; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArr | cglob2_O2 | C | P | D | P | Ghidra raw kArr address; swiftdc `use(?)`, parameter i never shown; the tail call now ends `return // x0 = ?` |
| passField | cglob2_O2 | C | P | D | P | Ghidra `DAT_00008028` for gS.b; swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| storeThenUse | cglob2_O2 | C | C | D | P | swiftdc: now `mem64[&gS] = 9` (gS.a is gS's first word), `use(9)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passVol | cglob2_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| aliasStore | cglob2_O2 | C | C | D | P | swiftdc `mem64[x8] = 4` raw register for *gPtr, `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| use | cglob2_Os | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| use2 | cglob2_Os | C | C | C | C | swiftdc: now `mem64[&sink1]` and `mem64[&sink2]`, both globals named |
| passMut | cglob2_Os | C | C | D | P | swiftdc `use(?)` (declines the gMut load, does not render 5); the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passMutTwice | cglob2_Os | C | C | D | P | swiftdc `mutate(…)`, `use2(?, ?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passPtr | cglob2_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passGPtr | cglob2_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passKStr | cglob2_Os | C | P | D | P | Ghidra `_use(0x7a8)` raw cstring address; swiftdc `use("const-str")`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passGStr | cglob2_Os | C | C | D | P | swiftdc `use(?)`; neither renders "mut-str"; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArr | cglob2_Os | C | P | D | P | Ghidra raw kArr address; swiftdc `use(?)`, parameter i never shown; the tail call now ends `return // x0 = ?` |
| passField | cglob2_Os | C | P | D | P | Ghidra `DAT_00008028` for gS.b; swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| storeThenUse | cglob2_Os | C | C | D | P | swiftdc: now `mem64[&gS] = 9` (gS.a is gS's first word), `use(9)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passVol | cglob2_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| aliasStore | cglob2_Os | C | C | D | P | swiftdc `mem64[x8] = 4` raw register for *gPtr, `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| use | cglob3_O0 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| useObj | cglob3_O0 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named (O0 also `objc_storeStrong(local_18, arg0)`); third pass: now also shows the zero fill of the -O0 strong local before its `objc_storeStrong`, `mem64[local_18] = 0` (`stur xzr, [x29, #-0x8]` at 0x760), true, stays C |
| passAddr | cglob3_O0 | C | C | D | C | swiftdc `use(&extVal)` (the address, right), followed by `return // x0 = &extVal`: true of x0 (`use` leaves it alone) but the function is void, so the result is no longer shown as absent |
| passVal | cglob3_O0 | C | C | C | P | swiftdc `use(?)` |
| passArr2 | cglob3_O0 | C | C | C | P | swiftdc `use(?)` |
| passArrAddr | cglob3_O0 | C | C | D | C | swiftdc `use((&extArr + 16))`, followed by `return // x0 = (&extArr + 16)`: true of x0 but the function is void, so the result is no longer shown as absent |
| passStr | cglob3_O0 | C | C | C | P | swiftdc `use(?)` |
| storeExt | cglob3_O0 | C | C | C | P | swiftdc `mem64[x9] = 3`, raw register for &extVal |
| passKCF | cglob3_O0 | C | C | D | P | swiftdc `useObj(@"cf-const")` (right), now followed by `return // x0 = ?`: true (x0 is what `objc_storeStrong` left), but the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passGCF | cglob3_O0 | C | C | D | P | swiftdc `useObj(?)`, now followed by `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passLit | cglob3_O0 | C | C | D | P | swiftdc `useObj(@"direct")` (right), now followed by `return // x0 = ?`: true, but the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| use | cglob3_O2 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| useObj | cglob3_O2 | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named (O0 also `objc_storeStrong(local_18, arg0)`) |
| passAddr | cglob3_O2 | C | C | D | P | swiftdc: `use(&extVal)` (the address, right), then `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passVal | cglob3_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArr2 | cglob3_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArrAddr | cglob3_O2 | C | C | D | P | swiftdc: `use((&extArr + 16))` (right), then `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passStr | cglob3_O2 | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| storeExt | cglob3_O2 | C | C | C | P | swiftdc `mem64[x8] = 3`, raw register for &extVal |
| passKCF | cglob3_O2 | C | C | D | P | swiftdc the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passGCF | cglob3_O2 | C | C | D | P | swiftdc `useObj(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passLit | cglob3_O2 | C | C | D | P | swiftdc the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| use | cglob3_Os | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named |
| useObj | cglob3_Os | C | C | C | C | swiftdc: now `mem64[&sink1] = arg0`, the global named (O0 also `objc_storeStrong(local_18, arg0)`) |
| passAddr | cglob3_Os | C | C | D | P | swiftdc: `use(&extVal)` (the address, right), then `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passVal | cglob3_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArr2 | cglob3_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passArrAddr | cglob3_Os | C | C | D | P | swiftdc: `use((&extArr + 16))` (right), then `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passStr | cglob3_Os | C | C | D | P | swiftdc `use(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| storeExt | cglob3_Os | C | C | C | P | swiftdc `mem64[x8] = 3`, raw register for &extVal |
| passKCF | cglob3_Os | C | C | D | P | swiftdc the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| passGCF | cglob3_Os | C | C | D | P | swiftdc `useObj(?)`; the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent |
| passLit | cglob3_Os | C | C | D | P | swiftdc the tail call now ends `return // x0 = ?`: the function is void, so the result is no longer shown as absent, and the body has that unresolved piece |
| bumpCount() | sglob_O | C | W | C | C | Ghidra `_Var1 = bumpCount();` drops the &gCount argument (indistinguishable from bumpMain); swiftdc: now `return merged ….bumpCount(&SG.gCount)`, exact (`adrp; add; b …Tm`; the tail call's result was not returned) |
| tableAt(_:) | sglob_O | C | P | C | P | Ghidra `&DAT_00004020` for gTable storage; swiftdc `x0 >ᵁ 3` trap, `return ?` |
| nameCount() | sglob_O | C | C | C | P | swiftdc `x8 != -1`, `String.count.getter(?, ?)` |
| sharedY() | sglob_O | C | C | C | C |  |
| addCounter(_:) | sglob_O | C | C | C | P | swiftdc `mem64[0x8000 + 0x30] = x8` raw value; now preceded by `// traps on overflow: (x8 + x19)`: the operation is right (`ldr x8, [x20]; adds x8, x8, x19; b.vs` to the `brk`) on raw registers |
| modeName() | sglob_O | C | P | D | P | Ghidra "fast" as raw `0x74736166`; swiftdc: still `sub_b98`, now with a comment listing modeName and `Mode.defaultName.getter` as folded onto it and attributing neither; `return // x0 = 0x74736166`: "fast" as raw bits, x1 half of the String not shown |
| setPairB(_:) | sglob_O | C | P | C | P | Ghidra `DAT_00008010` for gPair.b; swiftdc `mem64[0x8008 + 0x8] = arg0`, `return ?` |
| bumpMain() | sglob_O | C | W | C | C | Ghidra `bumpCount()` with no argument (loses mainCounter); swiftdc: now `return merged ….bumpCount(&SG.mainCounter)`, exact |
| readTwice(_:) | sglob_O | D | P | C | P | Ghidra `(void)` + `in_x0` for the closure; swiftdc unresolved indirect call, `return ?` |
| cEntry(_:) | sglob_O | C | C | C | C |  |
| _c_entry | sglob_O | C | C | D | C | swiftdc: now `return // x0 = ((arg0 << 1) & 0xffffffff)`, right (was placeholder); result not claimed |
| _custom_silgen_fn | sglob_O | C | C | D | C | swiftdc: now `return // x0 = (arg0 + 5)`, right (was placeholder); result not claimed |
| Box.label getter | sglob_O | W | P | C | C | Ghidra `get_label(void *this, Box *param_1)` invents param_1, "box" as raw `0x786f62`; swiftdc `return "box"` |
| bumpCount() | sglob_Onone | C | W | C | P | Ghidra ignores the addressor's x0 (`in_x0`) and returns `*p_Var2` with `p_Var2 = _swift_endAccess(…)`: misattributed; swiftdc addressor calls, `mem64[r0] = x8`, `return ?`; now with `// traps on overflow: (x8 + 1)` (right: `adds x8, x8, #0x1; cset vs; tbnz` to the `brk`, raw register) |
| tableAt(_:) | sglob_Onone | C | W | C | P | Ghidra `puVar1 = (undefined8 *)param_1; uVar2 = *puVar1`: dereferences the index as the array; swiftdc now `Array.subscript.getter(self: ?, arg0)`: the array (x1, loaded from the addressor's result) is a receiver shown as not proven, no longer a dropped argument; the index is right (x0), the Int metadata (x2) is not shown, `return ?` |
| nameCount() | sglob_Onone | C | P | C | P | Ghidra `in_x0` for the addressor result; swiftdc `String.count.getter(?, ?)` |
| sharedY() | sglob_Onone | C | P | C | P | Ghidra `*(in_x0 + 8)`; swiftdc `return ?` |
| addCounter(_:) | sglob_Onone | C | W | C | P | Ghidra `plVar2 = (long *)param_1; *plVar2 = *plVar2 + param_1`: treats n as the counter's address; swiftdc `let r0 = Config.counter.unsafeMutableAddressor()`, `mem64[r0] = x8` raw value, now with `// traps on overflow: (x8 + x0)` (right: `adds x8, x8, x0; cset vs; tbnz` to the `brk`, raw registers) and `// 2 stores not shown` (0x1240, 0x1244: the debug copy of n at [x29-8]) |
| modeName() | sglob_Onone | C | P | C | P | Ghidra `*in_x0`; swiftdc `return ?` |
| setPairB(_:) | sglob_Onone | C | W | C | P | Ghidra `*(param_1 + 8) = param_1` and return via endAccess's "result"; swiftdc `mem64[r0 + 0x8] = arg0`, `return ?`; now headed `// 2 stores not shown` (0x12f0, 0x12f4: the debug copy of the argument at [x29-8]) |
| bumpMain() | sglob_Onone | C | W | C | P | same misattribution as bumpCount; swiftdc `mem64[r0] = x8`, `return ?`; now with `// traps on overflow: (x8 + 1)` (right, raw register) |
| readTwice(_:) | sglob_Onone | D | W | C | P | Ghidra loads gCount through the closure pointer (`*(long *)in_x0`) and the second load through the closure's "return"; swiftdc unresolved indirect call, `return ?`; now headed `// 6 stores not shown`, the six the audit lists (0x142c to 0x1440 and 0x1488: debug copies of the closure pair and of the first load) |
| cEntry(_:) | sglob_Onone | C | C | C | C |  |
| _c_entry | sglob_Onone | W | W | D | P | Ghidra `void _c_entry(__int32)` drops the result; swiftdc: now `let r0 = SG.cEntry(?)`, `return // x0 = r0`: the callee's result is what x0 holds (right), the argument is declined |
| _custom_silgen_fn | sglob_Onone | C | C | D | C | swiftdc: now `return // x0 = (arg0 + 5)`, right (was placeholder); result not claimed |
| Box.label getter | sglob_Onone | W | C | C | C | Ghidra invents param_1 |
| bumpCount() | sglob_Osize | C | W | C | C | Ghidra `bumpCount()` with no argument; swiftdc: now `return merged ….bumpCount(&SG.gCount)`, exact |
| tableAt(_:) | sglob_Osize | C | P | C | P | Ghidra `&DAT_00004020`; swiftdc `return ?` |
| nameCount() | sglob_Osize | C | C | C | P | swiftdc `String.count.getter(?, ?)` |
| sharedY() | sglob_Osize | C | C | C | C |  |
| addCounter(_:) | sglob_Osize | C | P | C | P | Ghidra `unaff_x19` for n; swiftdc `mem64[0x8000 + 0x30] = x8`; now preceded by `// traps on overflow: (x8 + x19)`: the operation is right (`adds x8, x8, x19; b.vs`) on raw registers |
| modeName() | sglob_Osize | C | P | D | P | Ghidra raw "fast" bytes; swiftdc `sub_b60`, with a comment listing modeName and `Mode.defaultName.getter` as folded onto it and attributing neither; at 6b99e18f the body is `OUTLINED_FUNCTION_4()` then `return // x0 = ?`: the fragment writes x0 and returns, so the function returns a value, not shown (was no exit, W*) |
| setPairB(_:) | sglob_Osize | C | P | C | P | Ghidra `DAT_00008010 = unaff_x19`; swiftdc `return ?` |
| bumpMain() | sglob_Osize | C | W | C | C | Ghidra `bumpCount()` with no argument; swiftdc: now `return merged ….bumpCount(&SG.mainCounter)`, exact |
| readTwice(_:) | sglob_Osize | D | P | C | P | Ghidra `in_x0`; swiftdc `return ?` |
| cEntry(_:) | sglob_Osize | C | C | C | C |  |
| _c_entry | sglob_Osize | D | D | D | P | Ghidra emits no function for the tail-branch thunk; swiftdc `SG.cEntry(?)` then, since 73757ed7, `return // x0 = ?`: the argument is declined (x0 passes through) and the exit claims no value |
| _custom_silgen_fn | sglob_Osize | C | C | D | C | swiftdc: now `return // x0 = (arg0 + 5)`, right (was placeholder); result not claimed |
| Box.label getter | sglob_Osize | W | P | C | C | Ghidra invents param_1, raw "box" bytes |

151 function-builds. C = CORRECT, P = PARTIAL, W = WRONG, D = DECLINED; `W*` counts as WRONG.

## Totals

| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|---|
| Ghidra | interface | 139 | 0 | 8 | 4 |
| Ghidra | body | 103 | 32 | 15 | 1 |
| swiftdc | interface | 98 | 0 | 2 | 51 |
| swiftdc | body | 30 | 94 | 8 | 19 |

Previous swiftdc totals (2026-11-13): interface 101 / 0 / 18 / 32, body 23 / 76 / 24 / 28. 11 rows changed score. Ghidra's rows are copied from the 2026-11-13 table.

Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 22 rows were examined. 18 of them are the leaf placeholder, whose text changed to `// no statement recovered from N instructions` and still claims nothing. 1 row changed score, downward: `passKStr` at cglob2_O0 goes from interface CORRECT to DECLINED, because the void function now ends in `return // x0 = "const-str"`. The other 3 (`modeName` at sglob_O and sglob_Osize, `_c_entry` at sglob_Osize) keep their scores; `_c_entry` now declines the argument it used to show correctly. Previous swiftdc totals (2026-11-13b): interface 101 / 0 / 17 / 33, body 30 / 80 / 23 / 18.

Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 30 rows were examined, all in cglob at -O0, -O2 and -Os; the sglob functions whose text changed (the folded `Box` init/deinit stub, `deinit`, `__swift_memcpy16_8`) are not scored. Every examined function now ends in `return // x0 = ?` where it used to end in a bare `return`, no return at all, or the leaf placeholder. 15 rows changed score, all upward: bump, setY, tlsBump, tlsLongGet and weakRead at each of the three levels. Their interface goes from WRONG to DECLINED, because the result is no longer shown as absent but declined. Their body goes from WRONG to PARTIAL, keeping the store, TLV call or -1 branch they already showed, except weakRead at -O0, which shows nothing else and goes to DECLINED. The 15 other rows were leaf placeholders and stay DECLINED on both axes: a body that is only `return // x0 = ?` claims nothing. Previous swiftdc totals (2026-11-30): interface 100 / 0 / 17 / 34, body 30 / 80 / 23 / 18.

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 1 row was examined: `useObj` at cglob3_O0, the only function in the area whose text changed. 0 rows changed score, 0 up and 0 down, and the totals stand. The store to sink1 now reads `mem64[0x8008] = arg0` where it read `mem64[0x8008] = x8`. That is right: `objc_storeStrong(&local, x)` leaves x in the local, and `ldur x8, [x29, #-0x8]; str x8, [x9]` stores it. The global is still a raw address, so the body stays PARTIAL, as the same line is scored at -O2 and -Os.

**Re-score 2026-12-07: swiftdc columns re-scored at revision f5d702d3 for the functions whose render changed; Ghidra columns are copied unchanged.** 2 rows were examined: `passAddr` and `passArrAddr` at cglob3_O0, the only functions in the area whose text changed. Both changed score, 0 up and 2 down. Each void function now ends in `return // x0 = extVal` or `return // x0 = (extArr + 16)`. The comment is true (`use` stores x0 to sink1 and never writes x0), but a void function no longer shows that it returns nothing, so the interface goes from CORRECT to DECLINED, the rule `passKStr` at cglob2_O0 was scored by on 2026-11-30. The bodies stay CORRECT. The same functions at -O2 and -Os tail-call `use` and did not change. Previous swiftdc totals (2026-12-05): interface 100 / 0 / 2 / 49, body 30 / 94 / 8 / 19.

**Re-score 2026-12-12: swiftdc columns re-scored at revision 852d82be for the functions whose render changed; Ghidra columns are copied unchanged.** 26 rows had a changed render and 14 changed score, all body PARTIAL to CORRECT: `use` (six builds), `use2` (three), `useObj` (three) and `storeThenUse` at -O2 and -Os, whose stores now name the global (`mem64[&sink1] = arg0`). The addresses were checked against `nm`. Unchanged: `storeThenUse` at -O0 (`use(?)`), `aliasStore`, `bump`, `helper`, and `bumpCount`/`bumpMain`, which now name `&SG.gCount` and `&SG.mainCounter` and still show no return.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 0 rows were examined, and 0 changed score.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 2 rows were rewritten and 0 function-builds changed score (interface/body), none down: none. SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 45 rows were rewritten and 41 function-builds changed score (interface/body): _c_entry (W/W to D/P); aliasStore (C/P to D/P); bumpCount() (C/W to C/C); bumpMain() (C/W to C/C); passAddr (C/C to D/P); passArr2 (C/P to D/P); passArrAddr (C/C to D/P); passField (C/P to D/P); passGCF (C/P to D/P); passGPtr (C/P to D/P); passGStr (C/P to D/P); passKCF (C/C to D/P); passKStr (C/C to D/P); passLit (C/C to D/P); passMut (C/P to D/P); passMutTwice (C/P to D/P); passPtr (C/P to D/P); passStr (C/P to D/P); passVal (C/P to D/P); passVol (C/P to D/P); storeThenUse (C/C to D/P). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 24 functions changed text and 13 of them are scored rows; the other 11 (the `merged bumpCount` helper at -O and -Osize, `__swift_instantiateGenericMetadata` at three levels, the `Config.x`/`Config.y` setters at -O and -Osize, `_finalizeUninitializedArray` and `Box.__deallocating_deinit` at -Onone) are not scored. 4 rows changed score, 1 up and 3 down. Up: `tableAt` at sglob_Onone, body WRONG to PARTIAL: the call now reads `Array.subscript.getter(self: ?, arg0)`, so the array is a receiver shown as not proven where it was a dropped argument. Down: `passKCF`, `passLit` (C/C to D/P) and `passGCF` (C/P to D/P) at cglob3_O0 now end `return // x0 = ?` after the `bl _useObj`; the comment is true, but a void function no longer shows that it returns nothing, the rule the same functions were scored by at -O2 and -Os on 2026-12-16. The other 9 keep their scores: `bssSet` at cglob_O2 and cglob_Os (the placeholder is now headed `// 1 store not shown and not explained`, the store at 0x6e4 the audit lists; still nothing recovered), `addCounter` at all three levels, `bumpCount` and `bumpMain` at -Onone (`// traps on overflow: (x8 + x19)` and the like: the operation is right against the `adds`/`b.vs`, on raw registers, and the stored value is still a raw register), and `addCounter`, `setPairB` and `readTwice` at -Onone (`// N stores not shown`: every counted store is a debug copy of an argument or a local in the frame).

**Re-score 2026-12-30, third pass at 47708f49: swiftdc columns re-scored for the functions whose render changed since f62df494; Ghidra columns are copied unchanged.** 2 functions changed text; 1 is unscored (`_finalizeUninitializedArray` at sglob_Onone, a stdlib helper) and 1 is a scored row, `useObj` at cglob3_O0. No row changed score, 0 up and 0 down. `useObj` gained `mem64[local_18] = 0` before `objc_storeStrong(local_18, arg0)`, the zero fill of the -O0 strong local (`stur xzr, [x29, #-0x8]` at 0x760): true, a constant, and the row stays C/C. The unscored helper gained `mem64[local_30] = arg0` (`str x0, [sp]`, the array whose address goes to `_endMutation` in x20) and a `// 1 store not shown and not explained` line for the store at 0xacc; both are true.

**Follow-up at 6b99e18f: `modeName` at sglob_Osize, the last body scored WRONG.** A tail branch to a body with no declaration that writes x0, has a `ret` and neither calls nor branches out now ends `return // x0 = ?`. `sub_b60` is `b _OUTLINED_FUNCTION_4`, and the fragment builds "fast" in x0/x1 and returns (checked against the listing): body W* to PARTIAL. The other function that changed text in globals, the `getEnumTagSinglePayload` witness for `SG.Config` at -O and -Osize, is not a scored row. The totals table above is the third pass; the counts since are in SUMMARY.md.

Alternative reading, with every swiftdc `W*` taken as a decline (interface DECLINED, body PARTIAL):

| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|---|
| swiftdc | interface | 98 | 0 | 0 | 53 |
| swiftdc | body | 30 | 101 | 1 | 19 |

swiftdc body `W*` cells: 7. swiftdc body WRONG not caused by a missing return: 1.

## Where Ghidra beats swiftdc

1. **`tlsBump`, cglob_O2** (truth: `return ++tlsVar`, through the TLV thunk). Ghidra: `piVar2 = (int *)(*(code *)_tlsVar)(); iVar1 = *piVar2; *piVar2 = iVar1 + 1; return iVar1 + 1;`. swiftdc: `/* unresolved call @ 0x664 */ indirect_call(?, recovered_args: [0x8028, …])` then `mem32[x0] = w8` and `return // x0 = ?`. Ghidra follows the thread-local descriptor; swiftdc neither names the variable nor returns the value.
2. **`weakRead`, cglob_O2** (truth: `&weakExt ? weakExt : -1`). Ghidra: `if (PTR__weakExt_00004008 == 0) return 0xffffffff; return *(undefined4 *)PTR__weakExt_00004008;`. swiftdc: `if (x8 == 0) { return // x0 = 0xffffffff } else { return // x0 = ? }`. swiftdc gets the branch shape right and shows the -1, but the condition is a raw register and the weakExt result is declined.
3. **`callHelper`, cglob_O2** (truth: `helper(a) + helper(a+1)` = `6a + 2*gOther + 3`). Ghidra: `return param_1 * 6 + _gOther * 2 + 3;`. swiftdc: `return // x0 = ?`. A leaf whose x0 swiftdc can trace now ends in `return // x0 = <value>` (readHidden `6`, `_custom_silgen_fn` `arg0 + 5`), but a leaf that loads a global (readOther, nameGet, tableAt, weakDefRead) or folds a call (this one) still gets nothing but `return // x0 = ?`: 19 swiftdc body DECLINEDs, against 1 for Ghidra.

## Where swiftdc beats Ghidra

1. **`addCounter`, sglob_Onone** (truth: `Config.counter += n`). Ghidra: `plVar2 = (long *)param_1; … *plVar2 = *plVar2 + param_1;`, so it treats `n` as the counter's address, because it does not model the addressor's x0 result. swiftdc: `SG.Config.counter.unsafeMutableAddressor()`, then `mem64[x9] = x8`, then `return`. swiftdc names the right global but leaves the value raw. At -Onone this misattribution makes 6 of the 13 Ghidra bodies WRONG (setPairB writes `*(param_1 + 8) = param_1`). A seventh, `_c_entry`, is WRONG because it drops the result.
2. **`bumpCount` vs `bumpMain`, sglob_O/-Osize** (truth: they bump gCount and mainCounter through one merged body). Ghidra renders both identically: `_Var1 = bumpCount(); return _Var1;`. The `x0` argument is gone, and with it the global's identity. swiftdc: `merged ….bumpCount(0x8018)` and `merged ….bumpCount(0x8000)`. The address is raw but correct and tells the two apart; the return value is still missing.
3. **`readTwice`, sglob_Onone** (truth: `let a = gCount; f(); return a &+ gCount`). Ghidra: `pcVar1 = in_x0; … lVar3 = *(long *)pcVar1; … plVar2 = (long *)(*in_x0)(); lVar4 = *plVar2; return lVar3 + lVar4;`, so it reads "gCount" through the closure pointer, and then through the closure's non-existent return. swiftdc: two `gCount.unsafeMutableAddressor()` calls around the unresolved closure call, then `return ?`. Also on the Swift side: `static Box.label.getter` renders `return "box"` in all three builds, while Ghidra invents a `Box *param_1` and, at -O/-Osize, leaves "box" as `0x786f62`.

## Observations

- Ghidra is ahead on C globals: it names globals through GOT slots, follows TLV thunks, folds `kPtr`, keeps `gMut` live across `mutate()`, and never renders the initial value of a mutable global (`gMut` = 5, `"mut-str"`). swiftdc is not wrong on those values either: it declines every mutable-global load with `?`. But its C output loses a returned value it loads from memory (`W*`), and a leaf function that reads a global is a placeholder.
- swiftdc's only body WRONG that a missing return does not explain is `tableAt` at -Onone. There `Swift.Array.subscript.getter(arg0)` shows one argument where the binary passes the index, the array buffer and Int's metadata, with an indirect result.
- Six of Ghidra's seven -Onone body WRONGs have one cause: it does not take an addressor's x0 as that call's result. It then attributes the global's address to whatever register held it last: the parameter, the closure, or `swift_endAccess`'s "return".
- Neither tool fabricates the static initial value of a mutable global. That was the main soundness trap in cglob2/sglob.
