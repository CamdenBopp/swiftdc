# Wrappers: Ghidra 12.2 vs swiftdc

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 5 rows were rewritten and 2 function-builds changed score (interface/body): SumBuilder.buildBlock(_:) (C/W to C/C). SUMMARY.md has the classes of change.

> Re-scored 2026-11-13b: swiftdc columns only, against `2026-11-13b/renders/`, by `2026-11-13b/scores/RUBRIC.md` and its addendum. Ghidra's columns are copied unchanged. A row whose swiftdc text did not change keeps its old scores. 4 rows changed score, none for the worse.

> Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 32 rows in the totals were examined (plus 3 of the macro-accessor rows outside them). 12 changed score: 11 for the better and 1 for the worse. The better ones are the class initializers, which now name each stored field and `return self` (`C.init`, `Model.init`, `Observed.init` at every level), `readFirst`, which now passes `arg0.items`, and the -Onone lazy getter, whose test is now on the stored flag. The worse one is `built` at -Onone: `return f #1 (arg0, arg1)` became `return f #1 (?, ?, …)`, where the binary forwards x0 and x1 untouched. `Box.init` at -Onone lost its `5` the same way without changing score.

> Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 12 rows in the totals changed text and were examined, plus the `Model.score.setter` macro row at -Osize outside them: the class initializers (`Model.init` and `Observed.init` at every level, `C.init` at both), `bump` at -O, and `callSum`, `Store.first.modify` and `Wrap.init` at -Onone. The other changed functions are ones the rubric skips: stored-property modify accessors, deinits, `shouldNotifyObservers`, the `merged Summer.dynamicallyCall` body, `__swift_memcpy` helpers and an outlined fragment. 2 rows changed score, both for the better, and none got worse. `bump` at -O went from WRONG to CORRECT on body: its two stores are now one pair store that reads the old count. `callSum` at -Onone went from PARTIAL to CORRECT on body: the call no longer shows a `self: ?` that the empty struct never passes. The initializers now pass `Self` (the metatype in x20) to `swift_allocObject`, which is right and changes no score; `Wrap.init` names the stack buffer `buffer0` correctly but stays DECLINED; `Store.first.modify` still has no yield.

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 4 rows in the totals changed text and were examined (`Store.first.modify` and `addFirst` at -O and -Osize), plus the `Model.score.setter` macro row at -Onone outside them. 0 changed score: 0 up, 0 down. `Store.first.modify` now passes `(r0, 0)` to the array's `subscript.modify`, the coroutine frame and the index, which is right, but it still shows no yield and stays WRONG. `addFirst` now shows `_consumeAndCreateNew(?)` where it showed an empty argument list; the buffer in x0 is still not named and the row stays PARTIAL. The -Onone macro setter now calls `withMutation(self: self, r0, ?)`, and x20 is reloaded from the saved self before the call, so that is right and the row stays PARTIAL. The other changed functions are ones the rubric skips: the `Model` modify accessors and `withMutation`, the lazy witness-table accessors, the array `subscript.modify` specialization, `Store.first.setter`, the `merged Summer.dynamicallyCall` body, the `Wrap` value witnesses and `__swift_instantiateConcreteTypeFromMangledNameV2`.

**Re-score 2026-12-07: swiftdc columns re-scored at revision f5d702d3 for the functions whose render changed; Ghidra columns are copied unchanged.** 0 rows were examined, and 0 changed score, 0 up and 0 down; the totals stand. The only function in the area whose text changed is the `merged generic specialization <Int, ()> of Model.withMutation(keyPath:_:)` at obs -Osize, a compiler-cloned specialization the rubric skips. Its call to `ObservationRegistrar.withMutation(of:keyPath:_:)` now passes `?` where it passed `arg0`. That is a loss: the key path in x1 is the function's incoming x0 (`mov x24, x0` … `mov x1, x24` before the `bl`), so `arg0` was right. No scored row renders that body.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 5 rows were examined, and 2 changed score, both up, none down; no interface cell moved. `Store.first.read` (pw -O, -Osize) now ends its `else` arm `yield ?` where it read `return`: the ramp yields items[0] (`ldr x1, [x1, #0x20]` at 0xe4c, x0 the resume address, then `ret`), so the yield is shown and only its value is unresolved: WRONG to PARTIAL. `Store.first.read` (pw -Onone) and `Store.first.modify` (pw -O, -Onone) also say `yield ?` now, which is true, but stay WRONG: the getter still drops the array (x1) and `Array.subscript.modify(r0, 0)` drops the inout self in x20, which the callee reads. Example 2 below ("Coroutine yield dropped") predates this revision.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 73 functions changed text. 22 rows in the totals were examined, plus 3 of the macro-accessor rows outside them (`Model.score.getter` at obs -Onone, `Model.score.setter` at obs -Onone and -Osize, notes only); the other 48 are ones the rubric skips. 10 rows changed score, all on the body axis: 6 up and 4 down, and no interface cell moved. Up, a receiver now shown as `self: ?` where the call had dropped it (WRONG to PARTIAL): `Store.first.read`, `dynY`, `Summer.dynamicallyCall(withArguments:)` and `SumBuilder.buildBlock(_:)` at pw -Onone; in the last two the array stored into the receiver slot (`str x0, [sp, #0x28]`) is among the stores `swiftdc audit` counts. Up, `// traps on overflow: (x2 - x1)` (DECLINED to PARTIAL): `readProjected` at pw -O and -Osize, `subs x0, x2, x1; b.vs`, the operands raw. Down, a new `return ?` after `swift_getAtKeyPath(self, arg0)` (CORRECT to PARTIAL): `Wrap.subscript(dynamicMember:)` at pw -O and -Osize; the result leaves through x8 and the `?` is true. Down, `self: ?` back on a call to a method of an empty struct (CORRECT to PARTIAL): `callSum` at pw -Onone, undoing the c7903f8 gain. Down, the trap line's raw operands (CORRECT to PARTIAL): `Clamped.projectedValue.getter` at pw -Onone, where `// traps on overflow: (x2 - x1)` sits above `return (self.hi - self.lo)`. The 12 unmoved rows gained only `// N stores not shown` (every counted store is a debug copy of an argument or of self, or a closure capture or argument word the row was already PARTIAL for) or `self: ?` on a call that already had a `?`. The totals table below predates this re-score.

**Re-score 2026-12-30, second pass at f62df494: swiftdc columns re-scored for the functions whose render changed since ab6dbc69; Ghidra columns are copied unchanged.** 4 functions changed text. 3 are rows in the totals and were examined (`Store.first.modify` at pw -O, -Onone and -Osize); the fourth, `Store.first.setter` at pw -Onone, has no row. The one change is a receiver now shown as `self: ?` on a call that had dropped it: `Array.subscript.modify(self: ?, r0, 0)` (the receiver is x20, untouched before the `bl`), and `first.modify(self: ?, local_30)` in the setter. 2 rows changed score, both up on the body axis, WRONG to PARTIAL: `Store.first.modify` at pw -O and -Onone, whose remaining lines are right or unresolved (raw x19/x9 for the caller's buffer, raw x0 for the continuation, `yield ?`). `Store.first.modify` at pw -Osize keeps WRONG for a different reason than its note gave: its ramp ends `OUTLINED_FUNCTION_12()` and prints no `yield` (the earlier note's "`yield ?` shown" was not true of the -Osize render), while the binary returns the resume address in x0 and the yielded address in x1 through that outlined epilogue. No row went down, none is newly WRONG, and no interface cell moved. The totals table below predates these re-scores.

**Re-score 2026-12-30, third pass at 47708f49: swiftdc columns re-scored for the functions whose render changed since f62df494; Ghidra columns are copied unchanged.** 8 functions changed text. 4 are rows in the totals and were examined (`Store.first.modify` at pw -Osize; `dynY`, `Summer.dynamicallyCall(withArguments:)` and `SumBuilder.buildBlock(_:)` at pw -Onone); the other 4 have no row (`_finalizeUninitializedArray` at pw -Onone, `Observed.count.modify` at pw -Osize, `Model.score.modify` and `Model.name.modify` at obs -Osize). 1 row changed score, up on the body axis, WRONG to PARTIAL: `Store.first.modify` at pw -Osize, whose ramp now ends `yield ?` after `OUTLINED_FUNCTION_12()`; the binary sets the resume address (`adrp x0; add x0, x0, #0xdbc` at 0xdac) and leaves by a branch to the outlined epilogue (`ldp; ldp; ret` at 0x1708) with the yielded address in x1, which is the yield the second pass found silently missing. Its other lines are right or unresolved (`self: ?`, raw x19 and x0). The three pw -Onone rows keep PARTIAL: `dynY` gained `mem64[local_40] = x0` (the first word of the Wrap into the receiver slot, raw) and `// 5 stores not shown` (four debug copies and the second word into that slot); `dynamicallyCall` and `buildBlock` now print the array stored into the receiver slot, `mem64[local_48] = arg0` (`str x0, [sp, #0x28]`), and their count fell from 3 to 2, the debug copy. The three unscored ramps gained the same `yield ?`, true in each (a branch to an outlined epilogue with the resume address in x0). No row went down, none is newly WRONG, and no interface cell moved. The totals table below predates these re-scores.

Inputs: `abi2/wrappers/{nest,obs,order,pw}` at every built level (nest -O; order -O, -Osize; obs and pw at -Onone, -O, -Osize). The scoring follows `ghidra/scores/RUBRIC.md`. Scored: user functions, explicit inits, user computed properties and coroutine accessors (`Clamped.wrappedValue`, `projectedValue`, `Store.first` read/modify), user closures and local functions that survive as their own symbol (the lazy `cached` closure and `f #1 in built` at -Onone), and `willSet`/`didSet` where they exist. `Observed.count.setter` and `Observed.cached.getter` are counted because they are where the user's observer and lazy-initializer code lives once the compiler inlines it. The `@Observable` macro's `score` getter and setter are listed separately, outside the totals, because RUBRIC.md skips stored-property accessors. Skipped: plain stored accessors, the property-wrapper backing initializer, value witnesses and `OUTLINED_FUNCTION_n`.

## How the rules were applied

- **Interface** is what the tool presents: Ghidra's decompiled parameter list; swiftdc's demangled header plus the `argN`/`self` values its body uses. Raw registers (`in_x1`, `unaff_x20`, swiftdc `x20`/`x19`) or `?` standing for a parameter count as DECLINED. A parameter shown that the code does not take is WRONG. Examples: Ghidra's `get_score(void *this, Model *param_1)`, where param_1 is never read; its by-value `Store`/`S` for an inout pointer; `SumBuilder param_2` on a static method.
- **Body:** a call shown with fewer arguments than the callee reads (the key path missing from `_access(this)`, the array missing from `reduce`, the subscript's self) or with a wrong argument (the key path passed again where the witness table goes) is WRONG. A coroutine accessor with no yield is WRONG. So is a call statement with no `return` where the binary returns its result. A signatureless function that ends `return // x0 = <value>` (addendum) has its body judged on that value and its result DECLINED on the interface axis (`sub_944` for dynY at -O). A value left in a raw register is PARTIAL. So is a result routed through an opaque `_OUTLINED_FUNCTION_n` epilogue.
- **Folded (ICF) addresses** (13 symbols share one bare `ret` at -O and -Osize) are scored against what the tool prints at that address. If the tool labels it with another function's name, or as `sub_<addr>`, the interface is DECLINED. The body is CORRECT only if the printed body is right for this function too.


## Totals

110 function builds scored.

| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|---|
| Ghidra | interface | 71 | 0 | 22 | 17 |
| Ghidra | body | 70 | 9 | 27 | 4 |
| swiftdc | interface | 60 | 0 | 0 | 50 |
| swiftdc | body | 39 | 39 | 9 | 23 |

Previous swiftdc totals (2026-12-07): interface 60 / 0 / 0 / 50, body 39 / 37 / 11 / 23. Before that (2026-11-30): interface 60 / 0 / 0 / 50, body 37 / 38 / 12 / 23. Before that (2026-11-13b): interface 50 / 0 / 0 / 60, body 28 / 47 / 12 / 23. Before that (2026-11-13): interface 49 / 0 / 0 / 61, body 26 / 45 / 14 / 25.

Body results by build:

| build | rows | Ghidra body C | Ghidra body W | swiftdc body C | swiftdc body W |
|---|---|---|---|---|---|
| nest -O | 2 | 2 | 0 | 1 | 0 |
| order -O | 4 | 4 | 0 | 1 | 0 |
| order -Osize | 4 | 4 | 0 | 1 | 0 |
| obs -O | 3 | 1 | 2 | 1 | 0 |
| obs -Osize | 3 | 2 | 0 | 3 | 0 |
| obs -Onone | 3 | 2 | 1 | 2 | 0 |
| pw -O | 29 | 20 | 7 | 11 | 2 |
| pw -Osize | 29 | 16 | 6 | 10 | 2 |
| pw -Onone | 33 | 19 | 11 | 9 | 5 |

## Where swiftdc beats Ghidra

1. **Observation registrar calls.** `getScore` (-O): Ghidra `uVar2 = uVar1; Model::_lazy_protocol_witness_table_accessor(); Observation::ObservationRegistrar::_access(local_48,uVar1,uVar2);` passes the key path twice. swiftdc `access(self: (arg0 + ?), local_48, r0)  return arg0._score`. Truth: `bl <lazy protocol witness table accessor>; mov x2, x0; …; mov x1, x21; bl access`. x2 is the witness table. The same slip is in every -O `withMutation` call, and at -Onone the macro getter's `_access(this)` drops the key path entirely.
2. **Inout struct pointer read as a byte.** `addFirst` (-O, -Osize): Ghidra `_Var4.unknown = *(undefined **)(ulong)(byte)param_1.items;`, which dereferences the low byte of the pointer. swiftdc `if (!isKnownUniquelyReferenced(?)) { …_consumeAndCreateNew() } … mem64[arg0] = x20`. Truth: `mov x19, x0; ldr x20, [x0]`. The same truncation makes Ghidra's `readFirst` WRONG at all three levels.
3. **Key-path dynamic member.** `Wrap.subscript(dynamicMember:)` (-O): Ghidra `void _get_subscript(Wrap dynamicMember) { _swift_getAtKeyPath(); }` has no arguments, and the key path is typed `Wrap`. swiftdc `swift_getAtKeyPath(self, arg0)`. Truth: `mov x1, x0; mov x0, x20; b swift_getAtKeyPath`. Also `Store.init` (-O): Ghidra `return (Store)0x38;`, which drops the adrp page. The real value is 0x4038.

## Where Ghidra beats swiftdc

1. **Observers folded into one stp.** `bump` (-O): swiftdc `arg0.count = arg1; arg0.log = ((arg1 + (arg0.count << 1)) + arg0.log)`. Read in order, that uses the new count. Ghidra `lVar1 = *(long *)(param_1 + 0x10); … *(param_1 + 0x18) = param_2 + lVar1 * 2 + *(param_1 + 0x18);` keeps the old one. Truth: `ldr x21, [x20, #0x10]` (old count) … `add x9, x19, x21, lsl #1; add x8, x9, x8; stp x19, x8, [x20, #0x10]`. Since c7903f8 swiftdc renders it as one pair store, `(arg0.count, arg0.log) = (arg1, …)`, which reads the old count, so this example no longer holds.
2. **Coroutine yield dropped.** `Store.first.read` (-O, -Osize): swiftdc `if (x8 == 0) { trap() } else { return }`, with no yield. Ghidra `if (*(long *)(param_2 + 0x10) == 0) SoftwareBreakpoint(…); auVar2._8_8_ = *(param_2 + 0x20); auVar2._0_8_ = 0x928; return auVar2;`. Truth: `ldr x8, [x1, #0x10]; cbz x8, brk; ldr x1, [x1, #0x20]; adr x0, resume; ret` yields items[0].
3. **Leaf clamp and difference.** `Clamped.init` (-O, -Osize): Ghidra recovers `value = min(max(wrappedValue, lo), hi)` exactly, and `readProjected` recovers `in_x2 - in_x1` with the overflow trap. swiftdc prints `return ?` for both. Truth: `cmp x1, x0; csel x8, x1, x0, gt; cmp x2, x8; csel x0, x2, x8, lt`.


## Per-function scores

| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| flat(_:) | nest -O | CORRECT | CORRECT | CORRECT | CORRECT | now `return (arg0.hi - arg0.lo)`: lo in x0, hi in x1, matches `sub x0, x1, x0` (was `return ?`) |
| nested(_:) | nest -O | DECLINED | CORRECT | DECLINED | DECLINED | Ghidra `in_x1 - in_x2`; swiftdc `return ?` |
| C.init() | order -O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `(self.a, self.b) = (0, 0); self.c = 0; return self`: offsets 0x10/0x18/0x20 and x0 = x20 match (was raw x20, `return ?`) |
| rot(_:) | order -O | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `arg0.c = x20`: old a + 1 left as a raw register |
| shift(_:_:) | order -O | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `arg0.b = x21`: old a left as a raw register |
| swapPQ(_:) | order -O | WRONG | CORRECT | CORRECT | PARTIAL | Ghidra takes inout S by value and dereferences `param_1.p` as the pointer; swiftdc `mem128[arg0] = q0` |
| C.init() | order -Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `(self.a, self.b) = (0, 0); self.c = 0; return self`: offsets 0x10/0x18/0x20 and x0 = x20 match (was raw x20, `return ?`) |
| rot(_:) | order -Osize | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `arg0.c = x20`: old a + 1 left as a raw register |
| shift(_:_:) | order -Osize | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `arg0.b = x21`: old a left as a raw register |
| swapPQ(_:) | order -Osize | WRONG | CORRECT | CORRECT | PARTIAL | Ghidra takes inout S by value and dereferences `param_1.p` as the pointer; swiftdc `mem128[arg0] = q0` |
| Model.init() | obs -O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `self._score` = 0, `self._name` = (0, 0xe0…), `ObservationRegistrar.init()`, `return self`: 0x10 and 0x18..0x28 match (was raw x20, `return ?`) |
| getScore(_:) | obs -O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra key path in the witness-table slot; swiftdc registrar offset `?` |
| setScore(_:_:) | obs -O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra key path in the witness-table slot; swiftdc closure argument `?`; now `// 1 store not shown`: the closure's two captures, `stp x19, x20, [sp, #0x20]` at 0x151c, which the view never printed |
| Model.init() | obs -Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `self._score` = 0, `self._name` = (0, 0xe0…), `ObservationRegistrar.init()`, `return self`: 0x10 and 0x18..0x28 match (was raw x20, `return ?`) |
| getScore(_:) | obs -Osize | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra discards the getter's result and returns an outlined epilogue |
| setScore(_:_:) | obs -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Model.init() | obs -Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `score.init(this + 0x10, 0, *this)`: third argument the initializer does not take; swiftdc `name.init(…, ?)`, now `return self` (x0 reloaded from the saved x20; was `return ?`) |
| getScore(_:) | obs -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| setScore(_:_:) | obs -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Clamped.init(wrappedValue:lo:hi:) | pw -O | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `return ?` for the clamp |
| Clamped.wrappedValue.getter | pw -O | DECLINED | CORRECT | DECLINED | DECLINED | folded bare ret (13 symbols); Ghidra labels it readLevel; swiftdc sub_928 now lists the 13 folded symbols, attributes none, `// nothing but a return` |
| Clamped.wrappedValue.setter | pw -O | CORRECT | CORRECT | DECLINED | PARTIAL | tail call to folded Box.level.setter; Ghidra inlines the clamp; swiftdc now `Box.level.setter(self: ?, ?)` (was `(?)`): a bare `b`, x20 and x0 pass through, neither named |
| Clamped.projectedValue.getter | pw -O | DECLINED | CORRECT | DECLINED | PARTIAL | folded with Box.$level.getter; Ghidra `in_x2 - in_x1` with overflow trap; swiftdc sub_188c `readProjected(?)`, then `return // x0 = ?` since 73757ed7 |
| Box.init() | pw -O | WRONG | WRONG | DECLINED | DECLINED | Ghidra returns one word `&MACH_HEADER.cputype + 1` for the three-word Clamped(5, 0, 10); swiftdc `return ?` |
| readLevel(_:) | pw -O | CORRECT | CORRECT | DECLINED | DECLINED | folded bare ret; swiftdc sub_928 lists the folded symbols, no value shown |
| writeLevel(_:_:) | pw -O | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `mem64[arg0] = x8` |
| readProjected(_:) | pw -O | DECLINED | CORRECT | DECLINED | PARTIAL | Ghidra in_x1/in_x2; swiftdc now `// traps on overflow: (x2 - x1)` then `return ?`: `subs x0, x2, x1; b.vs` to the `brk`, operation right, operands raw registers, value not returned by name (was only `return ?`) |
| Observed.count.setter | pw -O | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `(self.count, self.log) = (…, …)` |
| Observed.cached.getter | pw -O | WRONG | CORRECT | CORRECT | PARTIAL | Ghidra unused `Observed *param_1`; swiftdc lazy fill right, `return ?` |
| Observed.init() | pw -O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `(self.count, self.log) = (0, 0)`, lazy storage word 0 and flag byte 1, `return self`: 0x10/0x18/0x20/0x28 match (was raw x20, `return ?`) |
| bump(_:_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now one pair store `(arg0.count, arg0.log) = (arg1, ((arg1 + (arg0.count << 1)) + arg0.log))`: the right side reads the old count, as the single `stp x19, x8, [x20, #0x10]` does (was two statements reading the new count) |
| getLazy(_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Store.init() | pw -O | CORRECT | WRONG | DECLINED | DECLINED | Ghidra `return (Store)0x38` drops the adrp page (0x4038); swiftdc `return ?` |
| Store.first.read | pw -O | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc now `if (x8 == 0) trap() else yield ?` (was `return`): the yield of items[0] is shown, its value unresolved |
| Store.first.modify | pw -O | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra drops the index and stores the frame instead of the subscript result; swiftdc: the subscript call now reads `Array.subscript.modify(self: ?, r0, 0)`: the receiver slot is shown, unproven (x20 is untouched from entry to the `bl` at 0xe84), so the call no longer drops it (was WRONG); frame and index right (`mov x21, x0` / `mov x1, #0x0`), the caller's buffer as raw x19 (`mem64[x19] = r0`), the continuation store `mem64[r0 + 0x20] = x0` through `r0` with the call's result as raw x0, `yield ?` |
| addFirst(_:) | pw -O | WRONG | WRONG | CORRECT | PARTIAL | Ghidra truncates the inout pointer to a byte `(byte)param_1.items`; swiftdc stores raw x8 (the +7 not shown) |
| readFirst(_:) | pw -O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `(byte)param_1.items` byte truncation; swiftdc now `return first.getter(self: arg0.items)`: a bare `b first.getter` with x0 untouched, and Store is its one array word (was `self: ?`) |
| Wrap.init(_:) | pw -O | WRONG | WRONG | DECLINED | DECLINED | Ghidra metadata from param_3 (x2), truth x1, and witness called with (src, meta) |
| Wrap.subscript(dynamicMember:) | pw -O | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `_swift_getAtKeyPath()` with no arguments, param typed Wrap; swiftdc `swift_getAtKeyPath(self, arg0)` right, now followed by `return ?` (was the bare call): the generic result goes out through x8, which the tail-called runtime function writes, so the `?` is true and unresolved |
| Pt.init(x:y:) | pw -O | DECLINED | DECLINED | DECLINED | DECLINED | folded bare ret; neither tool presents it |
| dynY(_:) | pw -O | DECLINED | CORRECT | DECLINED | CORRECT | folded `mov x0, x1`; Ghidra in_x1; swiftdc sub_944 now `return // x0 = arg1`: right value (p.y in x1), no result claim, name still sub_ (was an empty body) |
| Summer.init() | pw -O | DECLINED | DECLINED | DECLINED | DECLINED | folded bare ret |
| Summer.dynamicallyCall(withArguments:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| callSum(_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| SumBuilder.buildBlock(_:) | pw -O | WRONG | CORRECT | CORRECT | CORRECT | Ghidra adds an unused `SumBuilder param_2`; swiftdc: now `return merged ….dynamicallyCall(withArguments:)(arg0)`, exact |
| built(_:_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| hidden(_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| inl(_:) | pw -O | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Clamped.init(wrappedValue:lo:hi:) | pw -Osize | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `return ?` |
| Clamped.wrappedValue.getter | pw -Osize | DECLINED | CORRECT | DECLINED | DECLINED | folded bare ret (13 symbols); Ghidra labels it readLevel; swiftdc sub_928 now lists the 13 folded symbols, attributes none, `// nothing but a return` |
| Clamped.wrappedValue.setter | pw -Osize | CORRECT | CORRECT | DECLINED | PARTIAL | Ghidra inlines the clamp; swiftdc now `Box.level.setter(self: ?, ?)` (was `(?)`) |
| Clamped.projectedValue.getter | pw -Osize | DECLINED | CORRECT | DECLINED | PARTIAL | folded with Box.$level.getter; swiftdc sub_167c `readProjected(?)`, then `return // x0 = ?` since 73757ed7 |
| Box.init() | pw -Osize | WRONG | PARTIAL | DECLINED | DECLINED | Ghidra one-word result from `_OUTLINED_FUNCTION_7(5)`; swiftdc `return ?` |
| readLevel(_:) | pw -Osize | CORRECT | CORRECT | DECLINED | DECLINED | folded bare ret; swiftdc sub_928 lists the folded symbols, no value shown |
| writeLevel(_:_:) | pw -Osize | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `mem64[arg0] = x8` |
| readProjected(_:) | pw -Osize | DECLINED | CORRECT | DECLINED | PARTIAL | Ghidra in_x1/in_x2; swiftdc now `// traps on overflow: (x2 - x1)` then `return ?`: `subs x0, x2, x1; b.vs`, operation right, operands raw (was only `return ?`) |
| Observed.count.setter | pw -Osize | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `(self.count, self.log) = (…, …)`, `self.log = …` |
| Observed.cached.getter | pw -Osize | WRONG | PARTIAL | CORRECT | PARTIAL | Ghidra unused param_1, result through outlined epilogue; swiftdc `return ?` |
| Observed.init() | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `(self.count, self.log) = (0, 0)`, lazy storage word 0 and flag byte 1, `return self`: 0x10/0x18/0x20/0x28 match (was raw x20, `return ?`) |
| bump(_:_:) | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| getLazy(_:) | pw -Osize | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra discards the getter result and returns an outlined epilogue |
| Store.init() | pw -Osize | CORRECT | WRONG | DECLINED | DECLINED | Ghidra `return (Store)0x38` (truth 0x4038); swiftdc `return ?` |
| Store.first.read | pw -Osize | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc now `yield ?` for items[0] (was `return`) |
| Store.first.modify | pw -Osize | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra drops the index and stores the frame; swiftdc: the ramp now ends `yield ?` after `OUTLINED_FUNCTION_12()` (`adrp x0; add x0, x0, #0xdbc` at 0xdac, then `b` to the outlined epilogue `ldp; ldp; ret` at 0x1708 with the yielded address still in x1), so the yield is no longer silently missing (was WRONG); `Array.subscript.modify(self: ?, r0, 0)` with the receiver x20 unproven, the caller's buffer as raw x19 (`mem64[x19] = r0`), the continuation store `mem64[r0 + 0x20] = x0` with the call's result as raw x0 |
| addFirst(_:) | pw -Osize | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `(byte)param_1.items`; swiftdc raw x8 store |
| readFirst(_:) | pw -Osize | CORRECT | WRONG | CORRECT | CORRECT | Ghidra byte truncation; swiftdc now `return first.getter(self: arg0.items)`: a bare `b first.getter` with x0 untouched, and Store is its one array word (was `self: ?`) |
| Wrap.init(_:) | pw -Osize | WRONG | WRONG | DECLINED | DECLINED | Ghidra metadata from param_3 |
| Wrap.subscript(dynamicMember:) | pw -Osize | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `_swift_getAtKeyPath()` with no arguments; swiftdc `swift_getAtKeyPath(self, arg0)` right, now followed by `return ?` (was the bare call): the indirect result is unresolved |
| Pt.init(x:y:) | pw -Osize | DECLINED | DECLINED | DECLINED | DECLINED | folded bare ret |
| dynY(_:) | pw -Osize | DECLINED | CORRECT | DECLINED | PARTIAL | Ghidra in_x1; swiftdc sub_944 `OUTLINED_FUNCTION_13(?, arg1)` |
| Summer.init() | pw -Osize | DECLINED | DECLINED | DECLINED | DECLINED | folded bare ret |
| Summer.dynamicallyCall(withArguments:) | pw -Osize | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra empty-array path returns an opaque outlined call |
| callSum(_:) | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| SumBuilder.buildBlock(_:) | pw -Osize | WRONG | PARTIAL | CORRECT | CORRECT | Ghidra unused param_2; swiftdc: now `return merged ….dynamicallyCall(withArguments:)(arg0)`, exact |
| built(_:_:) | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| hidden(_:) | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| inl(_:) | pw -Osize | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Clamped.init(wrappedValue:lo:hi:) | pw -Onone | CORRECT | PARTIAL | DECLINED | PARTIAL | Ghidra loses the link from max's result to min's input; swiftdc `max(local_58, local_60)`, `min(local_50, local_68)`, `return ?`; now `// 12 stores not shown`: the debug copies of the three arguments and of the result at x29-0x30..-0x8 (0x974..0x99c, 0xa04), none read |
| Clamped.wrappedValue.getter | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Clamped.wrappedValue.setter | pw -Onone | CORRECT | PARTIAL | DECLINED | PARTIAL | Ghidra max→min link lost; swiftdc `self.value = …`; now `// 4 stores not shown`: debug copies of newValue and self (0xa48..0xa58) |
| Clamped.projectedValue.getter | pw -Onone | CORRECT | CORRECT | CORRECT | PARTIAL | swiftdc `return (self.hi - self.lo)` right, now under `// traps on overflow: (x2 - x1)`: `subs x8, x2, x1; cset vs; tbnz` to the `brk`, operation right, but the trap line spells its operands as raw registers where the return names them |
| Box.init() | pw -Onone | WRONG | PARTIAL | DECLINED | PARTIAL | Ghidra returns one word of the three-word Clamped; swiftdc now `backing initializer(?, …)`, `return ?`: the 5 in x0 is no longer shown |
| readLevel(_:) | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `level.getter(self: (?, ?, ?))` |
| writeLevel(_:_:) | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `level.setter(self: arg0, ?)` |
| readProjected(_:) | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `$level.getter(self: (?, ?, ?))` |
| Observed.count.willset | pw -Onone | DECLINED | CORRECT | DECLINED | PARTIAL | Ghidra self as unaff_x20; swiftdc `mem64[x20 + 0x18] = x8`; now `// 4 stores not shown`: debug copies of newValue and self (0xe6c..0xe7c) |
| Observed.count.didset | pw -Onone | DECLINED | CORRECT | DECLINED | PARTIAL | Ghidra self as unaff_x20; swiftdc `mem64[x20 + 0x18] = x8`; now `// 4 stores not shown`: debug copies of oldValue and self (0xecc..0xedc) |
| Observed.count.setter | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `willset(?)`, `self.count = …`, `didset(?)`; now `// 4 stores not shown`: debug copies of newValue and self (0xf8c..0xf9c) |
| Observed.cached.getter | pw -Onone | WRONG | CORRECT | CORRECT | CORRECT | Ghidra unused param_1; swiftdc tests the stored flag byte `== 1` (`ldrb; subs #1; b.eq`), fills from `closure #1 (self)` and returns it or the stored word; now `// 2 stores not shown`: the debug copy of self at x29-0x8 (0x1204, 0x120c), a frame spill |
| closure in Observed.cached.getter | pw -Onone | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `return ?`; now `// 2 stores not shown` (debug copy of the captured self, 0x12dc, 0x12e4) |
| Observed.init() | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `self.count = 0; self.log = 0`, lazy storage word 0 and flag byte 1, `return self`: x0 is a copy of x20 (was raw x0, `return ?`) |
| bump(_:_:) | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| getLazy(_:) | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| Store.init() | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc `[…]`, `return ?` |
| Store.first.read | pw -Onone | CORRECT | CORRECT | DECLINED | PARTIAL | swiftdc now `Array.subscript.getter(self: ?, 0)` (was `(0)`, the array dropped): index 0 in x0, the array in x1 said to be there and not named; `yield ?` for `ldr x1, [x0, #0x8]`; frame stores through raw x8 |
| Store.first.modify | pw -Onone | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra stores the frame where the subscript's continuation goes, no yielded address; swiftdc: the subscript call now reads `Array.subscript.modify(self: ?, r0, 0)`: the receiver slot is shown, unproven (x20 at 0x17e8), so the call no longer drops it (was WRONG); `mem64[x9] = r0` (the caller's buffer, raw), `mem64[r0 + 0x20] = 0` then `= self` (`str xzr` / `mov x9, x20; str x9` at 0x17bc-0x17c4), `mem64[r0 + 0x28] = x0` (the call's result, raw), `yield ?` |
| addFirst(_:) | pw -Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `(byte)param_1.items` and calls the stack buffer as the continuation; swiftdc `mem64[x1] = x9` (the +7 not shown), `resume Store.first.modify(abort: false)`; now `// 2 stores not shown`: the debug copy of the inout pointer (0x1984, 0x198c) |
| readFirst(_:) | pw -Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra byte truncation, `first.read()` with no arguments; swiftdc `first.read(local_38, arg0.items)` (`mov x1, x0`), `resume Store.first.read(abort: false)`, `return ?`; now `// 2 stores not shown`: the debug copy of the array word (0x19dc, 0x19e4) |
| Wrap.init(_:) | pw -Onone | WRONG | WRONG | DECLINED | DECLINED | Ghidra metadata from param_3; swiftdc two unresolved calls and `outlined init with copy of Wrap<A>(?, ?, ?, …)` |
| Wrap.subscript(dynamicMember:) | pw -Onone | DECLINED | CORRECT | CORRECT | PARTIAL | Ghidra self as unaff_x20; swiftdc `return ?` |
| Pt.init(x:y:) | pw -Onone | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `return ?` |
| dynY(_:) | pw -Onone | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra calls the subscript without its self (x20, the stack copy); swiftdc now `Wrap.subscript.getter(self: ?, r0)` (was `(r0)`): the key path in x0 is right, the receiver (`add x20, sp, #0x20`) is said to be there and not named, `return ?`; now `mem64[local_40] = x0` (`str x0, [sp, #0x20]` at 0x1d68: the first word of the Wrap into the receiver slot, raw) under `// 5 stores not shown`: four debug copies (0x1d38..0x1d44) and the second word into the same slot (0x1d6c) |
| Summer.init() | pw -Onone | WRONG | WRONG | DECLINED | DECLINED | Ghidra returns in_x0 for an empty struct |
| Summer.dynamicallyCall(withArguments:) | pw -Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra reduce passes the type metadata where the witness table goes and omits the array (x20); swiftdc `reduce(self: ?, local_50, implicit closure #1 …, 0)`; now `mem64[local_48] = arg0` prints the array stored into the receiver slot (`str x0, [sp, #0x28]` at 0x1de0, x20 = sp+0x28), which was one of the counted stores, and the head reads `// 2 stores not shown` (0x1dc8, 0x1dd8: the debug copy); the receiver is still `self: ?`, `return ?` |
| callSum(_:) | pw -Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `dynamicallyCall()` drops the [1,2,3] array; swiftdc now `dynamicallyCall(withArguments:)(self: ?, [1, 2, 3])`, `return r0`: the `self: ?` that c7903f8 removed is back. The empty Summer passes no register (`bl _finalizeUninitializedArray; str x0, [sp, #0x10]; bl dynamicallyCall`), so the receiver is an unresolved piece again |
| SumBuilder.buildBlock(_:) | pw -Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra unused param_2, reduce args wrong; swiftdc `reduce(self: ?, local_50, implicit closure #1 …, 0)`; now `mem64[local_48] = arg0` prints the array stored into the receiver slot (`str x0, [sp, #0x28]` at 0x2010, x20 = sp+0x28), which was one of the counted stores, and the head reads `// 2 stores not shown` (0x1ff8, 0x2008: the debug copy); the receiver is still `self: ?`, `return ?` |
| built(_:_:) | pw -Onone | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra `f_1()` drops the captured a, b; swiftdc now `return f #1 (?, ?, …)`: x0 and x1 reach f untouched, and it showed `(arg0, arg1)` before |
| f #1 in built | pw -Onone | DECLINED | WRONG | DECLINED | PARTIAL | Ghidra in_x0/in_x1, passes metadata as a second buildBlock argument; swiftdc `buildBlock([…])` |
| hidden(_:) | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |
| inl(_:) | pw -Onone | CORRECT | CORRECT | CORRECT | CORRECT |  |

## Observable macro accessors (outside the totals)

The `@Observable` macro generates these, so RUBRIC.md skips them as stored-property accessors. They are listed because the fixture comment states their behaviour.

| function | build | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| Model.score.getter | obs -O | WRONG | WRONG | CORRECT | PARTIAL | Ghidra adds an unused `Model *param_1` and passes the key path again where `access` takes the witness table; swiftdc `access(self: (self + ?), local_48, r0)` |
| Model.score.setter | obs -O | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra passes the key path as withMutation's witness-table argument; swiftdc compares against raw x19 |
| Model.score.getter | obs -Osize | WRONG | PARTIAL | CORRECT | PARTIAL | Ghidra unused `Model *param_1`, argument-less outlined calls; swiftdc `OUTLINED_FUNCTION_5(getKeyPath(…))`, `OUTLINED_FUNCTION_4(?, …)` |
| Model.score.setter | obs -Osize | CORRECT | PARTIAL | DECLINED | PARTIAL | both show outlined calls; swiftdc compares against raw x19; the outlined call now renders `merged … withMutation(keyPath:_:)(self: ?, swift_getKeyPath(0x14d0, ?), partial apply forwarder for closure #1 …, local_70)`: key path, closure and its stack context right, the receiver (x20) now said to be there and not named |
| Model.score.getter | obs -Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra unused param_1 and `_access(this)` drops the key path; swiftdc `getKeyPath(0x1ff8, ?)`; now `// 2 stores not shown` (debug copy of self, 0xbbc, 0xbc4) |
| Model.score.setter | obs -Onone | CORRECT | WRONG | DECLINED | PARTIAL | Ghidra `_withMutation(this)` drops key path and closure; swiftdc `self._score = …`, closure `?`, `if (error != nil) trap()` for the `cbnz x21` after withMutation, `withMutation(self: self, r0, ?)`; now `shouldNotifyObservers(self: ?, local_60, local_68)` (x20 is still self there, not named) and `// 6 stores not shown`: four debug copies and the closure's two captures (`str x10, [sp, #0x50]; str x9, [sp, #0x58]`) |
