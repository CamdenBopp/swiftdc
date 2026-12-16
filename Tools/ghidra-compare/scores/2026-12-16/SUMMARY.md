# Re-score of swiftdc's columns at facc1c96, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 852d82be | swiftdc 233e9c48 | swiftdc facc1c96 | Ghidra 12.2 |
|---|---|---|---|---|
| All areas: interface correct | 68% | 68% | 67% | 78% |
| All areas: interface wrong | 2% | 2% | 2% | 10% |
| All areas: body correct | 40% | 41% | 40% | 54% |
| All areas: body wrong | 8% | 7% | 6% | 30% |
| All areas: body partial or declined | 53% | 52% | 54% | 16% |

swiftdc counts, 2,601 builds, 233e9c48 to facc1c96: interface 1768 / 43 / 790 to 1732 / 42 / 827 (correct / wrong / declined); body 1056 / 1113 / 184 / 248 to 1044 / 1150 / 159 / 248 (correct / partial / wrong / declined).

Rows whose swiftdc render changed were re-scored; the other rows and both Ghidra columns are copied. 855 of the 5,991 rendered functions changed text across 30 code commits (233e9c48 to facc1c96). 302 changed functions matched a scored row and were examined, with `-[T setFrame:]` found by hand; the other 553 are value witnesses, outlined copies, stdlib specializations, `__allocating_init`, the profile runtime and the availability check, which are not scored. 81 function-builds changed score. No row became wrong. 49 went down, all of them to a decline:

- Interface correct to declined, 36, with body correct to partial in 12 of them: a void C function that ends in `b use` now ends `use(…)` then `return // x0 = ?` (globals `passMut`, `passMutTwice`, `passPtr`, `passGPtr`, `passKStr`, `passGStr`, `passField`, `storeThenUse`, `passVol`, `aliasStore` at cglob2_O2 and cglob2_Os; `passAddr`, `passVal`, `passArr2`, `passArrAddr`, `passStr`, `passKCF`, `passGCF`, `passLit` at cglob3_O2 and cglob3_Os). facc1c96. All 36 were checked against the listing: each is one block ending in `b _use` or `b _useObj`, and each source function is void. The earlier render showed no result, which was right for these and wrong for the value-returning functions of the same shape (`tail_caller`, `callu`, the 2026-12-13 switch rows). The binary does not tell the two apart, so the render now says so in both.
- Body correct to partial, 13: a method that sends to super now prints the `objc_super` pair it builds, `mem64[local_20] = self; mem64[local_20 + 0x8] = x8`, with the class word as a raw register (objcrt `-[Kid scale]`, `-[P initWithN:]`, `+[Q name]` at the four optimized builds, `-[U superLen]` at rt5-O2). True against the listing (`stp x0, x8, [sp]`), and `[super scale]` already says it. Filed as `objc-super-pair-printed` in docs/issues.md.

32 went up:

- Body wrong to partial, 18: a vector register that was not the stored value is now `?` (frames `fuse` at 11 builds, 33055ee5); a frame store given to a call is shown (frames `fpKeep` at 5 builds and `protected` at frames_tsan, whose dropped store was the wrong; strings `fromCString` at s2-O, whose literal bytes are now on the page, undecoded). 3aa27a7b.
- Body wrong to correct, 6: a tail call's result is returned (globals `bumpCount` and `bumpMain` at sglob_O and sglob_Osize; wrappers `SumBuilder.buildBlock` at pw_O and pw_Osize). 6ee3691f, 8971a4fe.
- Body partial to correct, 7: the same for linker `Mg2.k1`, `k2`, `k3`; and a store through an allocation names it (`let r0 = swift_allocObject(…)`, `mem64[r0 + 0x20] = arg0`) where it printed raw x0 (switch `ssw.sink` and `ssw2.s` at -O and -Osize). 20e48e1f, 0ad4b037.
- Interface and body wrong to declined and partial, 1: globals `c_entry` at sglob_Onone now reads `let r0 = SG.cEntry(?)`, `return // x0 = r0`. b982c497.

Renders that changed with no score change: store bases that name the allocating call (`r0`) beside another unresolved piece (strings `sink`, `sink2`, `sinkS`, `sinkSub`; the actors task-creation rows; frames `tempFixed`, `bigTuple`; packs `makeColl`, `anySeq`; `mutOs.clear`); frame stores of arguments at -Onone (`mem64[local_40] = arg0`) in rows that are partial or wrong for another reason; `&swift_bridgeObjectRelease`, `&_swiftEmptyArrayStorage` and `&extVal` where an address is meant; a metadata address named (`type metadata for Act1.E` for `0x80b0`) and a runtime call's type operand kept; `mem128[…] = ?` for `= q0`; linker and intmath tail calls that were already declined gain `return // x0 = ?`. Store bases were checked against the listing in `tempFixed` (sf_O), `G.anySeq` (g_O), `mutOs.clear`, `-[Kid dict:]` (rt1-O2) and both `pw.Store.first.modify` builds; `ssw.biasCalls`' select of two allocations, `((arg0 > 25) ? r1 : r0)`, is true to its two arms. `pw.Store.first.modify` stays wrong at three builds: `yield ?` is shown, but `Array.subscript.modify(r0, 0)` omits its receiver. The per-area "Totals" tables inside the area files are as written on their own dates; tally.py is the source for current counts.

The corpus is the pinned one: corpus/check.sh matched all 173 dylibs' code to MANIFEST.tsv.
