# Strings: Ghidra 12.2 vs swiftdc

Fixtures abi2/strings/s1..s5.swift, each at Onone, O and Osize: 267 scored rows (user functions; s2/s5 merged bodies get their own row). Rubric: scores/RUBRIC.md, with its 2026-11-13b addendum. Per-chunk files with judgement calls: ghidra/scores/parts/strings-*.md. The function column names the chunk (s1..s5).

Judgement calls, applied to both tools: Ghidra's `// signature: undefined X(void)` placeholder at Onone is treated as no claim (its declaration line is the interface); omitting a hidden type-metadata argument is not counted as a dropped argument; identical-code-folded functions keep separate rows.

Re-score 2026-11-13b: swiftdc columns re-scored at revision 5f012f8 for the functions whose render changed (s4 at O and Osize only); Ghidra columns are copied unchanged. 4 rows changed score, all on the swiftdc body axis and all upward: countLit at O and Osize (WRONG to CORRECT), intPairRet and twoRet at O (DECLINED to PARTIAL). Judgement call: `return // x0 = 0x6968` for a two-word result states the first word and is silent on x1, scored PARTIAL (unresolved second word), the same way a one-word `UnownedSerialExecutor` return was scored for Ghidra in actors; a reader who counts a missing result word as a missing return value would score those two rows WRONG. Previous swiftdc body totals: 107/119/25/16.

Re-score 2026-11-30: swiftdc columns re-scored at revision c2d82b6 for the functions whose render changed; Ghidra columns are copied unchanged. 30 rows were examined (s2: 11, s3: 3, s4: 12, s5: 4; s1 had no scored row change). 15 changed score: 13 upward, 2 downward. Upward: scalarA and scalarEuro at all three levels (body PARTIAL to CORRECT, the scalar is now `sinkU(65)` / `sinkU(0x20ac)`), sinkU at O and Osize (interface DECLINED to CORRECT, body PARTIAL to CORRECT, `w19` is now `arg0`), retScalar at all three levels (body DECLINED to CORRECT, `return 0x20ac`), Box.init at all three levels (interface DECLINED to CORRECT, `self` for raw x20; body PARTIAL to CORRECT at O only). Downward: Box.clear and Box.setTab at Osize (body PARTIAL to DECLINED): the call that carried the literal's raw bits, `sub_b24(0, 0xe000000000000000)`, now renders `sub_b24(…)`, so the two functions render identically and show no value. Judgement call: a body that is one call to an unnamed address with every argument elided is scored DECLINED (only raw noise for a function that does real work); a reader who counts the correct callee address as a recovered piece would keep PARTIAL. Renders that changed only by `(…)` for an outlined epilogue call's arguments, or by added folding comments, keep their scores. Previous swiftdc totals: interface 228/2/37, body 109/121/23/14.

Re-score 2026-12-03: swiftdc columns re-scored at revision c7903f8 for the functions whose render changed; Ghidra columns are copied unchanged. No scored row's render changed, so 0 rows were examined and the totals stand. The 16 changed renders are all outside the scored set: `Box.__allocating_init` at all three s4 levels (now `swift_allocObject(Self, 48, 7)`; `Box.init()` is emitted separately, is the scored row, and did not change), the `Box` deinits, the imported `NSString.__allocating_init(string:)` (now `swift_getObjCClassFromMetadata(Self)`) and the NSString metadata accessor (cache store now `r0`), and the `___swift_memcpy16_8`/`___swift_memcpy32_8` value witnesses (now ending `return // d0 = ?`).

**Re-score 2026-12-05: swiftdc columns re-scored at revision efecd5db for the functions whose render changed; Ghidra columns are copied unchanged.** 4 rows were examined, all in s2: sub at O and prefixed at Onone, O and Osize. 1 changed score, upward, and none went down: sub at O goes from body WRONG to PARTIAL. Its call was `dropFirst(2)`, scored as dropping the receiver; it is now `dropFirst(2, ?, ?)`, which shows the two words of s as unresolved pieces where the binary passes them (`mov w0, #0x2; mov x1, x20; mov x2, x19`), and `sinkSub(?)` is unchanged. prefixed now renders `Swift.String.hasPrefix(self: ?, "pre")` where it rendered `hasPrefix("pre", ?)`: the label is right (the literal goes in x0/x1 and s in x2/x3), s is still `?`, and the three rows keep PARTIAL. The other changed renders are outside the scored set: `___swift_instantiateConcreteTypeFromMangledNameV2` and one lazy witness table accessor (cache store now `?`), and at s3 Onone the imported `NSString.__allocating_init(string:)` (its inner call now `(?, ?)`) and `@nonobjc NSString.init(string:)`, which now ends `return ?` where it returned the `initWithString:` result. Previous swiftdc body totals: 121/110/23/13; the interface totals did not move.

**Re-score 2026-12-08: swiftdc columns re-scored at revision 73a8eaaf for the functions whose render changed; Ghidra columns are copied unchanged.** 0 rows were examined, and 0 changed score.

**Re-score 2026-12-13: swiftdc columns re-scored at revision 233e9c48 for the functions whose render changed; Ghidra columns are copied unchanged.** 3 rows were rewritten and 3 function-builds changed score (interface/body), none down: fromCString (s2-Osize) (C/W to C/C); rep (s4) (C/W to C/C). SUMMARY.md has the classes of change.

**Re-score 2026-12-16: swiftdc columns re-scored at revision facc1c96 for the functions whose render changed; Ghidra columns are copied unchanged.** 1 rows were rewritten and 1 function-builds changed score (interface/body): fromCString (s2-O) (C/W to C/P). SUMMARY.md has the classes of change.

**Re-score 2026-12-30: swiftdc columns re-scored at revision ab6dbc69 for the functions whose render changed; Ghidra columns are copied unchanged.** 34 functions changed text. 18 scored rows were examined (s2 Onone: 5, s3 Onone: 1, s4: 6, s5 Onone: 6); the other 16 are outside the scored set (`_finalizeUninitializedArray` at five Onone builds, the `dropFirst` and `withCString` specializations, the two `NSString` initializers, the four `__RawDictionaryStorage.find` specializations and the two `Box` deinits). 2 changed score, both up on the body axis, and none went down: utf8Count (s4) at O and Osize, WRONG to PARTIAL, where `return _foreignCount()` had dropped the receiver and now reads `return _foreignCount(self: ?)`. The other 16 rows keep their scores, all PARTIAL already: 15 gained `// N stores not shown` (every counted store is a debug or dead frame copy of an argument or of self, a zero word of a nil existential, or the second word of a String whose first word the render already printed raw), and sub (s2-Onone), like dict (s4 Onone) among the 15, gained `self: ?` on a call that already had a `?`. The totals table below predates this re-score.

**Re-score 2026-12-30, second pass at f62df494: swiftdc columns re-scored for the functions whose render changed since ab6dbc69; Ghidra columns are copied unchanged.** 2 functions changed text, the `__RawDictionaryStorage.find<String>` specialization at s4 -O and -Osize, whose tail call now prints its receiver slot (`find(_:hashValue:)(self: ?, ?, Swift.Hasher._finalize(self: local_78))`; the receiver is x20, restored before the `b`). Neither is a scored row, so no row was re-scored and no score moved.

**Re-score 2026-12-30, third pass at 47708f49: swiftdc columns re-scored for the functions whose render changed since f62df494; Ghidra columns are copied unchanged.** 32 functions changed text. 27 are scored rows (s2 O: 3, s2 Onone: 5, s2 Osize: 3, s3 Onone: 1, s5 O: 5, s5 Onone: 6, s5 Osize: 4); the other 5 are `_finalizeUninitializedArray` at the five Onone builds. Every change is a store to a frame slot whose address a call is given, now printed though the function loads the slot back; each printed store was checked against its instruction (the register stored, the constant it holds, the slot, and its place before the call that reads the buffer). 15 rows changed score, all up, and none went down or is newly WRONG. Fourteen went from WRONG to PARTIAL on the body because the buffer's first value, whose absence held them WRONG, is now a printed store: interp (s2 O, Osize) `mem64[local_30] = 0x3d6e; mem64[local_30 + 0x8] = 0xe200000000000000` ("n=" as right raw bits); interpName (s2 O, Osize) `0x202c6f6c6c6548` / `0xe700000000000000` ("Hello, "); concat (s2 O, Osize) `mem64[local_30] = x0; mem64[local_30 + 0x8] = x1` (s as the raw entry registers); two (s5 O, Osize) `0x3d61` ("a="); bracket (s5 O, Osize) `91` / `0xe100000000000000` ("["); longLead (s5 O, Osize) `mem64[local_30] = 0xd00000000000001f; mem64[local_30 + 0x8] = "this is a long leading segment "`; and merged escaped (s5 O, Osize) `mem64[local_40] = arg1; mem64[local_40 + 0x8] = arg2`. A small literal shown as its immediate bits is an unresolved piece, and each of these rows still ends `sink(?)` or `return ?`, so none is CORRECT. The two merged escaped rows also moved on the interface, WRONG to DECLINED: the body now names x1/x2 as arguments beyond the header's one and leaves x3/x4 as `?`, which is how the merged sink row is scored. One went from PARTIAL to CORRECT: only (s5 O) prints `mem64[local_28] = arg0` above `sink(description(self: local_28))`, so the slot it was PARTIAL for holds a named value. The other 12 rows (the s2, s3 and s5 Onone rows) keep PARTIAL: each gained one store of a raw register (the interpolation or literal initializer's result, the first word of s into a receiver slot, the notification's object), true and unresolved; sub (s2 Onone) also gained `// 5 stores not shown` (four debug copies of s and its second word into the receiver slot). Judgement call: a parameter that the body shows only as a raw entry register or `?` (concat at O and Osize, interpName) does not move the interface cell, which is scored on the header as the rest of this table is; a reader who applies the rubric's raw-register rule to those lines would score concat DECLINED at O and Osize. The totals table below predates these re-scores.

## Totals (267 rows)

| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |
|---|---|---|---|---|---|
| Ghidra | interface | 240 | - | 8 | 19 |
| Ghidra | body | 38 | 100 | 127 | 2 |
| swiftdc | interface | 233 | - | 2 | 32 |
| swiftdc | body | 121 | 111 | 22 | 13 |

By chunk (interface C/W/D, body C/P/W/D):

| chunk | rows | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body |
|---|---|---|---|---|---|
| s1 literals | 63 | 63/0/0 | 0/37/26/0 | 59/0/4 | 56/7/0/0 |
| s2 O | 28 | 24/0/4 | 2/10/16/0 | 18/0/10 | 8/12/6/2 |
| s2 Onone | 27 | 24/0/3 | 10/9/8/0 | 26/0/1 | 8/19/0/0 |
| s2 Osize | 27 | 24/0/3 | 2/10/15/0 | 22/0/5 | 8/13/4/2 |
| s3 bridging | 42 | 36/4/2 | 9/12/21/0 | 38/0/4 | 20/22/0/0 |
| s4 returns/fields | 57 | 48/2/7 | 15/21/19/2 | 51/0/6 | 21/23/4/9 |
| s5 interpolation | 23 | 21/2/0 | 0/1/22/0 | 19/2/2 | 0/15/8/0 |

## Where Ghidra beats swiftdc

1. fromCString, Osize (s2). Ghidra: `SVar1.str = (char *)0x74696c2d72747363; SVar1.bridgeObject = (void *)0xec0000006c617265; SVar1 = Swift::String::init(SVar1); return SVar1;` (raw bits, returned). swiftdc: `Swift.String.init(cString:)("cstr-literal")` as a bare statement in a `-> String` function. Truth: the two immediates, then `b String.init(cString:)`, so the tail call's result is the return value. swiftdc drops the return here and in rep at O/Osize (s4). The same shape in countLit (s4, O/Osize) is fixed in this re-score: `return Swift.String.count.getter("hello")`.
2. makePerson, O (s2). Ghidra: `PVar1.name.str = (char *)0x6563696c41; ... PVar1.tag.str = (char *)0xd000000000000018;` (right bits, undecoded). swiftdc: `return ?`. Truth: x0..x3 = Person(name: "Alice", tag: "a-tag-that-is-quite-long").
3. sink, O (s1, interface). Ghidra: `void __swift_stdcall S1O::sink(String param_1)` and stores `param_1.str` / `param_1.bridgeObject`. swiftdc: `mem64[x0 + 0x20] = x20; mem64[x0 + 0x28] = x19`. Truth: `mov x19, x1; mov x20, x0; ... stp x20, x19, [x0, #0x20]`: the parameter's two words. Ghidra names the parameter; swiftdc leaves raw callee-saved copies.

## Where swiftdc beats Ghidra

1. sink, O (s1; every print-calling sink at O/Osize). Ghidra: `SVar2.bridgeObject = &segment_command_00000020; separator.bridgeObject = (void *)((long)&MACH_HEADER.cpusubtype + 2); separator.str = (char *)0xe100000000000000; Swift::_print(SVar2,separator);`. swiftdc: `Swift.print(_:separator:terminator:)(r0, " ", "\n")`. Truth: `mov w1,#0x20; mov x2,#0xe1<<56; mov w3,#0xa; mov x4,#0xe1<<56; bl print`. Ghidra turns " " into load-command addresses and drops the terminator.
2. smallHello, Onone (s1; all 21 callers). Ghidra: `__sSS21_builtinStringLiteral...(0xd00,5,1); __s7S1Onone4sinkyySSF();`: sink called with no argument. swiftdc: `S1Onone.sink(Swift.String.init(_builtinStringLiteral:utf8CodeUnitCount:isASCII:)("hello", 5, 1))`. Truth: `add x0, x0, #0xd00` ("hello"), `bl String.init`, x0/x1 passed straight to `bl sink`.
3. fatal, O (s3). swiftdc: `Swift._assertionFailure(_:_:file:line:flags:)("Fatal error", "boom: fatal message here", "S3O/s3.swift", 31, 0)`. Ghidra: `SVar2.bridgeObject = &MACH_HEADER.magic + 2; SVar2.str = &MACH_HEADER.cpusubtype + 3; _assertionFailure((StaticString)0x1234,SVar2,(StaticString)0xd000000000000018,...)`. Truth: x0 = "Fatal error" (len 11, flags 2), x3/x4 = the 24-byte message, file, line 31, flags 0.

## Changed renders outside the totals

- `_OUTLINED_FUNCTION_6` (s4 Osize): now `return // x0 = 0x6968`, was an empty body. It is an outlined helper, not a scored row. Its caller `sub_928` (intPairRet / twoRet at Osize) still renders `OUTLINED_FUNCTION_6()` with no value, so those two rows keep DECLINED/DECLINED.

## Per-function table

| function | level | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |
|---|---|---|---|---|---|---|
| sink (s1) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G print(arr,sep.lo,sep.hi,term.lo) drops x4 (terminator high word); S `print([…], ?, ?)` elides array contents, separator/terminator unresolved |
| sink2 (s1) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G print drops x4 (terminator high word); S `print([…], ?, ?)` |
| smallHello (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| small15 (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| large16 (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| emptyStr (s1) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` called with no arguments, literal only as raw address 0xd18; S literal pointer rendered raw `0xd18` ("" unresolved) |
| smallNonASCII (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| largeNonASCII (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| smallEmoji (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| smallQuote (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| smallNewline (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| smallNUL (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| largeNUL (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| largeEscapes (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| multiline (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| rawLit (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| twoStrings (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink2(a.lo,a.hi,b.lo)` drops x3, literals only as raw addresses 0xda7/0xdb0 |
| small8 (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| smallDEL (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| combining (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| lineSep (s1) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` called with no arguments (drops x0,x1); literal only as raw __cstring address |
| sink (s1) | O | CORRECT | WRONG | DECLINED | PARTIAL | G `Swift::_print(SVar2,separator)` drops terminator, " " words shown as `&segment_command_00000020`/`&MACH_HEADER.cpusubtype + 2`; S shows x20/x19 for s |
| sink2 (s1) | O | CORRECT | WRONG | DECLINED | PARTIAL | G `_print(SVar3,separator)` drops terminator, separator as unrelated symbols; S shows x22/x21, x20/x19 for a, b |
| smallHello (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| small15 (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| large16 (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| emptyStr (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G `sink((String)(ZEXT816(0xe000000000000000) << 0x40))`: raw bits |
| smallNonASCII (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| largeNonASCII (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallEmoji (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallQuote (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallNewline (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallNUL (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| largeNUL (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| largeEscapes (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| multiline (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| rawLit (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| twoStrings (s1) | O | CORRECT | WRONG | CORRECT | CORRECT | G "k" (x0=0x6b) rendered `section_00000068.sectname + 3` |
| small8 (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallDEL (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| combining (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| lineSep (s1) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| sink (s1) | Osize | CORRECT | PARTIAL | DECLINED | PARTIAL | G print hidden behind `_OUTLINED_FUNCTION_1(lVar2)`, header via `_DAT_00000910`; S shows x20/x19 for s |
| sink2 (s1) | Osize | CORRECT | PARTIAL | DECLINED | PARTIAL | G print hidden behind `_OUTLINED_FUNCTION_1(lVar3)`; S shows x22/x21, x20/x19 for a, b |
| smallHello (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| small15 (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| large16 (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| emptyStr (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G `sink((String)(ZEXT816(0xe000000000000000) << 0x40))`: raw bits |
| smallNonASCII (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| largeNonASCII (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallEmoji (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallQuote (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| smallNewline (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| smallNUL (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| largeNUL (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| largeEscapes (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| multiline (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates (via `_OUTLINED_FUNCTION_N`, sink call not visible) |
| rawLit (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| twoStrings (s1) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G "k" (x0=0x6b) rendered `section_00000068.sectname + 3` |
| small8 (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| smallDEL (s1) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G x0=0x7f61 rendered `_OUTLINED_FUNCTION_3(&DAT_00007f61)` |
| combining (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| lineSep (s1) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G literal only as raw immediates |
| sink (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G drops the String-metadata arg (x2) to the merged body, `sink(param_1)`; S since cd432ca8 `merged ….sink(?, ?, type metadata for Swift.String)`: three arguments, the string's two words declined |
| sinkC (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G `sink((String)param_1)` casts and drops Character metadata x2; S since cd432ca8 `merged ….sink(?, ?, type metadata for Swift.Character)` |
| merged sink (sinkTm) (s2-O) | O | DECLINED | WRONG | DECLINED | PARTIAL | G metadata as `in_x2`, print separator count as `&MACH_HEADER.cpusubtype + 2`, terminator dropped; S raw x19/x20/x21, print(r0, " ", "\n") right |
| sinkU (s2-O) | O | CORRECT | WRONG | CORRECT | CORRECT | G print separator `&MACH_HEADER…`, terminator dropped; S now stores `(arg0 & 0xffffffff)` (was raw w19) |
| sinkS (s2-O) | O | DECLINED | WRONG | DECLINED | PARTIAL | G one StaticString param plus `in_x1`/`in_w2`, print wrong; S raw x21/x20/w19 |
| sinkSub (s2-O) | O | DECLINED | WRONG | DECLINED | PARTIAL | G `in_x1..in_x3`, print wrong; S raw x22..x19, box metadata `0x4010` |
| switchOn (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G returns 1/2/3/0 right, but each `_stringCompareWithSmolCheck` drops s and passes `expecting = param_1.str._0_1_` (true: 0); S literals right, every return is `?`, raw x20/x19 |
| eqYes (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G compare drops "yes", `expecting = 0x79` (true: 0); S fast-path condition `?` |
| neLong (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G compare drops the literal, `expecting = 0x1a`; S raw x0/x8/x3/x1, logic right |
| interp (s2-O) | O | CORRECT | WRONG | CORRECT | PARTIAL | G appends to garbage `in_x2/in_x3`, "!" as `&segment_command_00000020.cmd + 1`, returns `("", 0xe2…)`; S now shows the buffer's first value, `mem64[local_30] = 0x3d6e; mem64[local_30 + 0x8] = 0xe200000000000000` (`mov w8, #0x3d6e; mov x9, #-0x1e00000000000000; stp x8, x9, [sp, #0x10]` at 0xbfc-0xc04: "n=" as right raw bits, so unresolved; was WRONG for dropping it), `mem64[local_38] = arg0` (0xc08), both appends right, returns `?` |
| interpName (s2-O) | O | CORRECT | WRONG | DECLINED | PARTIAL | G passes the stale "Hello, " constant to sink; S now shows both buffer values: `mem64[local_40] = 0; mem64[local_40 + 0x8] = 0xe000000000000000` before `grow(self: local_40, 34)` (0xc7c) and `mem64[local_40] = 0x202c6f6c6c6548; mem64[local_40 + 0x8] = 0xe700000000000000` after it (`stp x8, x9, [sp]` at 0xca8: "Hello, " as right raw bits; was WRONG for dropping it), name appended as `?`, `sink(?)` |
| charX (s2-O) | O | CORRECT | WRONG | CORRECT | PARTIAL | G 0x78 as `section_00000068.segname`; S `sinkC(?)` |
| charE (s2-O) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | G raw bits (`&DAT_0000a9c3`, 0xa2…); S `sinkC(?)` |
| charThumb (s2-O) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | G raw bits 0xbd8f9ff08d919ff0/0xa8…; S `sinkC(?)` |
| scalarA (s2-O) | O | CORRECT | CORRECT | CORRECT | CORRECT | S now `sinkU(65)` (was `sinkU(?)`) |
| scalarEuro (s2-O) | O | CORRECT | CORRECT | CORRECT | CORRECT | S now `sinkU(0x20ac)` (was `sinkU(?)`) |
| staticStr (s2-O) | O | CORRECT | WRONG | CORRECT | CORRECT | G `sinkS((StaticString)0x14c0)` drops length 16 and flags 2 |
| fromCString (s2-O) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | G copies from label `s_cstr_literal_00001400` plus raw `ram0x00001408`; S: now `mem128[local_30] = (0x74696c2d72747363, 0x6c617265)` before `String(cString: local_30)`: the literal's bytes, right ("cstr-lit", "eral") but undecoded |
| retSmall (s2-O) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits 0x746572/0xe3… |
| retLarge (s2-O) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw large-string bits 0xd…1c/0x8…14c0 |
| sub (s2-O) | O | CORRECT | WRONG | CORRECT | PARTIAL | G count 2 as `&MACH_HEADER.magic + 2`, dropFirst drops s; S now `dropFirst(2, ?, ?)` (was `dropFirst(2)` with no receiver): the two words of s unresolved, `sinkSub(?)` |
| funcName (s2-O) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits |
| fileName (s2-O) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits |
| prefixed (s2-O) | O | CORRECT | PARTIAL | DECLINED | PARTIAL | G "pre" as raw bits; S s shown as `?` |
| readGlobal (s2-O) | O | CORRECT | WRONG | CORRECT | PARTIAL | G the global's second word loaded from 0x8008 is named `PTR___mangled_name_ref_for_type_metadata…`; S `sink(?)` |
| makePerson (s2-O) | O | CORRECT | PARTIAL | CORRECT | DECLINED | G raw bits for "Alice" and the tag; S just `return ?` |
| concat (s2-O) | O | CORRECT | WRONG | CORRECT | PARTIAL | G append("-suffix", garbage) and returns the unchanged param_1; S now `mem64[local_30] = x0; mem64[local_30 + 0x8] = x1` (`stp x0, x1, [sp]` at 0x103c: the buffer initialised to s, as the raw entry registers; was WRONG for dropping it), `append(self: local_30, "-suffix")`, returns `?` |
| optStr (s2-O) | O | DECLINED | PARTIAL | CORRECT | DECLINED | G `undefined` / `undefined1[16]` result, raw bits; S just `return ?` |
| sink (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G renders the two `default argument 1/2 of print` calls (0x9ac, 0x9d8) as two extra `Swift::_print` calls (3 prints, garbage args); S `print([…], ?, ?)` |
| sinkC (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | same as sink: G three print calls; S separator/terminator `?` |
| sinkU (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | same as sink |
| sinkS (s2-Onone) | Onone | DECLINED | WRONG | CORRECT | PARTIAL | G prototype has one StaticString word, body reads raw `in_x1`/`in_w2`; three prints. S `print([…], ?, ?)` |
| sinkSub (s2-Onone) | Onone | DECLINED | WRONG | DECLINED | PARTIAL | G Substring words 2-4 as `in_x1..in_x3`, three prints; S box stores show raw `x10, x9, x2, x3` |
| switchOn (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G all cases and 1/2/3/0 right but each `==` gets a ghost third arg `in_x4/in_x5`; S comparisons right, `""` as raw `0x2588`, s as `?`, `return ?` (case values not recovered); now `// 8 stores not shown`: debug and dead frame copies of s (0xdb8..0xdc8, 0xe04, 0xe0c, 0xe88, 0xe90); now the first word of each literal stored to the slot the outlined destroy is given, `mem64[local_30] = x0`, `mem64[local_50] = x0`, `mem64[local_70] = x0` (0xdfc, 0xe80, 0xf00: x0 is the `String.init` result there, raw) At 6b883577 the stored value prints `?` in place of the raw register (`mem64[local_N] = ?`): still an unresolved piece, and it no longer reads as the entry value; score unchanged. |
| eqYes (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G ghost `in_x4/in_x5` arg to `==`; S s shown as `?` |
| neLong (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G ghost `in_x4/in_x5` arg to `==`; S s shown as `?`; now `// 6 stores not shown` (frame copies of s, 0x1024..0x103c); now `mem64[local_40] = x9` (`str x9, [sp, #0x20]` at 0x1074: the literal's first word, raw) |
| interp (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G passes `&MACH_HEADER.magic + 1` as appendLiteral's interpolation (real: x20 = stack slot); S `"n=\(local_40)!"` raw slot for n; now `// 2 stores not shown` (debug copy of n); now `mem64[local_38] = x0` (`stur x0, [x29, #-0x28]` at 0x10ec: the `DefaultStringInterpolation` init result, raw) |
| interpName (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `&MACH_HEADER.magic + 1` as appendLiteral self; S literal right but `sink(String(stringInterpolation:)(?))`; now `// 5 stores not shown`: four debug copies of name and its second word into the interpolation slot (`stur x1, [x29, #-0x38]` at 0x1264), where only `mem64[local_50] = x8` is printed; now `mem64[local_40] = x0` (`stur x0, [x29, #-0x30]` at 0x1218: the `DefaultStringInterpolation` init result, raw) |
| charX (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `sinkC(?)` |
| charE (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G literal as label `s__000025fc`; S as raw `0x25fc` (bytes c3 a9, len 2 right in both); S `sinkC(?)` |
| charThumb (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G `s__000025ff`; S raw `0x25ff` (8 bytes right); S `sinkC(?)` |
| scalarA (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | S now `sinkU(65)` (truth `mov w0, #0x41`) |
| scalarEuro (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | S now `sinkU(0x20ac)` |
| staticStr (s2-Onone) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sinkS((StaticString)0x2610)` drops length 16 (x1) and flags 2 (w2) |
| fromCString (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| retSmall (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| retLarge (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| sub (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G shows only `dropFirst(2)` and passes raw `local_50`; S now `dropFirst(self: ?, 2)` (was `dropFirst(2)`): the receiver (x20 = the stack copy of s) said to be there and not named, `sinkSub(?)`; now `mem64[local_60] = x0` (`str x0, [sp, #0x20]` at 0x1554: the first word of s into the receiver slot, raw) under `// 5 stores not shown`: four debug copies of s (0x1530..0x1540) and its second word into the same slot (0x1558) |
| funcName (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| fileName (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| prefixed (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S now `hasPrefix(self: ?, String("pre", 3, 1))` (was `hasPrefix("pre", ?)`): s still `?` |
| readGlobal (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G reads addressor result via raw `in_x0`; S `sink(?)` |
| makePerson (s2-Onone) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `return ?` after the init call |
| concat (s2-Onone) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G ghost `in_x4/in_x5` arg to `+`; S s as `?` |
| optStr (s2-Onone) | Onone | DECLINED | PARTIAL | CORRECT | PARTIAL | G signature line `undefined`; nil as `ZEXT816(0)`; S `if (arg0) {"some"}` then `return ?`, nil branch not shown |
| sink (s2-Osize) | Osize | CORRECT | WRONG | DECLINED | PARTIAL | G: print is hidden in OUTLINED_FUNCTION_1, which renders `_print(...)` without the terminator and with ' '/'\n' as `&segment_command_00000020`/`&MACH_HEADER.cpusubtype+2`; S: thunk is `merged ….sink(?, ?, type metadata for Swift.String)` since cd432ca8 (was `merged sink(?, ?)`), merged body shows x21/x20/x19 raw, print(r0, " ", "\n") is right |
| sinkC (s2-Osize) | Osize | CORRECT | WRONG | DECLINED | PARTIAL | G: same broken print tail, and the call is shown as `sink((String)param_1)`; S: same as sink |
| sinkU (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G: `_OUTLINED_FUNCTION_1()` drops the array argument, and the print tail is broken; S: now stores `(arg0 & 0xffffffff)` (was raw w19), Scalar metadata and print are right |
| sinkS (s2-Osize) | Osize | DECLINED | WRONG | DECLINED | PARTIAL | G: in_x1/in_w2 raw for the StaticString pieces, broken print tail; S: x21/x20/w19 raw |
| sinkSub (s2-Osize) | Osize | DECLINED | WRONG | DECLINED | PARTIAL | G: in_x1..in_x3 raw, broken print tail; S: x22..x19 raw, box metadata as raw 0x4010 |
| switchOn (s2-Osize) | Osize | CORRECT | WRONG | DECLINED | PARTIAL | G: banana compare is `_OUTLINED_FUNCTION_3(0xd000000000000017)`, dropping x1 (the bridge 0x8000000000001460), and literals are raw bits; S: compares name "apple"/"banana-split-large-name"/"" correctly, but every return is `?` and x20/x19 are raw |
| eqYes (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: `_stringCompareWithSmolCheck(s.str, s.bridge, 0x79)` drops the "yes" arguments and invents expecting=0x79 (the asm passes w4=0); S: fast-path condition is `?` |
| neLong (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: compare(s.str, s.bridge, 0x1a) drops the literal and invents expecting=0x1a; S: `return ?`, condition `?` |
| interp (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: "!" (0x21) is shown as `&segment_command_00000020.cmd + 1`, append's self is garbage in_x2/in_x3, and it returns {"" , 0xe2..}; S now shows the buffer's first value, `mem64[local_30] = 0x3d6e; mem64[local_30 + 0x8] = 0xe200000000000000` (`stp x8, x9, [sp, #0x10]` at 0xb68: "n=" as right raw bits, so unresolved; was WRONG for dropping it), `mem64[local_38] = arg0`, both appends right, `return ?` |
| interpName (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: `sink("Hello, ")` (smol 0x202c6f6c6c6548) where sink gets the whole built string, and grow(0x22, param_1.bridgeObject) has the wrong self; S now shows both buffer values: `mem64[local_40] = 0; mem64[local_40 + 0x8] = 0xe000000000000000` before `grow(self: local_40, 34)` and `mem64[local_40] = 0x202c6f6c6c6548; mem64[local_40 + 0x8] = 0xe700000000000000` after it (`stp x8, x9, [sp]` at 0xc08: "Hello, " as right raw bits; was WRONG for dropping it), append(?) and append(". Welcome back to the app") right, `sink(?)` |
| charX (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: 0x78 'x' is shown as `section_00000068.segname`, an unrelated symbol; S: `sinkC(?)` |
| charE (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | G: raw 0xa9c3 as `&DAT_0000a9c3`, with 0xa2.. as the bridge; S: `sinkC(?)` |
| charThumb (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | G: raw bits 0xbd8f9ff08d919ff0/0xa8..; S: `sinkC(?)` |
| scalarA (s2-Osize) | Osize | CORRECT | CORRECT | CORRECT | CORRECT | S: now `sinkU(65)` |
| scalarEuro (s2-Osize) | Osize | CORRECT | CORRECT | CORRECT | CORRECT | S: now `sinkU(0x20ac)` |
| staticStr (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G: `sinkS((StaticString)0x14e0)` drops length 16 and flags 2 (x1, w2), and the pointer is raw |
| fromCString (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G: the "cstr-literal" smol is raw bits, but it is returned; S: now `return Swift.String.init(cString:)("cstr-literal")`, exact (the tail call was a bare call) |
| retSmall (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G: raw 0x746572/0xe3.. |
| retLarge (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G: raw 0xd00000000000001c/0x80000000000014e0 |
| sub (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: the Substring argument is `&MACH_HEADER.magic + 2`, an unrelated symbol, and `_dropFirst(2)` drops the string; S: dropFirst args are elided and the call is `sinkSub(?)` |
| funcName (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G: raw smol bits for "funcName()" |
| fileName (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G: raw 0xd000000000000010/0x8000000000001500 |
| prefixed (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | G: "pre" as raw 0x657270/0xe3..; S: self is `?` |
| readGlobal (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: globalName's bridge word (0x8008) is labelled `PTR___mangled_name_ref_..._00008008`, an unrelated symbol; S: `sink(?)` |
| makePerson (s2-Osize) | Osize | CORRECT | PARTIAL | CORRECT | DECLINED | G: "Alice" and the 24-byte tag are right but in raw bits; S: only `return ?` |
| concat (s2-Osize) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G: returns `param_1` (the unsuffixed s), and append's self is garbage in_x2/in_x3; S now `mem64[local_30] = x0; mem64[local_30 + 0x8] = x1` (`stp x0, x1, [sp]` at 0x1054: the buffer initialised to s, as the raw entry registers; was WRONG for dropping it), `append(self: local_30, "-suffix")`, `return ?` |
| optStr (s2-Osize) | Osize | DECLINED | PARTIAL | CORRECT | DECLINED | G: the signature result is `undefined`, the body is right with raw "some" bits; S: only `return ?` |
| intPairNotString (s3) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S elides both integer args as `ext_pair(…)` (no false string claim) |
| intPairLooksLikeHi (s3) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G renders integer 0x6968 as `&DAT_00006968` (pointer claim); S `ext_pair(…)` |
| bridgedLength (s3) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| defaultsKey (s3) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `_bridgeToObjectiveC()` / `_unconditionallyBridgeFromObjectiveC()` drop their args; S `if (x0 != 0)` raw and `return ?` |
| nsStringInit (s3) | Onone | WRONG | WRONG | CORRECT | CORRECT | G declares `void` (returns NSString) and calls `NSString(string:)()` with the "small" String dropped |
| postNote (s3) | Onone | WRONG | WRONG | CORRECT | PARTIAL | G claims `undefined8` result `return 0`, bridge() drops the name, postNotificationName drops `object:nil`; S `[… postNotificationName:? object:?]` + dead nil-branch unresolved calls; now `// 2 stores not shown`: two of the four zero words of the nil `Any?` (0xd54, 0xd58); now `mem64[local_90] = x3` before the send (`stur x3, [x29, #-0x80]` at 0xe2c: the object argument kept for its release, raw) |
| sinkS (s3) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G print(arr, sep.0, sep.1, term.0) drops terminator's 2nd word; S `print([…], ?, ?)` |
| staticNUL (s3) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | both leave the "ab\0cd…" StaticString as raw address 0x17d0 (S drops len/flags as part of the one unresolved StaticString) |
| staticNonASCII (s3) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G label `s_gr_e_static_string_000016c0`, S `0x16c0`: "größe…" bytes undecoded |
| staticQuote (s3) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| sink (s3) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G print drops terminator's 2nd word; S `print([…], ?, ?)` |
| veryLong (s3) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `sink()` with the 70-char String dropped |
| fatal (s3) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| precond (s3) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| intPairNotString (s3) | O | CORRECT | CORRECT | CORRECT | PARTIAL | S `ext_pair(…)` |
| intPairLooksLikeHi (s3) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `&DAT_00006968` for integer 0x6968; S `ext_pair(…)` |
| bridgedLength (s3) | O | CORRECT | WRONG | CORRECT | CORRECT | G `_objc_msgSend_length()` drops the receiver; literal only as `(StaticString)0x1180` |
| defaultsKey (s3) | O | CORRECT | WRONG | CORRECT | PARTIAL | G drops "key-name" and the stringForKey: argument; S `return ?` |
| nsStringInit (s3) | O | CORRECT | WRONG | CORRECT | CORRECT | G drops "small" and the initWithString: argument |
| postNote (s3) | O | WRONG | WRONG | CORRECT | CORRECT | G declares `undefined8 ... return 0`; drops "did-change-note", name and object args |
| sinkS (s3) | O | DECLINED | WRONG | DECLINED | PARTIAL | G raw `in_x1`/`in_w2`, header words and separator as `&segment_command_00000020`/`&MACH_HEADER.cpusubtype + 2`, terminator dropped; S raw x21/x20/w19 for the StaticString |
| staticNUL (s3) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | both `0x1160` unresolved |
| staticNonASCII (s3) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | both `0x11a0` unresolved |
| staticQuote (s3) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G `(StaticString)0x11c0` unresolved |
| sink (s3) | O | CORRECT | WRONG | DECLINED | PARTIAL | G symbol-address separator, terminator dropped; S raw x20/x19 for s |
| veryLong (s3) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits 0xd000000000000046 / 0x80000000000011c0 |
| fatal (s3) | O | CORRECT | WRONG | CORRECT | CORRECT | G message String shown as `&MACH_HEADER.cpusubtype + 3`/`&MACH_HEADER.magic + 2`, args shifted |
| precond (s3) | O | CORRECT | CORRECT | CORRECT | CORRECT | |
| intPairNotString (s3) | Osize | CORRECT | CORRECT | CORRECT | PARTIAL | S `ext_pair(…)` |
| intPairLooksLikeHi (s3) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G `&DAT_00006968`; S `ext_pair(…)` |
| bridgedLength (s3) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G `_objc_msgSend_length()` drops the receiver |
| defaultsKey (s3) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G drops "key-name" and the key arg; S `return ?` |
| nsStringInit (s3) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G "small" only as raw bits 0x6c6c616d73/0xe500000000000000 |
| postNote (s3) | Osize | WRONG | WRONG | CORRECT | CORRECT | G `undefined8 ... return 0`; drops name and object args |
| sinkS (s3) | Osize | DECLINED | WRONG | DECLINED | PARTIAL | G raw in_x1/in_w2, `_OUTLINED_FUNCTION_0()` drops the array (print hidden); S raw x21/x20/w19 |
| staticNUL (s3) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | both `0x11a0` unresolved |
| staticNonASCII (s3) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | both `0x11e0` unresolved |
| staticQuote (s3) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G `(StaticString)0x1200` |
| sink (s3) | Osize | CORRECT | PARTIAL | DECLINED | PARTIAL | G print hidden behind `_OUTLINED_FUNCTION_0(lVar2)`; S raw x20/x19 for s |
| veryLong (s3) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G raw String bits |
| fatal (s3) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G message as `&MACH_HEADER.*` addresses |
| precond (s3) | Osize | CORRECT | CORRECT | CORRECT | CORRECT | |
| intPairRet (s4) | Onone | CORRECT | WRONG | CORRECT | DECLINED | G integer 0x6968 as `(__int64)&DAT_00006968` (pointer claim); S only `return ?` |
| twoRet (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `Two.init(a:b:)(0x6968, 0xe200000000000000)` then `return ?` |
| takeInts (s4) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G three `_print` calls with garbage `in_x2/in_x3` separators; S `print([…], ?, ?)` |
| intPairArg (s4) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| pick (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S both literals right in the if/else, result `return ?` |
| pickLarge (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S both literals right, `return ?` |
| optStr (s4) | Onone | WRONG | CORRECT | CORRECT | PARTIAL | G declares the result `String` for a `String?` (nil = (0,0)); S "some" branch right, nil branch and result `return ?` |
| retChar (s4) | Onone | CORRECT | PARTIAL | CORRECT | PARTIAL | G `s__00001953` label, S raw `0x1953` for the "é" bytes; S also `return ?` |
| retScalar (s4) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `(Scalar)&DAT_000020ac` pointer claim for 0x20AC; S now `return 0x20ac` |
| Box.init (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S now `self.label[0..<8] = String("init-label")`, `self.other[0..<8] = String(0x1928, 0, 1)` (empty literal as a raw address), second words `…`, `return self` |
| Box.set (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `self.label[0..<8] = String("set-small")`, second word `self.label[8..<16] = …`; now `// 2 stores not shown` (debug copy of self) |
| Box.clear (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S empty literal as raw address `0x1928`, second word `…`; now `// 2 stores not shown` (debug copy of self) |
| Box.setTab (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S "tab\there" right, second word `…`; now `// 2 stores not shown` (debug copy of self) |
| countLit (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `count.getter(String("hello"), ?)`: stray `?` second operand |
| utf8Count (s4) | Onone | CORRECT | CORRECT | CORRECT | PARTIAL | S `String.utf8.getter(?, ?)`: the parameter unresolved |
| concatLits (s4) | Onone | CORRECT | WRONG | CORRECT | CORRECT | G `String.+(abc, def, SVar3)` with a garbage third arg from `in_x4/in_x5` |
| rep (s4) | Onone | CORRECT | CORRECT | CORRECT | CORRECT | |
| arr (s4) | Onone | WRONG | WRONG | CORRECT | PARTIAL | G declares `void` and drops the returned array; S literals right, `return […]` |
| dict (s4) | Onone | DECLINED | CORRECT | CORRECT | PARTIAL | G `undefined1[16]` result; S bare `"lookup-key"`, now `subscript.getter(self: ?, ?)` (was `(?)`), `return ?`; `// 3 stores not shown`: the debug copy of d and the key's second word (`str x8, [sp, #0x20]` at 0x14f4) |
| intPairRet (s4) | O | DECLINED | DECLINED | DECLINED | PARTIAL | aliased with twoRet at 0x928: G emits it only as twoRet; S `sub_928`, no header, now `return // x0 = 0x6968` (was an empty body): first word right, the second result word x1 = 0xe200000000000000 not shown |
| twoRet (s4) | O | CORRECT | WRONG | DECLINED | PARTIAL | G `return (Two)&DAT_00006968`: pointer claim, second word 0xe2… dropped; S `sub_928`, now `return // x0 = 0x6968` (was empty): a right, b (x1 = 0xe2…) not shown, result not claimed |
| takeInts (s4) | O | CORRECT | WRONG | CORRECT | CORRECT | G separator/terminator as `&segment_command_00000020` / `&MACH_HEADER.cpusubtype + 2`, terminator dropped |
| intPairArg (s4) | O | CORRECT | CORRECT | CORRECT | CORRECT | |
| pick (s4) | O | CORRECT | WRONG | CORRECT | CORRECT | G "no" as `&DAT_00006f6e` (pointer claim) |
| pickLarge (s4) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits 0x74726f6873 / 0xd000000000000017 / 0x8000000000001180 |
| optStr (s4) | O | DECLINED | PARTIAL | CORRECT | DECLINED | G `undefined1[16]` result, "some" as raw bits (nil (0,0) right); S `return ?` |
| retChar (s4) | O | CORRECT | WRONG | CORRECT | DECLINED | G `CVar1.str = &DAT_0000a9c3` pointer claim; S `return ?` |
| retScalar (s4) | O | CORRECT | WRONG | CORRECT | CORRECT | G `&DAT_000020ac`; S now `return 0x20ac` |
| Box.init (s4) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits for "init-label"/""; S now `self.label = "init-label"; self.other = ""; return self` |
| Box.set (s4) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits for both literals |
| Box.clear (s4) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | G `set_label(this, ZEXT…0xe0…)` raw; S `sub_b40(0, 0xe000000000000000)` raw, callee unnamed |
| Box.setTab (s4) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | both raw 0x6572656809626174 / 0xe8…; S callee `sub_b40` |
| countLit (s4) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G "hello" raw bits; S now `return Swift.String.count.getter("hello")` (was a bare tail call, WRONG): x0 = 0x6f6c6c6568, x1 = 0xe5<<56, `b String.count.getter` |
| utf8Count (s4) | O | CORRECT | WRONG | DECLINED | PARTIAL | G `_foreignCount((UTF8View)param_1.str)` drops the String's 2nd word; S raw x1, now `return _foreignCount(self: ?)` (was `_foreignCount()`, self dropped): `tbnz x1, #0x3c` then a bare `b _foreignCount` with x0/x1 untouched; native path `return ?` |
| concatLits (s4) | O | CORRECT | PARTIAL | CORRECT | CORRECT | G raw 0x666564636261 / 0xe6… |
| rep (s4) | O | CORRECT | WRONG | CORRECT | CORRECT | G "ab" as `&DAT_00006261`; S: now `return Swift.String.init(repeating:count:)("ab", 3)`, exact (the result was not returned) |
| arr (s4) | O | CORRECT | PARTIAL | CORRECT | PARTIAL | both `return 0x4000` (static array object; elements not recovered) |
| dict (s4) | O | DECLINED | PARTIAL | CORRECT | PARTIAL | G `undefined1[16]`, key raw bits; S `x8 == 0` raw, `return ?` both paths |
| intPairRet (s4) | Osize | DECLINED | DECLINED | DECLINED | DECLINED | aliased with twoRet at 0x928: G only as twoRet; S `sub_928 { OUTLINED_FUNCTION_6() }` |
| twoRet (s4) | Osize | CORRECT | WRONG | DECLINED | DECLINED | G `return (Two)&DAT_00006968`, second word dropped; S unnamed `sub_928`, no result |
| takeInts (s4) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G symbol-address separator, terminator dropped |
| intPairArg (s4) | Osize | CORRECT | CORRECT | CORRECT | CORRECT | |
| pick (s4) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G "no" as `&DAT_00006f6e` |
| pickLarge (s4) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits (0x8000000000001140) |
| optStr (s4) | Osize | DECLINED | PARTIAL | CORRECT | DECLINED | G `undefined1[16]`, raw bits; S `return ?` |
| retChar (s4) | Osize | CORRECT | WRONG | CORRECT | DECLINED | G `&DAT_0000a9c3`; S `return ?` |
| retScalar (s4) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G `&DAT_000020ac`; S now `return 0x20ac` |
| Box.init (s4) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | G "init-label" as `extraout_x8/x9` from OUTLINED_FUNCTION_7; S now `self.label = "init-label"; self.other = ""`, still `return ?` |
| Box.set (s4) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits |
| Box.clear (s4) | Osize | CORRECT | PARTIAL | CORRECT | DECLINED | G `set_label(this, ZEXT…)` raw; S now `sub_b24(…)` (was `sub_b24(0, 0xe0…)`): callee unnamed, both argument words elided, no value shown |
| Box.setTab (s4) | Osize | CORRECT | PARTIAL | CORRECT | DECLINED | G raw bits; S now `sub_b24(…)` (was the raw bits 0x6572656809626174 / 0xe8…): callee unnamed, arguments elided, no value shown |
| countLit (s4) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits; S now `return Swift.String.count.getter("hello")` (was the bare tail call, WRONG), same asm as O |
| utf8Count (s4) | Osize | CORRECT | WRONG | DECLINED | PARTIAL | G drops the String's 2nd word; S raw x1, now `return _foreignCount(self: ?)` (was `_foreignCount()`, self dropped), native path `return ?` |
| concatLits (s4) | Osize | CORRECT | PARTIAL | CORRECT | CORRECT | G raw bits |
| rep (s4) | Osize | CORRECT | WRONG | CORRECT | CORRECT | G `&DAT_00006261`; S: now `return Swift.String.init(repeating:count:)("ab", 3)`, exact |
| arr (s4) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | both `return 0x4000` |
| dict (s4) | Osize | DECLINED | PARTIAL | CORRECT | PARTIAL | G `undefined1[16]`, raw key bits; S raw x8, `return ?` |
| sink (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `print(arr, sep.0, sep.1, term.0)` drops the terminator's 2nd word; S `print([…], ?, ?)` |
| two (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` and every `appendLiteral()` drop their args, `literalCapacity(6)` drops interpolationCount 2, literals only as addr/len (0xdd0,2); S `"a=\(local_48), b=\(local_50)"` exact and in order, but raw slots for a/b and `String(stringInterpolation:)(?)`; now `// 4 stores not shown` (debug copies of a and b); now `mem64[local_40] = x0` (`stur x0, [x29, #-0x30]` at 0x69c: the `DefaultStringInterpolation` init result, raw) |
| only (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` drops its arg, `appendLiteral()` args dropped; S `"\(local_40)"` raw slot, `(?)`; now `// 2 stores not shown` (debug copy of a); now `mem64[local_38] = x0` (0x820: the `DefaultStringInterpolation` init result, raw) |
| escaped (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` drops arg, literals only as (0xdd9,2)/(0xddc,5); S `"q\"\(local_40)\n\\end"` byte-exact, raw slot, `(?)`; now `// 2 stores not shown` (debug copy of a); now `mem64[local_38] = x0` (0x920: the `DefaultStringInterpolation` init result, raw) |
| nonASCII (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` drops arg, literals (0xde2,9,0)/(0xdec,4,0) undecoded; S `"größe: \(local_40) €"` byte-exact, raw slot, `(?)`; now `// 2 stores not shown` (debug copy of a); now `mem64[local_38] = x0` (0xa2c: the `DefaultStringInterpolation` init result, raw) |
| longLead (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` drops arg (capacity 0x1f,1 right); S literal exact, raw slot, `(?)`; now `// 2 stores not shown` (debug copy of a); now `mem64[local_38] = x0` (0xb44: the `DefaultStringInterpolation` init result, raw) |
| bracket (s5) | Onone | CORRECT | WRONG | CORRECT | PARTIAL | G `sink()` drops arg, `literalCapacity(2)` drops count 1; S `"[\(local_50)]"`, raw slot, `(?)`; now `// 5 stores not shown`: four debug copies of s and its second word into the interpolation slot (0xca0); now `mem64[local_40] = x0` (0xc5c: the `DefaultStringInterpolation` init result, raw) |
| sink (s5) | O | CORRECT | WRONG | DECLINED | PARTIAL | G separator as `&segment_command_00000020`/`&MACH_HEADER.cpusubtype + 2`, terminator dropped; S raw x20/x19 for s, `print(r0, " ", "\n")` right |
| two (s5) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `append(desc, in_x2/in_x3)` fabricated args, ends `sink("")`; S now `mem64[local_50] = 0x3d61; mem64[local_50 + 0x8] = 0xe200000000000000` (`stp x8, x9, [sp, #0x10]` at 0x6d0: "a=" as right raw bits, so unresolved; was WRONG for dropping it), `mem64[local_58] = arg0` then `= arg1` before each `description.getter(self: local_58)` (0x6d4, 0x720), `append(", b=")`, `sink(?)` |
| only (s5) | O | CORRECT | WRONG | CORRECT | CORRECT | G `get_description()` drops the value a (self/metadata/witness); S now `mem64[local_28] = arg0` (`str x0, [sp, #0x8]` at 0x784) above `sink(description(self: local_28))`: the slot holds a named value and nothing is unresolved (was PARTIAL for the raw slot) |
| escaped (s5) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `escaped(param_1)` drops the 4 literal args; S `"q\""` exact, "\n\\end" only as raw bits 0x646e655c0a/0xe5… |
| nonASCII (s5) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `escaped(param_1)` drops the literal args; S both segments only as correct raw bits |
| merged escaped (s5) | O | WRONG | WRONG | DECLINED | PARTIAL | both headers claim one Int param; body reads x1..x4 (lead and tail Strings). G `sink(in_x1,in_x2)` claims the lead literal is sunk; S now `mem64[local_40] = arg1; mem64[local_40 + 0x8] = arg2` (`stp x1, x2, [sp, #0x10]` at 0x820: the lead segment as the buffer's first value; was WRONG for omitting it) and `mem64[local_48] = arg0`, tail appended as `?` (x3, x4), `sink(?)`; S interface: the body now names x1/x2 as arguments beyond the header's one and leaves x3/x4 as `?`, so DECLINED as the merged sink row is (was WRONG for missing all four) |
| longLead (s5) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `sink(0xd000…1f, 0x8000…a00)` claims sink(lead literal) without the number; S now `mem64[local_30] = 0; mem64[local_30 + 0x8] = 0xe000000000000000`, `grow(self: local_30, 33)`, then `mem64[local_30] = 0xd00000000000001f; mem64[local_30 + 0x8] = "this is a long leading segment "` (`stp x9, x8, [sp, #0x10]` at 0x8d4: count and flags as raw bits, the literal's object named, 31 bytes exact; was WRONG for dropping it), `mem64[local_38] = arg0`, `sink(?)` |
| bracket (s5) | O | CORRECT | WRONG | CORRECT | PARTIAL | G `append(param_1, in_x2/in_x3)` and "[" / "]" as `&segment_command_00000020.initprot + 1` / `.maxprot + 3`; S now `mem64[local_30] = 91; mem64[local_30 + 0x8] = 0xe100000000000000` (`stp x8, x9, [sp]` at 0x944: "[" as right raw bits, so unresolved; was WRONG for dropping it), appends s as `?`, `append("]")`, `sink(?)` |
| sink (s5) | Osize | CORRECT | WRONG | DECLINED | PARTIAL | as at -O |
| two (s5) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G outlined calls without args, `append(", b=", in_x2/in_x3)` fabricated; S now `mem64[local_50] = 0x3d61; mem64[local_50 + 0x8] = 0xe200000000000000` (`stp x8, x9, [sp, #0x10]` at 0x6c8: "a=" as right raw bits; was WRONG for dropping it), each number appended as `?` behind `OUTLINED_FUNCTION_3(…)`, `append(", b=")`, the sink call inside `OUTLINED_FUNCTION_2(…)` |
| only (s5) | Osize | CORRECT | PARTIAL | CORRECT | PARTIAL | G `sink(OUTLINED_FUNCTION_0())` right but opaque; S `OUTLINED_FUNCTION_0(); sink(?)` |
| escaped (s5) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G `escaped(param_1)` drops literal args; S "\n\\end" raw bits |
| nonASCII (s5) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G drops literal args; S raw bits for both segments |
| merged escaped (s5) | Osize | WRONG | WRONG | DECLINED | PARTIAL | headers miss x1..x4; G `append((in_x3,in_x4),(in_x2,in_x3))` fabricated pairing; S now `mem64[local_40] = arg1; mem64[local_40 + 0x8] = arg2` (`stp x1, x2, [sp, #0x10]` at 0x7d0: the lead segment as the buffer's first value; was WRONG for omitting it), both appends `?`, the description and sink calls inside `OUTLINED_FUNCTION_0(…)` and `OUTLINED_FUNCTION_2(…)`; S interface: x1/x2 now named as arguments, x3/x4 `?`, so DECLINED (was WRONG for missing all four) |
| longLead (s5) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G drops the 31-byte lead literal and `grow(0x21, in_x1)` has a fabricated arg; S now `mem64[local_30] = 0xd00000000000001f; mem64[local_30 + 0x8] = "this is a long leading segment "` after `grow(self: local_30, 33)` (`stp x9, x8, [sp, #0x10]` at 0x860: count and flags as raw bits, the literal's object named, 31 bytes exact; was WRONG for dropping it), the number appended as `?`, description and sink inside `OUTLINED_FUNCTION_0(…)` and `OUTLINED_FUNCTION_2(…)` |
| bracket (s5) | Osize | CORRECT | WRONG | CORRECT | PARTIAL | G as at -O; S now `mem64[local_30] = 91; mem64[local_30 + 0x8] = 0xe100000000000000` (`stp x8, x9, [sp]` at 0x8a8: "[" as right raw bits; was WRONG for dropping it), appends s as `?`, `append("]")`, `sink(?)` |
