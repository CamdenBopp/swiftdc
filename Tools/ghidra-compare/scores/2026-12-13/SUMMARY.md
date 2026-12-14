# Re-score of swiftdc's columns at 233e9c48, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 73a8eaaf | swiftdc 852d82be | swiftdc 233e9c48 | Ghidra 12.2 |
|---|---|---|---|---|
| All areas: interface correct | 68% | 68% | 68% | 78% |
| All areas: interface wrong | 3% | 2% | 2% | 10% |
| All areas: body correct | 38% | 40% | 41% | 54% |
| All areas: body wrong | 9% | 8% | 7% | 30% |
| All areas: body partial or declined | 53% | 53% | 52% | 16% |

swiftdc counts, 2,601 builds, 852d82be to 233e9c48: interface 1768 / 60 / 773 to 1768 / 43 / 790 (correct / wrong / declined); body 1030 / 1111 / 205 / 255 to 1056 / 1113 / 184 / 248 (correct / partial / wrong / declined).

Rows whose swiftdc render changed were re-scored; the other rows and both Ghidra columns are copied. 444 of the rendered functions changed text across 31 code commits (852d82be to 233e9c48). 160 changed functions matched a scored row and were examined; the other 284 are value witnesses, the profile runtime and `__initializeAvailabilityCheck`, which are not scored, plus four user functions read by hand (`im2.divFull` at -O and -Osize, `im2.umull` at -Onone, `ssw.Op.init(rawValue:)` at -O, which is unscored). 45 function-builds changed score and none went down:

- Interface wrong to declined with body wrong to partial, 16: a C function whose tail calls ended in a bare `return` now ends them `return // x0 = ?` (switch `dense_bias`, `sparse`, `bittest`, `duptargets`, `wide` at csw_O2 and csw_Os, `fall` at csw3_O2 and csw3_Os; linker `cond_tail` at four builds). 92c54b73.
- Interface wrong to declined, body still wrong, 1: linker `tail_noreturn_cmp`, whose lost branch is unchanged.
- Body partial to correct, 16: the one raw register was a zero test that now names its value (intmath `sdivF`, `udivF`, `sremF`, `uremF`, `umulTrap` and `im2.umull`, 12 builds; frames `cbig`, `csmall`; objcrt `-[P initWithN:]` at two builds). ba201848.
- Body declined to correct, 7: a collection's count is read (`return arg0.count`, `return (arg0.count == 0)`): collections `cnt` and `empty` at -O and -Osize, packs `countDict` at three builds. 73859de2, 1f82231d.
- Body wrong to correct, 3: a tail call's String result is returned (strings `fromCString` at s2-Osize, `rep` at s4 -O and -Osize). 367af525.
- Body wrong to partial, 2: a specialized callee no longer takes fabricated arguments (collections `push` at -Osize, `coll2.popL` at -Osize). 22fcb17b.

The re-score found one wrong render and it was fixed before the tables were written. `weakRead` at cglob_O2 and cglob_Os (truth `&weakExt ? weakExt : -1`) read `if (x8 == 0)` at 852d82be and `if (weakExt == 0)` from ba201848 on: a test of the symbol's address written as a test of its value. 233e9c48 renders `if (&weakExt == 0)`; the row stays D/P. docs/PRODUCTION-READINESS.md, 2026-12-13, has the record. Two more leads were filed in docs/issues.md from the same reading: `bound-address-as-argument` and `c-call-result-exit-bare`.

Renders that changed with no score change: conditions that named a raw register now name the argument or `arg0.count` beside another unresolved piece (most collections rows, switch `holes`, `fall`, `negbias`, the `ssw` and `ssw2` rows, frames `vla` and `tempAlloc`, `Mg2.sumUp`); `return // x0 = ?` became `return // x0 = arg0` in value witnesses; `__initializeAvailabilityCheck` reads `&_availability_version_check != 0`. Each condition shape was checked against the listing in at least one build (`atU`, `at32`, `incPairs`, `dropK`, `bsum`, `isSorted`). The per-area "Totals" tables inside the area files are as written on their own dates; tally.py is the source for current counts.

The corpus is the pinned one: corpus/check.sh matched all 173 dylibs' code to MANIFEST.tsv.
