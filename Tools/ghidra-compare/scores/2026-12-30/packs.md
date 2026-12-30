# packs: Ghidra 12.2 vs swiftdc, scored against the binaries

> Re-scored 2026-11-13b: swiftdc columns only, against `2026-11-13b/renders/`, by `2026-11-13b/scores/RUBRIC.md` and its addendum. Ghidra's columns are copied unchanged. A row whose swiftdc text did not change keeps its old scores. 13 rows changed score, none for the worse.

> Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 54 rows were examined (most are folded `sub_` aliases that now list their symbols but still recover nothing). 8 changed score, all upward, none for the worse: `KC.init` (s3 Onone) and `Base.init` (g Onone) now `return self`; `GD.init` (g2 O, evo) now names self and returns it; `useSub` (c O) shows the receiver slot; `Pair.init` (g Onone) and `anyPack` (g2 O, evo) show the outlined copy they used to drop. The per-build table also gains the swiftdc interface cells that were missing from ten of its rows.

> Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. 54 rows were examined. 20 changed score, all upward, none for the worse, and no interface cell moved. Seven bodies went from WRONG to CORRECT: useOpaque and useColl (c O, Onone) now pass the opaque result buffer as `self` and to the destroy, obj (g2 O, evo) now returns `swift_unknownObjectRetain(arg0)`, and compo (g evo) names its witness call's `self: arg0`. Seven went from WRONG to PARTIAL: firstEq (all four g builds) and hashFirst (g Onone, evo) now name their receivers but leave the result or a destroy unresolved, and Pair.area (g evo) ends `return // x0 = ?` instead of a bare `return`. Six went from PARTIAL to CORRECT: isInt (g O, Onone, evo) casts the named temp `buffer0`, and compo (g O, Onone, Osize) returns the area witness call on `self: arg0`. The other 34 rows only gained names that were checked against the disassembly (`buffer0`, `self: ?`, a do-while loop, `return // x0 = ?` on an init/deinit alias) and keep their scores.

> **Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 23 rows were examined. 18 changed score, 16 up and 2 down, and no interface cell moved. Thirteen bodies went from DECLINED to CORRECT because a one- or two-instruction leaf now returns its value instead of `return ?`: K.subscript(i) `return (arg0 + 1)` and both generic subscripts `return 7` and `return 8` at all three s3 builds, KC.subscript(i) `return (arg0 + 2)` at s3 Onone and Osize, and S2's static subscript `return 4` at g2 O and evo. Three went from WRONG to CORRECT because a tail call is now returned: KC.subscript(i) at s3 O returns its specialization's call, and sup (g2 O, evo) ends `return swift_retain(arg0)`. Two went down, from DECLINED to WRONG: S2.subscript(i:j:) (g2 O, evo) now renders `return (arg0 + arg1)`, which is the right sum but drops the overflow trap the binary has (`adds x0,x0,x1; b.vs` -> `brk #1`), the same defect makeColl is scored WRONG for. The other five rows keep their scores: Wrap.double (g2 evo) now returns `(self[0x0] << 1)` but still tests raw x8, and anySeq (all four g builds) only turned a raw register in a store into `?`. Example 2 under "Where Ghidra beats swiftdc" below predates this revision: of the leaves it lists, only countDict and sizeOf still render `return ?`.

> **Re-score 2026-12-07: swiftdc columns re-scored at revision f5d702d3 for the functions whose render changed; Ghidra columns are copied unchanged.** 5 rows were examined: firstEq at all four g builds and ident at g Onone. 1 changed score, up, and none went down; no interface cell moved. ident at g Onone went from PARTIAL to CORRECT on body: after `initializeWithCopy(&result, arg0)` it now ends `return result`, the indirect-result buffer it just filled (x8 is passed as the copy's destination, then `ret`), where it ended `return ?`. firstEq keeps PARTIAL at every level. Its Optional metadata accessor now shows its second argument, `swift_getAssociatedTypeWitness(0, ?, type metadata for A, …Sequence.Element)`, which matches the binary (x1 is the witness call's result, x2 is A's metadata), but the `==` operands and the result are still unresolved. The other changed functions (`_OUTLINED_FUNCTION_37` at g Osize) are not scored rows.

> **Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 8 rows were examined: describe (all four g builds), Store.subscript getter (g O, Osize, evo) and Wrap.double (g2 O). 1 changed score, down: Wrap.double (g2 O) went from DECLINED/PARTIAL to WRONG/WRONG. It now ends `return (type metadata for Self << 1)`, but the method of `extension Wrap where T == Int` is concrete and takes no metadata: x0 is self.v (`cmn x0, x8; b.mi; lsl x0, x0, #1; ret` at 0xc44), so the true result is `self.v << 1`. The cause is 17dbfc33 (issues.md same-type-extension-self-metadata). describe's two witness calls are now named (`Named` table at [x0+0x20], `Shape` at [x0+0x28], slot +8), true, and the body stays PARTIAL; the Store.subscript getter's found-flag test reads `bit 0 of ?` for raw `w1` and stays WRONG for the dropped nil zeroing.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 3 rows were rewritten and 3 function-builds changed score (interface/body), none down: countDict (C/D to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed since 2026-12-16 (facc1c96); Ghidra columns are copied unchanged.** 127 functions changed text; 38 are scored rows and the other 89 (value witnesses, accessors, witness thunks, specializations, metadata functions, `sub_` helpers) are not. 17 rows changed score, 16 up and 1 down, all on the body; no interface cell moved. Two went from WRONG to CORRECT because the overflow trap is now stated on named operands: S2.subscript(i:j:) (g2 O, evo) reads `// traps on overflow: (arg0 + arg1)` above `return (arg0 + arg1)` (`adds x0,x0,x1; b.vs` -> `brk #1`). Five more went from WRONG to PARTIAL on the same line: makeColl at g O, Osize and evo names `(arg0 + 1)` and stays PARTIAL for the `return ?` of its indirect result, and makeColl and packCount at g Onone state the trap on a raw register (`(x0 + 1)`, `(x8 + 1)`). Four went from WRONG to PARTIAL because the dropped accumulation is now declared: sumAny at g O, Osize and evo lists x19 as carried between passes and states `// traps on overflow: (x19 + x8)`, and at g Onone, where the sum lives in the frame, the store of the sum to `t` (0x16d4) is among its five counted stores and the trap reads `(x8 + x9)`; the returned sum is still `return ?`. Three went from WRONG to PARTIAL because a tail call is now followed by `return ?`: Store.init (g O, Osize) and makeShape (g evo). Two went from WRONG to PARTIAL because the dropped receiver is now a shown, unproven slot: useSub (c Onone) `subscript.getter(self: ?, ?, ?)` and useKC (s3 Onone) `3 * S3.KC.subscript.getter(self: ?, arg1)`. One went down, from CORRECT to PARTIAL: useKC (s3 Osize) now renders `S3.KC.subscript.getter(self: ?, arg1)` where it rendered `getter(arg1)`; the binary never sets x20 there, and the unproven slot is an unresolved piece. The other 21 rows keep their scores: they gained a `// N stores not shown and not explained` head (usePack at c O and Onone, pairEq at c Onone, anyPack at g2 O and evo, and Box.init, anySeq, Store.subscript, isInt and describe at g Onone) or `// carried between passes` lists (allEq and PB.init at g2 O and evo, packWrap and Box.init at the g builds), each checked against the audit and the loop's instructions. isInt (g Onone) stays CORRECT: its three counted stores are debug slots that are written and never read. This paragraph does not update the totals tables or the WRONG-class list below, which still describe 2026-12-16.

**Re-score 2026-12-30, second pass at f62df494: swiftdc columns re-scored for the functions whose render changed since ab6dbc69; Ghidra columns are copied unchanged.** 7 functions changed text; 2 are scored rows (Store.subscript getter at g O and g Osize) and the other 5 (the `__RawDictionaryStorage.find` specialization at g O, Osize and evo, the `Dictionary.init(dictionaryLiteral:)` specialization at g O and evo) are not. The only change is `find(self: ?, ?)` where the call printed `find(?)`: the receiver slot is shown, unproven (the real self is x20, `mov x20, x3` before the `bl`). Both rows changed score, up, body WRONG to PARTIAL, and no interface cell moved. The cause is not this change. Re-read from scratch, both renders show the nil zeroing the rows were held WRONG for: `mem128[local_50] = (0, 0); mem128[local_50 + 0x10] = (0, 0)` under `loc_1be8` (O) and `loc_18e0` (Osize), which is `movi.2d v0, #0; stp q0, q0, [sp]` on the not-found path; the ab6dbc69 render had the same lines, so the earlier note was stale. Everything else shown is right or unresolved (`?` key, raw x8 count test, `return ?`), so PARTIAL. No row went down and none is newly WRONG. The Store.subscript getter at g evo did not change in this pass and was not re-scored; its render shows the same zeroing and `find(self: self.d, ?)`, so its WRONG note looks stale too.

Fixtures: `abi2/packs/` g.swift (O, Onone, Osize, evo), g2.swift (O, evo), c.swift (O, Onone; client of G), s3.swift (O, Onone, Osize), t.swift (O), t2.swift (O, Onone), hc.swift (O; client of H), f.swift (evo). 206 function-builds scored. Truth: source comments plus `llvm-objdump -d` read by hand, `nm` for aliases, `dyld_info -fixups` for callees.

Scope: user-written functions, inits, methods, subscripts and computed getters. Skipped: synthesized stored-property accessors, derived `==`, protocol witness thunks, value witnesses, metadata accessors, `__allocating_init`/deinit, outlined helpers, specializations the compiler cloned, `variable initialization expression`. f.swift has only one user function (`Base.init`). No standalone `ident<Int>` specialization symbol exists in any build.

Conventions, applied identically to both tools:
- Type metadata, witness tables and the x8 indirect-result pointer are not required arguments, but anything shown must be right.
- A dropped value argument is WRONG. That includes the swiftself receiver in x20 of a witness or method call.
- A raw register (`in_xN`, `extraout_xN`, swiftdc `xN`) standing for a parameter makes the interface DECLINED. In a body it makes the body PARTIAL.
- A tail call whose value is the result is WRONG when it is rendered without returning that value. So is a Ghidra `void` prototype on a function that returns a value: that is WRONG on both axes.
- A body of only `return ?` is DECLINED.
- Several symbols aliased at one address (identical code folded): a tool that prints the function under another alias's name, or as an unnamed `sub_`, is DECLINED/DECLINED for that function. Exception (addendum): a `sub_` that ends `return // x0 = <value>` has its body judged on that value; its interface stays DECLINED.
- A zero-sized `self` shown or omitted is neutral.

## Totals (206)

| tool / axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|
| Ghidra interface | 125 | 0 | 21 | 60 |
| Ghidra body | 62 | 49 | 81 | 14 |
| swiftdc interface | 159 | 0 | 1 | 46 |
| swiftdc body | 75 | 70 | 20 | 41 |

Previous swiftdc totals: 2026-12-07 interface 159 / 0 / 0 / 47, body 75 / 71 / 19 / 41; 2026-12-05 interface 159 / 0 / 0 / 47, body 74 / 72 / 19 / 41; 2026-12-03 interface 159 / 0 / 0 / 47, body 58 / 72 / 20 / 56; 2026-11-30 interface 159 / 0 / 0 / 47, body 45 / 71 / 34 / 56; 2026-11-13b interface 157 / 0 / 0 / 49, body 41 / 69 / 38 / 58; 2026-11-13 interface 157 / 0 / 0 / 49, body 29 / 69 / 44 / 64.

Per build (C/P/W/D):

| build | n | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body |
|---|---|---|---|---|---|
| g O | 27 | 16/0/2/9 | 5/8/13/1 | 21/0/0/6 | 5/12/4/6 |
| g Onone | 27 | 16/0/2/9 | 5/7/15/0 | 26/0/0/1 | 8/14/3/2 |
| g Osize | 27 | 15/0/3/9 | 5/11/10/1 | 21/0/0/6 | 4/13/4/6 |
| g evo | 27 | 16/0/3/8 | 4/10/13/0 | 21/0/0/6 | 7/10/4/6 |
| g2 O | 25 | 12/0/2/11 | 10/5/5/5 | 12/0/0/13 | 10/5/1/9 |
| g2 evo | 25 | 12/0/2/11 | 10/5/5/5 | 13/0/0/12 | 10/5/1/9 |
| c O | 7 | 5/0/1/1 | 0/0/7/0 | 7/0/0/0 | 3/4/0/0 |
| c Onone | 7 | 5/0/2/0 | 0/0/7/0 | 7/0/0/0 | 3/3/1/0 |
| s3 O | 8 | 8/0/0/0 | 7/1/0/0 | 7/0/0/1 | 6/1/0/1 |
| s3 Onone | 8 | 8/0/0/0 | 6/1/1/0 | 8/0/0/0 | 6/1/1/0 |
| s3 Osize | 8 | 8/0/0/0 | 7/1/0/0 | 7/0/0/1 | 6/1/0/1 |
| t O | 4 | 1/0/2/1 | 1/0/2/1 | 4/0/0/0 | 3/1/0/0 |
| t2 O | 2 | 1/0/0/1 | 1/0/0/1 | 2/0/0/0 | 2/0/0/0 |
| t2 Onone | 2 | 0/0/2/0 | 0/0/2/0 | 2/0/0/0 | 2/0/0/0 |
| hc O | 1 | 1/0/0/0 | 0/0/1/0 | 1/0/0/0 | 0/1/0/0 |
| f evo | 1 | 1/0/0/0 | 1/0/0/0 | 0/0/0/1 | 0/0/0/1 |

Where the WRONG cells come from:
- swiftdc's 19 WRONG bodies fall into these classes:
  - 2 drop an x20 receiver (useSub at c Onone, useKC at s3 Onone). Ghidra drops the same receiver in both. The 2026-12-03 revision names the receiver as a stack buffer (`area(self: buffer0)`) or a witness call's `self: arg0` in useOpaque, useColl, firstEq, hashFirst and compo, which left this class.
  - 3 are tail calls rendered without `return`: Store.init (g O, Osize) and makeShape (g evo). KC.subscript (s3 O) and sup (g2 O, evo) now return their tail calls and left this class at efecd5db, as obj did before.
  - 7 drop an overflow trap (`adds; b.vs` -> `brk` in makeColl and packCount, and from efecd5db in S2.subscript(i:j:) at g2 O and evo, which used to be `return ?`).
  - 3 drop the nil zeroing of the cast source on Store.subscript's not-found path (O, Osize, evo).
  - 4 lose sumAny's `t += x` accumulation and the returned sum. Pair.area at evo now ends `return // x0 = ?` and left this class.
- Ghidra's 81 WRONG bodies are mostly argument loss. It drops x20 self on witness and method calls everywhere, and it shows value-witness and runtime calls with empty argument lists: `(**(vwt+0x10))()`, `_packCount()`, `_swift_dynamicCast()`. It also has `void` on tail calls, the small string "x" rendered as `section_00000068.segname`, and metadata passed where `&a` goes in `Pair.init` calls.
- swiftdc's 47 DECLINED interfaces are aliased symbols printed as `sub_XXX`, plus bodies that read the pack count or self as a raw register. Its 41 DECLINED bodies are aliased `sub_` renders, unresolved indirect calls and jumps, and the `return ?` leaves that remain (`ldr x0,[x0,#0x10]` in countDict, sizeOf, Sq.init at Onone); the `add x0,x0,#1` and `mov w0,#7` leaves now return their values.

## Most telling examples

### Where swiftdc beats Ghidra

1. **someParam, c O.** Source: `x.area()`. The asm does `mov x20, x0; mov x0, x1; mov x1, x2; bl area`.
   - Ghidra: `__int64 _someParam(void) { _Var1 = G::Shape::area(); return _Var1; }`. That is no parameter and no receiver.
   - swiftdc: `return dispatch thunk of G.Shape.area(self: arg0)`. Exact.
2. **IntC.first getter, g O/Osize/evo.** Source: `"x"`. The asm is `mov w0,#0x78; mov x1,#0xe100000000000000`.
   - Ghidra: `SVar1.bridgeObject = 0xe100000000000000; SVar1.str = section_00000068.segname;`. That is a false symbol.
   - swiftdc: `return "x"`.
3. **f, t O.** Source: `g(x &+ 1)`, lowered as `add x0,x0,#1; b g`.
   - Ghidra: `void __s1T1fyS2iF(long param_1) { __s1T1gyS2iF(param_1 + 1); return; }`. The result is lost.
   - swiftdc: `return T.g((arg0 + 1))`.
   - The same pattern recurs in `h` at t2 Onone. Ghidra gives `void … { _labs(param_1); return; }`, swiftdc gives `return labs(arg0)`.

### Where Ghidra beats swiftdc

1. **makeColl, g O/Onone/Osize/evo.** Source: `[n, n + 1]`. The asm is `adds x8, x20, #0x1; b.vs -> brk #1`.
   - Ghidra: `if (SCARRY8(param_1,1)) { SoftwareBreakpoint(…) } *(lVar3 + 0x28) = param_1 + 1;`.
   - swiftdc: `mem64[x0 + 0x28] = (arg0 + 1)`. The trap is silently gone.
2. **Small leaves, s3 all levels, countDict and sizeOf.** For `K.subscript(i) -> i &+ 1`, the asm is `add x0,x0,#1; ret`.
   - Ghidra: `return param_1 + 1;`.
   - swiftdc: `return ?`.
   - The same happens with `countDict`: Ghidra gives `return *(param_1 + 0x10)`, swiftdc gives `return ?`. It also happens in both generic subscripts (7 and 8) and in `KC.init` at Onone.
3. **sumAny, g O.** Source: `for x in s { t += x }; return t`.
   - Ghidra: `do { …next(); if (local_60 == 1) { destroy; return lVar6; } bVar4 = SCARRY8(lVar6,local_68); lVar6 += local_68; } while (!bVar4); trap`. It drops makeIterator's receiver but keeps the sum, the trap and the result.
   - swiftdc: `while (true) { next(self: …); if (w8 == 1) break }; return ?`. The accumulation and the trap are missing.

## Per-function table

| function | level | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| useOpaque | c O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra drops area()'s self (x20 = the opaque result buffer): `G::Shape::area()`; swiftdc now `area(self: buffer0)` and `destroy(buffer0)`, buffer0 being that buffer |
| useColl | c O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra drops count getter's self (x20 = buffer); swiftdc now `count.getter(self: buffer0)` and `destroy(buffer0)` |
| openIt | c O | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra `(void)` on in_x0, `area()` without self; swiftdc `area(self: __swift_project_boxed_opaque_existential_1(?, ?))` |
| pairEq | c O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `Pair::init(buf, lVar3, &local_50, Int)`: passes the Pair<Int> metadata where &a goes, a dropped; swiftdc `init(a:b:)(?, ?)` x2, `==(buffer1, buffer0)` (right order), `return r0 & 1` |
| someParam | c O | WRONG | WRONG | CORRECT | CORRECT | Ghidra `(void)` though x0..x2 are read, `area()` without self; swiftdc `area(self: arg0)` |
| usePack | c O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `_packCount()` drops the value pack, count 3 and metadata pack; swiftdc `packCount(local_38, 3, local_70)` with two of the three value-pack words and the Int and String metadata words stored, now headed `// 4 stores not shown and not explained`: the audit lists 0x8fc (the 1), 0x91c (2.0), 0x934 (the third pack word) and 0x944 (Double metadata). The "a" pair store at 0x90c is neither shown nor counted (the audit classes it a reloaded frame slot) |
| useSub | c O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops the getter's self (x20 = s): `get_subscript(param_2, Int)`; swiftdc now `subscript.getter(self: ?, ?, ?)` (receiver slot shown, all operands unresolved), `return ?` |
| useOpaque | c Onone | CORRECT | WRONG | CORRECT | CORRECT | Ghidra drops area()'s self and passes chkstk's "result" to makeShape; swiftdc now `area(self: buffer0)` and `destroy(buffer0)` |
| useColl | c Onone | CORRECT | WRONG | CORRECT | CORRECT | Ghidra drops count getter's self; swiftdc now `count.getter(self: buffer0)` and `destroy(buffer0)` |
| openIt | c Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra `(void)` with x0 read, `project()` and `area()` with no args; swiftdc `area(self: project(?, ?))` |
| pairEq | c Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra first `Pair::init(lVar3, &local_28)`: metadata in the &a slot, a dropped; swiftdc init args `?`, `==(buffer1, buffer0)`; now headed `// 2 stores not shown and not explained` (0x8d4, 0x960: the zero and the copy of `a` in its debug slot) |
| someParam | c Onone | WRONG | WRONG | CORRECT | CORRECT | Ghidra `(void)`, `area()` without self |
| usePack | c Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `_packCount()` with no args; swiftdc `packCount(local_28, 3, local_60)` plus a bare `"a"` statement; now headed `// 7 stores not shown and not explained` (0xa68 the 1, 0xaa0 the string's second word, 0xaa4 and 0xab4 pack words 2 and 3, 0xab0 the 2.0, 0xad0 and 0xadc String and Double metadata) |
| useSub | c Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops self (x20 = s) and shows `_swift_bridgeObjectRetain()` with no arg; swiftdc now `subscript.getter(self: ?, ?, ?)` (was `getter(?, ?)`, the receiver dropped): the receiver slot is shown, unproven, every operand unresolved, `return ?` |
| K.init | s3 O | CORRECT | PARTIAL | CORRECT | PARTIAL | empty struct: Ghidra `return in_x0`, swiftdc `return ?` |
| K.five getter | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | |
| K.subscript(i) | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return (arg0 + 1)` (`add x0,x0,#1`; was `return ?`) |
| K.subscript<T>(t) | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 7` (`mov w0,#7`; was `return ?`) |
| KC.init | s3 O | CORRECT | CORRECT | DECLINED | DECLINED | aliased with KC.deinit at 0x814; Ghidra `return this`, swiftdc `sub_814`, now only `return // x0 = ?` |
| KC.subscript(i) | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | tail call to the specialization (`b`): Ghidra inlines `return param_1 + 2`; swiftdc now `return specialization…getter(arg0)` (was the call with no `return`), and the specialization itself renders `return (arg0 + 2)` (`add x0,x0,#2`) |
| KC.subscript<T>(g:) | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 8` (`mov w0,#8`; was `return ?`) |
| useKC | s3 O | CORRECT | CORRECT | CORRECT | CORRECT | |
| K.init | s3 Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | empty struct: Ghidra `return in_x0`, swiftdc `return ?` |
| K.five getter | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| K.subscript(i) | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return (arg0 + 1)` (`adds x0,x0,#1`, no overflow branch; was `return ?`) |
| K.subscript<T>(t) | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 7` (`mov w0,#7`; was `return ?`) |
| KC.init | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return self` (`mov x0, x20`) |
| KC.subscript(i) | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return (arg0 + 2)` (`adds x0,x0,#2`, no overflow branch; was `return ?`) |
| KC.subscript<T>(g:) | s3 Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 8` (`mov w0,#8`; was `return ?`) |
| useKC | s3 Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops the receiver k (x20 = x0) of `kc[i]`: `KC::get_subscript(param_2) * 3`; swiftdc now `3 * S3.KC.subscript.getter(self: ?, arg1)` (was `getter(arg1)`, the receiver dropped): the receiver slot is shown, unproven (`mov x20, x0` before the `bl`) |
| K.init | s3 Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | empty struct: Ghidra `return in_x0`, swiftdc `return ?` |
| K.five getter | s3 Osize | CORRECT | CORRECT | CORRECT | CORRECT | |
| K.subscript(i) | s3 Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return (arg0 + 1)` (`add x0,x0,#1`; was `return ?`) |
| K.subscript<T>(t) | s3 Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 7` (`mov w0,#7`; was `return ?`) |
| KC.init | s3 Osize | CORRECT | CORRECT | DECLINED | DECLINED | aliased with KC.deinit at 0x7c4; swiftdc `sub_7c4`, now only `return // x0 = ?` |
| KC.subscript(i) | s3 Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return (arg0 + 2)` (`add x0,x0,#2`; was `return ?`) |
| KC.subscript<T>(g:) | s3 Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 8` (`mov w0,#8`; was `return ?`) |
| useKC | s3 Osize | CORRECT | CORRECT | CORRECT | PARTIAL | self is dead here (x20 not set); swiftdc now `S3.KC.subscript.getter(self: ?, arg1)` (was `getter(arg1)`): the unproven receiver slot is an unresolved piece, so the body loses its CORRECT; `return (r0 + (r0 << 1))` is right (`add x0, x0, x0, lsl #1`) |
| g | t O | CORRECT | CORRECT | CORRECT | CORRECT | |
| f | t O | WRONG | WRONG | CORRECT | CORRECT | tail call `b g`: Ghidra `void`, `g(param_1 + 1)` with no return; swiftdc `return T.g((arg0 + 1))` |
| dynAny | t O | WRONG | WRONG | CORRECT | PARTIAL | tail call to swift_getDynamicType: Ghidra `void`; swiftdc now returns the call (was no `return`), still `project(?, ?)` and metadata `?` |
| metaOf | t O | DECLINED | DECLINED | CORRECT | CORRECT | Ghidra: not emitted (single `b` to the stub); swiftdc now `return swift_getObjectType(arg0)` (was no `return`) |
| h | t2 O | CORRECT | CORRECT | CORRECT | CORRECT | labs inlined to `cmp; cneg`: both give the absolute value |
| metaInt | t2 O | DECLINED | DECLINED | CORRECT | CORRECT | Ghidra: not emitted; swiftdc now `return swift_getObjectType(arg0)` (was no `return`) |
| h | t2 Onone | WRONG | WRONG | CORRECT | CORRECT | Ghidra `void`, `_labs(param_1)` with result dropped; swiftdc `return labs(arg0)` |
| metaInt | t2 Onone | WRONG | WRONG | CORRECT | CORRECT | Ghidra `void (void)`, `_swift_getObjectType()` with no arg; swiftdc now `return swift_getObjectType(arg0)` (was the call then `return ?`) |
| cl | hc O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops area's self (x20 = buffer): `area(lVar2, uVar3)`; swiftdc now `area(self: buffer0)`, destroy still an unresolved call, `return r0` |
| Sq.init(s:) | g O | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc: aliased with Sq.s.getter/IntC.init at 0x978, rendered `sub_978` with no body |
| Sq.area | g O | CORRECT | CORRECT | CORRECT | CORRECT | |
| packCount | g O | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra `(void)`, `return in_x1`; swiftdc trap structure right on raw x1, `return ?`; swiftdc interface: body reads raw x1 (pack count) for a parameter |
| packWrap | g O | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra loop (copy, then storeEnumTag(…,0,1,T)) right on raw in_x0/in_x1/in_x8; swiftdc unresolved calls, loop on raw x19; swiftdc interface: body reads raw x1 (pack count) for a parameter; the loop is now headed `// carried between passes, updates not shown: x19, x20, x21, x24` (the count and three post-indexed pointers), true |
| Box.init | g O | DECLINED | WRONG | DECLINED | PARTIAL | Ghidra empty-pack initializeWithCopy `(**(vwt+0x10))()` with no args, returns destroy()'s result as the Box; swiftdc raw-register copy loops, copy and destroy now name the temp buffer0, other calls unresolved, `return ?`; swiftdc interface: body reads raw x20 (copy of the pack count) for a parameter; each loop is now headed by its carried registers (outer x28; the scalar copy x8, x9, x10; the vector copy x8, x9, x10; the destroy loop x20), all written in the loop as listed |
| makeShape | g O | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra `*in_x8 = param_1`; swiftdc `mem64[&result] = arg0; return ?` |
| makeColl | g O | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra header words as `_DAT_`/`_UNK_` globals, trap kept; swiftdc now `// traps on overflow: (arg0 + 1)` above the store (`adds x8, x20, #0x1; b.vs` -> brk, x20 = arg0; was silently dropped), header `(2, 4)` and both element stores right; `return ?` for the indirect result keeps it PARTIAL |
| sumAny | g O | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops makeIterator()'s self (x20), keeps sum and trap; swiftdc `makeIterator(self: buffer0)`, now `// carried between passes, updates not shown: x19` (the sum: `adds x19, x19, x8`) and `// traps on overflow: (x19 + x8)` (`b.vc` back, else brk) on raw registers; the nil test is raw w8 and the sum is `return ?` |
| anySeq | g O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `get_description()` drops self (&n) and stores the cache variable address as the witness table (`in_x8[4] = puVar4`); swiftdc `description.getter(self: local_38)`, stores via raw x0/x22; the `[String]` metadata stored at result+0x18 is now `?` (was raw x0) |
| firstEq | g O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops the receiver of the first makeIterator(); swiftdc now names every receiver and temp (`makeIterator(self: buffer7)`, `next(self: buffer8)`, …), copies, nil tests and destroys right; `==` operands and the result unresolved (`return ?`) |
| Pair.init(a:b:) | g O | CORRECT | CORRECT | CORRECT | DECLINED | Ghidra initializeWithTake(result, a) then tail (result+offset(b), b, T) with x8 as param_1; swiftdc one unresolved call and an unresolved jump |
| Pair.area (T == Int) | g O | DECLINED | PARTIAL | CORRECT | PARTIAL | Ghidra `(void)`, a*b with trap on in_x0/in_x1; swiftdc trap test on raw x8/x0, `return ?` |
| IntC.first getter | g O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra renders the small string "x" as `str = section_00000068.segname` |
| IntC.init | g O | DECLINED | DECLINED | DECLINED | DECLINED | aliased at 0x978: Ghidra names it Sq.init only, swiftdc `sub_978` |
| hashFirst | g O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops self (x20 = c) of the `first` witness call and of `get_hashValue()`; swiftdc now `first` witness(self: arg0), `hashValue(self: buffer0)`, destroy an unresolved call |
| Store.init | g O | CORRECT | WRONG | CORRECT | PARTIAL | tail call into Store.d's initializer: Ghidra `Dictionary::_init()` drops the empty-literal argument; swiftdc now the call then `return ?` (was the call with no `return`): a result is claimed and not named |
| Store.subscript getter | g O | WRONG | WRONG | CORRECT | PARTIAL | Ghidra types x2 as `Store as`, self read as raw in_x3, `_find()`/`_swift_dynamicCast()`/storeEnumTag with no args; swiftdc renders the nil zeroing of the not-found path, `mem128[local_50] = (0, 0); mem128[local_50 + 0x10] = (0, 0)` at `loc_1be8` (`movi.2d v0; stp q0, q0, [sp]` at 0x1be8, reached from `cbz x8` and `tbz w1, #0`), so nothing is dropped (was WRONG); `find(self: ?, ?)` now shows the receiver slot (real self is x20 = x3, the dictionary), count test on raw x8, `if (bit 0 of ? clear)`, `outlined init with copy of Any(?, local_50, …)`, the cast right (`swift_dynamicCast(&result, local_50, …, ?, 6)`), the tag store an unresolved indirect call, `return ?` |
| countDict | g O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc: now `return arg0.count` for `ldr x0,[x0,#0x10]` (was `return ?`) |
| ident | g O | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra generic tail call `initializeWithCopy(param_1)` drops src and T; swiftdc Int path `mem64[&result] = x9` raw, `return ?` |
| sizeOf | g O | DECLINED | PARTIAL | CORRECT | DECLINED | Ghidra `(void)`, vwt size via in_x1; swiftdc `return ?` |
| dynType | g O | WRONG | WRONG | CORRECT | CORRECT | tail call to swift_getDynamicType: Ghidra `void`; swiftdc now `return swift_getDynamicType(arg0, type metadata for A, false)` (was no `return`) |
| isInt | g O | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra copy source is raw `extraout_x1`; swiftdc now `copy(buffer0, arg0)`, `return (buffer0 as? Int) != nil` |
| asShape | g O | CORRECT | PARTIAL | CORRECT | PARTIAL | both: cast plus nil zeroing right; Ghidra copy source raw `extraout_x1`, swiftdc `buffer0 as? Shape` but the cast's store into the result is not shown, `return ?` |
| describe | g O | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra: name/area witness calls lose self, `append(SVar4, in_x2:in_x3)` with garbage operands; swiftdc witness calls unresolved, `append(self: local_50, r0)` right, `return ?` |
| compo | g O | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `(*(param_4+8))(param_2,param_4)` drops self x20 = x; swiftdc now `return Shape requirement 0 witness(self: arg0, …)` (wt+8, area) |
| Base.init | g O | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc: aliased with Base.deinit at 0x1ed8, `sub_1ed8` now only `return // x0 = ?` |
| clsComp | g O | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra `(*(in_x1+8))(*in_x0)` drops self (x20 = &x); swiftdc unresolved call, `return ?` |
| Sq.init(s:) | g Onone | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc `return ?` for `return s` |
| Sq.area | g Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| packCount | g Onone | DECLINED | PARTIAL | CORRECT | PARTIAL | Ghidra loop right but over in_x1; swiftdc `while (x9 != 0) { j += 1; i += 1 }` now carries `// traps on overflow: (x8 + 1)` (`adds x8, x8, #0x1; cset vs; tbnz` -> brk; was silently dropped) on raw x8, `return ?` |
| packWrap | g Onone | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra's initializeWithCopy into the temp shows no arguments `(**(vwt+0x10))()`; swiftdc three unresolved calls in a loop on raw x8; now headed `// carried between passes, updates not shown: x0` (x0 is rewritten every pass, `mov x0, sp` and the reload at 0xc08, though nothing reads it at the loop head; the index itself lives in a frame slot) |
| Box.init | g Onone | DECLINED | WRONG | DECLINED | PARTIAL | Ghidra returns `local_d0` (a stack address) as the Box though the result is indirect; swiftdc unresolved calls, raw-register loops; swiftdc interface: body reads raw x1 (pack count) for a parameter; now headed `// 7 stores not shown and not explained` (debug-slot stores at 0x10c0, 0x10c4, 0x10c8, 0x10d0, 0x1200, 0x1260, 0x1264) |
| makeShape | g Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra `*in_x8 = Sq.init(n).s`; swiftdc `G.Sq.init(s:)(arg0)` then `mem64[&result] = arg0` (was raw x0; the stored x0 is the call's result, which equals arg0 because Sq.init returns x0 untouched), `return ?` |
| makeColl | g Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra full (elements, overflow trap, finalize) with in_x8; swiftdc now `// traps on overflow: (x0 + 1)` (`adds x8, x0, #0x1; cset vs; tbnz` -> brk; was silently dropped) on raw x0, then `[…]`, `mem64[&result] = x0`, `return ?` |
| sumAny | g Onone | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops the receiver (x20) of makeIterator() and next(); swiftdc `makeIterator(self: ?)`, now `// 5 stores not shown and not explained` (the audit lists 0x16d4, the store of the sum to `t`, with four debug-slot stores; the two spill slots that carry the sum round the loop, 0x16dc and 0x16e0, are frame spills it does not count) and `// traps on overflow: (x8 + x9)` (`adds x8, x8, x9; cset vs; tbnz` -> brk) on raw registers; the sum is `return ?` |
| anySeq | g Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra stores the [String] metadata into the witness-table slot (`in_x8[4] = lVar3`; binary stores the accessor's result); swiftdc `[…]`, the result's metadata and witness-table words (result+0x18, +0x20) now `?` (were raw x0/x9), buffer word still raw x0; now headed `// 2 stores not shown and not explained` (0x1888, 0x188c: `n`'s debug slot) |
| firstEq | g Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra renders makeIterator() and next() with no receiver; swiftdc now `makeIterator(self: buffer7)`, `next(self: buffer8)` etc., nil tests and element copies right, `==` operands and `return ?` unresolved |
| Pair.init(a:b:) | g Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra's first initializeWithCopy has no arguments; swiftdc now shows `outlined init with copy of G.Pair<A>(?, ?, ?, ?, …)` (0x24d8) among four unresolved witness calls, `return ?` |
| Pair.area (T == Int) | g Onone | DECLINED | PARTIAL | CORRECT | PARTIAL | Ghidra `(void)`, in_x0*in_x1 with trap; swiftdc `if (x8 != 0) trap()`, `return ?` |
| IntC.first getter | g Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| IntC.init | g Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | empty struct: Ghidra `return in_x0`, swiftdc `return ?` |
| hashFirst | g Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops self of `hashValue` (x20 = the Item buffer) and calls the `first` witness with no arguments; swiftdc now `first` witness(self: arg0), `hashValue(self: buffer0)`, destroy an unresolved call |
| Store.init | g Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra passes raw in_x0 as the literal array; swiftdc `Dictionary.init(dictionaryLiteral:)([…])`, `return ?` |
| Store.subscript getter | g Onone | WRONG | WRONG | CORRECT | PARTIAL | Ghidra names x2 `Store as` and reads self as in_x3; its nil-path storeEnumTag shows `(in_x8, 1)` with one argument dropped; swiftdc now `Dictionary.subscript.getter(self: ?, ?)` (was `getter(?)`) and `// 10 stores not shown and not explained` (nine debug-slot stores and the key's second word at 0x2a8c), cast and tag stores right |
| countDict | g Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| ident | g Onone | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `(vwt+0x10)(param_1)` drops the source x; swiftdc `initializeWithCopy(&result, arg0)` right, now `return result` (the x8 buffer it filled; was `return ?`) |
| sizeOf | g Onone | DECLINED | PARTIAL | CORRECT | DECLINED | Ghidra `(void)`, in_x1 vwt size; swiftdc `return ?` |
| dynType | g Onone | WRONG | WRONG | CORRECT | CORRECT | Ghidra `void` and drops the returned swift_getDynamicType result |
| isInt | g Onone | CORRECT | WRONG | CORRECT | CORRECT | Ghidra's copy into the temp has no arguments; swiftdc now `copy(buffer0, arg0)`, `(buffer0 as? Int) != nil`; now headed `// 3 stores not shown and not explained` (0x2c7c, 0x2c84, 0x2cc4: the debug slots for `x` and T, written and never read), frame plumbing the earlier scoring accepted hidden, so it stays CORRECT |
| asShape | g Onone | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra's copy into the temp has no arguments; swiftdc copy(buffer0, arg0), cast and nil zeroing right, `return ?` |
| describe | g Onone | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops self of both witness calls and passes garbage in_x4/in_x5 to `String.+`; swiftdc names both witness calls by table with an empty argument list (`G.Named requirement 0 (getter) witness for arg0()`), `+ (?, String(local_30))`, now headed `// 2 stores not shown and not explained` (0x2e10, 0x2e18: `x`'s debug slot) |
| compo | g Onone | DECLINED | WRONG | CORRECT | CORRECT | Ghidra `(in_x3+8)()` drops self x; swiftdc now `return Shape requirement 0 witness(self: arg0, …)` |
| Base.init | g Onone | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return self` (`mov x0, x20`) |
| clsComp | g Onone | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra `(in_x1+8)(*in_x0)` drops self (&x); swiftdc unresolved call, `return ?` |
| Sq.init(s:) | g Osize | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc: aliased with IntC.init/Sq.s.getter at 0x978, rendered as unnamed `sub_978`, no body |
| Sq.area | g Osize | CORRECT | CORRECT | CORRECT | CORRECT | |
| packCount | g Osize | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra `(void)`, reads `in_x1`; swiftdc `return ?` for the count in x1; swiftdc interface: body reads raw x1 (pack count) for a parameter |
| packWrap | g Osize | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra loop on in_x0/in_x1/in_x8, right; swiftdc copy is an unresolved call, storeEnumTag operands now all `?`, loop on raw x19; swiftdc interface: body reads raw x1 (pack count) for a parameter; the loop is now headed `// carried between passes, updates not shown: x19, x20, x21, x24` (the count and three post-indexed pointers), true |
| Box.init | g Osize | DECLINED | PARTIAL | DECLINED | PARTIAL | both opaque OUTLINED calls; swiftdc metadata-copy loop shows no load/increment, raw regs; swiftdc interface: body reads raw x20 (copy of the pack count) for a parameter; each loop is now headed by its carried registers (outer x28; the metadata copy x8; the destroy loop x20), all written in the loop as listed |
| makeShape | g Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra `*in_x8 = param_1`; swiftdc `mem64[&result] = arg0; return ?` |
| makeColl | g Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra keeps the trap, header via _DAT globals; swiftdc now `// traps on overflow: (arg0 + 1)` above the store (`adds x8, x20, #0x1; b.vs` -> brk, x20 = arg0; was silently dropped), header `(2, 4)` and both element stores right; `return ?` for the indirect result keeps it PARTIAL |
| sumAny | g Osize | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops the iterator receiver (x20) of makeIterator/next; swiftdc `makeIterator(self: ?)`, now `// carried between passes, updates not shown: x19` (the sum: `adds x19, x19, x8`) and `// traps on overflow: (x19 + x8)` (`b.vc` back, else brk) on raw registers; outlined calls opaque, the sum is `return ?` |
| anySeq | g Osize | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `get_description()` drops self (&n); swiftdc `description.getter(self: local_38)`, stores via raw x0/x22; the `[String]` metadata stored at result+0x18 is now `?` (was raw x0) |
| firstEq | g Osize | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops the receiver of the first makeIterator()/next(); swiftdc now shows the receiver slots unresolved (`makeIterator(self: ?)`, `next(self: ?)`), outlined calls opaque, `return ?` |
| Pair.init(a:b:) | g Osize | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc only an unresolved call and an unresolved indirect branch |
| Pair.area (T == Int) | g Osize | DECLINED | PARTIAL | CORRECT | PARTIAL | Ghidra `(void)` with in_x0*in_x1; swiftdc trap test on raw x8/x0, `return ?` |
| IntC.first getter | g Osize | CORRECT | WRONG | CORRECT | CORRECT | Ghidra renders the small string "x" as `section_00000068.segname` |
| IntC.init | g Osize | DECLINED | DECLINED | DECLINED | DECLINED | aliased at 0x978: not emitted by Ghidra (named Sq.init), swiftdc `sub_978` |
| hashFirst | g Osize | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops self (x20 = c) of the `first` witness call and of hashValue; swiftdc now `first` witness(self: arg0), `hashValue(self: buffer0)`, destroy an unresolved call |
| Store.init | g Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | tail call to `Store.d` initializer: Ghidra passes raw in_x0 (the empty array); swiftdc now the call then `return ?` (was the call with no `return`): a result is claimed and not named |
| Store.subscript getter | g Osize | WRONG | WRONG | CORRECT | PARTIAL | Ghidra names x2 `Store as` and reads self (x3) as in_x3, `_find()`/storeEnumTag with no args; swiftdc renders the nil zeroing of the not-found path, `mem128[local_50] = (0, 0); mem128[local_50 + 0x10] = (0, 0)` at `loc_18e0` (`movi.2d v0; stp q0, q0, [sp]` at 0x18e0), so nothing is dropped (was WRONG); `find(self: ?, ?)` now shows the receiver slot (real self is x20 = x3), count test on raw x8, the bucket copy into local_50, the cast right, storeEnumTag operands `?`, `return ?` |
| countDict | g Osize | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc: now `return arg0.count` for `ldr x0,[x0,#0x10]` (was `return ?`) |
| ident | g Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | both: Int fast path right, generic path an opaque OUTLINED copy; swiftdc stores raw x9 |
| sizeOf | g Osize | DECLINED | PARTIAL | CORRECT | DECLINED | Ghidra `(void)`, reads in_x1 vwt size; swiftdc `return ?` |
| dynType | g Osize | WRONG | WRONG | CORRECT | CORRECT | tail call to swift_getDynamicType: Ghidra `void`; swiftdc now returns the call (was no `return`) |
| isInt | g Osize | WRONG | PARTIAL | CORRECT | PARTIAL | Ghidra `(void)` though x0/x1 are read; Ghidra returns opaque OUTLINED_29, swiftdc `(? as? Int) != nil` |
| asShape | g Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | both cast plus nil-zeroing right; Ghidra copy source raw extraout_x1, swiftdc `buffer0 as? Shape`, `return ?` |
| describe | g Osize | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops self of the name/area/description calls and calls append with garbage in_x2/in_x3; swiftdc witness calls unresolved, append(self: local_50, r0) right, `return ?` |
| compo | g Osize | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `(wt+8)(param_2, param_4)` drops self x20 = x; swiftdc now `return Shape requirement 0 witness(self: arg0, …)` |
| Base.init | g Osize | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc: aliased with Base.deinit at 0x1b68, `sub_1b68` now only `return // x0 = ?` |
| clsComp | g Osize | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra `(in_x1+8)(*in_x0)` drops self (x20 = &x); swiftdc unresolved call, `return ?` |
| Sq.init(s:) | g evo | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra: `*in_x8 = s` (raw x8); swiftdc `return G.Sq(s: arg0)` |
| Sq.area | g evo | WRONG | PARTIAL | CORRECT | CORRECT | Ghidra shows `Sq param_1` but self is the indirect x20 (`*unaff_x20`) |
| packCount | g evo | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra `return in_x1` (raw); swiftdc right trap structure but `return ?`; swiftdc interface: body reads raw x1 (pack count) for a parameter |
| packWrap | g evo | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra loop right on raw in_x0/in_x1/in_x8; swiftdc loop with unresolved calls; swiftdc interface: body reads raw x1 (pack count) for a parameter; the loop is now headed `// carried between passes, updates not shown: x19, x20, x21, x24` (the count and three post-indexed pointers), true |
| Box.init | g evo | DECLINED | WRONG | DECLINED | PARTIAL | Ghidra: empty-pack initializeWithCopy shown with no args, returns destroy()'s result as the Box; swiftdc raw-register copy loops, `return ?`; swiftdc interface: body reads raw x20 (copy of the pack count) for a parameter; each loop is now headed by its carried registers (outer x28; the scalar copy x8, x9, x10; the vector copy x8, x9, x10; the destroy loop x20), all written in the loop as listed |
| makeShape | g evo | CORRECT | PARTIAL | CORRECT | PARTIAL | tail call to Sq.init(s:): Ghidra inlines `*in_x8 = param_1`; swiftdc now `G.Sq.init(s:)(arg0)` then `return ?` (was the call with no `return`): a result is claimed and not named |
| makeColl | g evo | CORRECT | PARTIAL | CORRECT | PARTIAL | Ghidra header words as `_DAT_`/`_UNK_`; swiftdc now `// traps on overflow: (arg0 + 1)` above the store (`adds x8, x20, #0x1; b.vs` -> brk, x20 = arg0; was silently dropped), header `(2, 4)` and both element stores right; `return ?` for the indirect result keeps it PARTIAL |
| sumAny | g evo | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra drops makeIterator's self (x20); swiftdc `makeIterator(self: buffer0)`, now `// carried between passes, updates not shown: x19` (the sum: `adds x19, x19, x8`) and `// traps on overflow: (x19 + x8)` (`b.vc` back, else brk) on raw registers; the nil test is raw w8 and the sum is `return ?` |
| anySeq | g evo | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra `get_description()` has no self (x20=&n); swiftdc `description.getter(self: local_38)`, raw x0/x22; the `[String]` metadata stored at result+0x18 is now `?` (was raw x0) |
| firstEq | g evo | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops the first makeIterator's self (x20); swiftdc now names every receiver and temp, copies, nil tests and destroys right; `==` operands and the result unresolved (`return ?`) |
| Pair.init | g evo | CORRECT | CORRECT | CORRECT | DECLINED | Ghidra: initializeWithTake(result,a) then (result+offset(b), b) via T's VWT (x8 shown as param_1); swiftdc one unresolved call + unresolved jump |
| Pair.area | g evo | DECLINED | PARTIAL | DECLINED | PARTIAL | alias of the witness at 0x1a24; Ghidra a*b on unaff_x20; swiftdc `sub_1a24`: trap test on raw x8/x0, then `return // x0 = ?` (was a bare `return`) |
| IntC.first getter | g evo | CORRECT | WRONG | CORRECT | CORRECT | Ghidra renders the small string "x" as `str = section_00000068.segname`; swiftdc `return "x"` |
| IntC.init | g evo | CORRECT | CORRECT | DECLINED | DECLINED | zero-sized; swiftdc renders the alias at 0x998 as `sub_998` |
| hashFirst | g evo | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra drops `first` getter's self (x20=c) and `get_hashValue()` has no self; swiftdc now `first.getter witness(self: arg0)`, `hashValue(self: buffer0)`, destroy an unresolved call |
| Store.init | g evo | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `Dictionary::_init()` drops the empty-literal argument; `*in_x8` raw |
| Store.subscript getter | g evo | WRONG | WRONG | CORRECT | WRONG | Ghidra types `as` as `Store`, self via unaff_x20, dynamicCast()/storeEnumTag() with no args; swiftdc now shows the copy of the found Any into local_50 but still drops the nil fill on the not-found path |
| countDict | g evo | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc: now `return arg0.count` for `ldr x0,[x0,#0x10]` (was `return ?`) |
| ident | g evo | CORRECT | WRONG | CORRECT | PARTIAL | Ghidra's generic tail call `initializeWithCopy(param_1)` drops src; swiftdc `mem64[&result] = x9` raw |
| sizeOf | g evo | DECLINED | PARTIAL | CORRECT | DECLINED | Ghidra raw in_x1; swiftdc `return ?` |
| dynType | g evo | WRONG | WRONG | CORRECT | CORRECT | tail call to swift_getDynamicType: Ghidra `void`; swiftdc now returns the call (was no `return`) |
| isInt | g evo | CORRECT | PARTIAL | CORRECT | CORRECT | Ghidra copy src `extraout_x1`; swiftdc now `copy(buffer0, arg0)`, `return (buffer0 as? Int) != nil` |
| asShape | g evo | CORRECT | PARTIAL | CORRECT | PARTIAL | both right shape; Ghidra copy src raw, swiftdc `buffer0 as? Shape` and `return ?` |
| describe | g evo | DECLINED | WRONG | CORRECT | PARTIAL | Ghidra: witness calls lose self, append(SVar4, in_x2:in_x3) and returns the pre-append name; swiftdc unresolved witness calls, `append(self: local_50, r0)`, `return ?` |
| compo | g evo | CORRECT | WRONG | CORRECT | CORRECT | Ghidra `(*(param_4+8))(param_2,param_4)` drops area's self (x20=x); swiftdc now `return area() witness for A(self: arg0)` |
| Base.init | g evo | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `sub_1ed8` (init/deinit alias), now only `return // x0 = ?` |
| clsComp | g evo | DECLINED | WRONG | CORRECT | DECLINED | Ghidra `(*(in_x1+8))(*in_x0)` drops self (x20=&x); swiftdc unresolved call, `return ?` |
| Base.init | g2 O | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `sub_9d8` (init/deinit alias), now only `return // x0 = ?` (x0 = x20) |
| m1 | g2 O | DECLINED | DECLINED | DECLINED | CORRECT | alias of E.__derived_enum_equals at 0x9f0: Ghidra emits only `E::__derived_enum_equals(E,E,E,...) { return true; }`; swiftdc `sub_9f0` now `return // x0 = 1`: right value (`mov w0,#1`), no result claim, name still sub_ (was no body) |
| m2 | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | |
| pa | g2 O | DECLINED | WRONG | CORRECT | DECLINED | Ghidra `(*(wt+0x10))(&local_38,meta,wt)` drops next()'s self (x20=projected box); swiftdc unresolved call, `return ?` |
| pa2 | g2 O | DECLINED | DECLINED | DECLINED | CORRECT | alias of zipCount at 0xa74: not emitted under its name (Ghidra); swiftdc `sub_a74` now `return // x0 = 0`: right value, no result claim (was no body) |
| allEq | g2 O | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra's loop is fully right but on in_x0..in_x4; swiftdc unresolved copies, `==(self: ?, ?, ?)`, raw x2; swiftdc interface: body reads raw x2 (pack count) for a parameter; the loop is now headed `// carried between passes, updates not shown: x2, x21, x22, x26, x27` (the count's `subs` and the four post-indexed pack pointers), true |
| zipCount | g2 O | CORRECT | CORRECT | DECLINED | CORRECT | swiftdc `sub_a74` (alias with pa2) now `return // x0 = 0`: right value (`mov x0,#0`), no result claim (was no body) |
| sup | g2 O | WRONG | WRONG | CORRECT | CORRECT | Ghidra `void`, calls `S2::init()` (alias of the specialization at 0xc28), then `_swift_retain()` with no arg; swiftdc now `sub_c28()` (the folded `ret`) then `return swift_retain(arg0)`, which returns x (was no return) |
| obj | g2 O | WRONG | WRONG | CORRECT | CORRECT | Ghidra: same shape as sup (`void`, retain with no arg); swiftdc now `sub_c28()` (the folded `ret`) then `return swift_unknownObjectRetain(arg0)`, which returns x |
| Wrap.init | g2 O | CORRECT | CORRECT | CORRECT | DECLINED | Ghidra initializeWithTake(result, v) via T's VWT; swiftdc only `indirect_jump(?)` |
| Wrap.double | g2 O | DECLINED | PARTIAL | DECLINED | PARTIAL | both give the overflow test on raw x0; Ghidra returns `in_x0 << 1`; swiftdc `if ((x0 + 0x4000000000000000) < 0) { trap() } else { return ? }`: the test is right on a raw register, the doubled value is declined. Corrected 2026-12-26: the row still described `return (type metadata for Self << 1)`, which 53f3cf30 removed on 2026-12-08; it was not re-rendered by the three re-scores since |
| Wrap.call | g2 O | DECLINED | DECLINED | DECLINED | DECLINED | alias of Wrap.f at 0xc5c: Ghidra names it only as f; swiftdc `sub_c5c` |
| Wrap.f | g2 O | DECLINED | WRONG | DECLINED | DECLINED | Ghidra `(*(in_x1+8))(*(in_x0+0x10))` drops v.f()'s self (x20); swiftdc `sub_c5c { indirect_jump(?) }` |
| GB.init | g2 O | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc unresolved call, `return ?` |
| GD.init | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `mem64[self + 0x10] = arg0; return self` (`str x0,[x20,#0x10]; mov x0,x20`) |
| opq | g2 O | DECLINED | DECLINED | DECLINED | DECLINED | alias at 0xc28 (S2.init/W.init/opq/specialized sup,obj): Ghidra emits only S2::init; swiftdc `sub_c28` |
| W.init | g2 O | DECLINED | DECLINED | DECLINED | DECLINED | same alias at 0xc28 |
| W.f | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | |
| cm | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | |
| tthrow | g2 O | CORRECT | WRONG | CORRECT | PARTIAL | the throw itself (`mov w21,#1`) is missing from Ghidra, which just returns; swiftdc gives the willThrow hook, then `throw ?` |
| S2.init | g2 O | CORRECT | PARTIAL | DECLINED | DECLINED | Ghidra `return in_x0` for an empty struct; swiftdc `sub_c28` |
| S2 static subscript | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 4` (`mov w0,#4`; was `return ?`) |
| S2.subscript(i:j:) | g2 O | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `// traps on overflow: (arg0 + arg1)` above `return (arg0 + arg1)`: `adds x0,x0,x1; b.vs` -> `brk #1`, named operands (was the sum with the trap silently dropped) |
| PB.init | g2 O | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra shows `this` but reads the value pack as in_x0; swiftdc raw loops, `return ?`; swiftdc interface: body reads raw x21 (copy of the pack count) for a parameter; each loop is now headed by its carried registers (scalar copy x8, x9, x10; vector copy x10, x11, x12; element copy x19, x26, x27, x28; destroy loop x21), all written in the loop as listed |
| anyPack | g2 O | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra's append loop is right on raw in_x0..x2; swiftdc now shows the element store `outlined init with take of Any(local_60, ?)`, copy into the box unresolved, raw x21/x22/x23, `return ?`; swiftdc interface: body reads raw x1 (pack count) for a parameter; now headed `// 1 store not shown and not explained` (0x1804, the element's metadata into the Any at local_60 + 0x18) and the loop lists carried x19, x20, x21, x24, true |
| Base.init | g2 evo | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc `sub_a28` (init/deinit alias), now only `return // x0 = ?` (x0 = x20) |
| m1 | g2 evo | DECLINED | DECLINED | DECLINED | CORRECT | alias of E.== at 0xa40: Ghidra emits only `E::==_infix(E,E,E,...) { return true; }`; swiftdc `sub_a40` now `return // x0 = 1`: right value, no result claim (was no body) |
| m2 | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | |
| pa | g2 evo | DECLINED | WRONG | CORRECT | DECLINED | Ghidra `(*(wt+0x10))(&local_38,meta,wt)` drops next()'s self (x20=projected box); swiftdc unresolved call, `return ?` |
| pa2 | g2 evo | DECLINED | DECLINED | DECLINED | CORRECT | alias of zipCount at 0xac4: not emitted under its name (Ghidra); swiftdc `sub_ac4` now `return // x0 = 0`: right value, no result claim (was no body) |
| allEq | g2 evo | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra's loop is fully right but on in_x0..in_x4; swiftdc unresolved copies, `==(self: ?, ?, ?)`, raw x2; swiftdc interface: body reads raw x2 (pack count) for a parameter; the loop is now headed `// carried between passes, updates not shown: x2, x21, x22, x26, x27` (the count's `subs` and the four post-indexed pack pointers), true |
| zipCount | g2 evo | CORRECT | CORRECT | DECLINED | CORRECT | swiftdc `sub_ac4` (alias with pa2) now `return // x0 = 0`: right value, no result claim (was no body) |
| sup | g2 evo | WRONG | WRONG | CORRECT | CORRECT | Ghidra `void`, calls `S2::init()` (alias of the specialization at 0xc78), then `_swift_retain()` with no arg; swiftdc now `sub_c78()` (the folded `ret`) then `return swift_retain(arg0)`, which returns x (was no return) |
| obj | g2 evo | WRONG | WRONG | CORRECT | CORRECT | Ghidra: same shape as sup (`void`, retain with no arg); swiftdc now `sub_c78()` (the folded `ret`) then `return swift_unknownObjectRetain(arg0)`, which returns x |
| Wrap.init | g2 evo | CORRECT | CORRECT | CORRECT | DECLINED | Ghidra initializeWithTake(result, v) via T's VWT; swiftdc only `indirect_jump(?)` |
| Wrap.double | g2 evo | DECLINED | PARTIAL | CORRECT | PARTIAL | self is indirect here (x20): Ghidra `*unaff_x20 << 1`, swiftdc overflow test on raw x8, now `return (self[0x0] << 1)` (`ldr x8,[x20]; lsl x0,x8,#1`; was `return ?`) |
| Wrap.call | g2 evo | DECLINED | DECLINED | DECLINED | DECLINED | alias of Wrap.f at 0xcb0: Ghidra names it only as f; swiftdc `sub_cb0` |
| Wrap.f | g2 evo | DECLINED | WRONG | DECLINED | DECLINED | Ghidra `(*(in_x1+8))(*(in_x0+0x10))` drops v.f()'s self (x20); swiftdc `sub_cb0 { indirect_jump(?) }` |
| GB.init | g2 evo | CORRECT | CORRECT | CORRECT | DECLINED | swiftdc unresolved call, `return ?` |
| GD.init | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `mem64[self + 0x10] = arg0; return self` (`str x0,[x20,#0x10]; mov x0,x20`) |
| opq | g2 evo | DECLINED | DECLINED | DECLINED | DECLINED | alias at 0xc78 (S2.init/W.init/opq/specialized sup,obj): Ghidra emits only S2::init; swiftdc `sub_c78` |
| W.init | g2 evo | DECLINED | DECLINED | DECLINED | DECLINED | same alias at 0xc78 |
| W.f | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | |
| cm | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | |
| tthrow | g2 evo | CORRECT | WRONG | CORRECT | PARTIAL | resilient E: the error buffer comes in x2. Ghidra passes the version-check bool as willThrowTypedImpl's witness table and drops the throw (`w21=1`); swiftdc `willThrowTypedImpl(?, 0x4278)`, `throw ?` |
| S2.init | g2 evo | CORRECT | PARTIAL | DECLINED | DECLINED | Ghidra `return in_x0` for an empty struct; swiftdc `sub_c78` |
| S2 static subscript | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `return 4` (`mov w0,#4`; was `return ?`) |
| S2.subscript(i:j:) | g2 evo | CORRECT | CORRECT | CORRECT | CORRECT | swiftdc now `// traps on overflow: (arg0 + arg1)` above `return (arg0 + arg1)`: `adds x0,x0,x1; b.vs` -> `brk #1`, named operands (was the sum with the trap silently dropped) |
| PB.init | g2 evo | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra shows `this` but reads the value pack as in_x0; swiftdc raw loops, `return ?`; swiftdc interface: body reads raw x21 (copy of the pack count) for a parameter; each loop is now headed by its carried registers (scalar copy x8, x9, x10; vector copy x10, x11, x12; element copy x19, x26, x27, x28; destroy loop x21), all written in the loop as listed |
| anyPack | g2 evo | DECLINED | PARTIAL | DECLINED | PARTIAL | Ghidra's append loop is right on raw in_x0..x2; swiftdc now shows the element store `outlined init with take of Any(local_60, ?)`, copy into the box unresolved, raw x21/x22/x23, `return ?`; swiftdc interface: body reads raw x1 (pack count) for a parameter; now headed `// 1 store not shown and not explained` (0x190c, the element's metadata into the Any at local_60 + 0x18) and the loop lists carried x19, x20, x21, x24, true |
| Base.init | f evo | CORRECT | CORRECT | DECLINED | DECLINED | swiftdc renders the init/deinit alias at 0x8e8 as `sub_8e8`, now only `return // x0 = ?` |
