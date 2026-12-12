# Re-score of swiftdc's columns at 852d82be, totalled by Tools/ghidra-compare/tally.py

| | swiftdc f5d702d3 | swiftdc 73a8eaaf | swiftdc 852d82be | Ghidra 12.2 |
|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 9% | 9% | 9% | 35% |
| Swift areas: body correct | 31% | 31% | 31% | 40% |
| All areas: interface correct | 68% | 68% | 68% | 78% |
| All areas: interface wrong | 3% | 3% | 2% | 10% |
| All areas: body correct | 38% | 38% | 40% | 54% |
| All areas: body wrong | 9% | 9% | 8% | 30% |
| All areas: body partial or declined | 53% | 53% | 53% | 16% |

swiftdc counts, 2,601 builds, 73a8eaaf to 852d82be: interface 1768 / 86 / 747 to 1768 / 60 / 773 (correct / wrong / declined); body 982 / 1124 / 231 / 264 to 1030 / 1111 / 205 / 255 (correct / partial / wrong / declined). The six Swift areas (1,077 builds) did not move: every score change is in frames, globals and linker, which are C.

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 624 of 5,991 rendered functions changed text across 72 commits, 30 of them code. 193 scored rows were examined, plus 19 the row matcher missed and that were read by hand. 83 function-builds changed score and none went down:

- Body partial to correct, 39: a global is now named where its raw address was the one unresolved piece (frames `sink`, `lj`, `sj`; globals `use`, `use2`, `useObj`, `storeThenUse`). Sprint 215, b59afa95.
- Body declined to correct, 9: linker leaf helpers now end in `return // x0 = <value>`, each checked against the disassembly.
- Interface wrong to declined, 26: value-returning C functions that showed no return now end in `return // x0 = ?` or `// d0 = ?`. In 17 the body goes from wrong to partial with it; in 9 (`fuse`) the body stays wrong for its store.
- Body wrong to partial, 9: `big_fp` in eight frames builds and `tempAlloc` at sf_tsan.

The re-score found one regression and it was fixed before the tables were written. `big_fp` at f2_O0 and f2_pat0 read `return // d0 = ?` at 73a8eaaf and `return // x0 = local_11198` at 44baa409: the buffer `sink` left in x0, standing where a double result is. 852d82be comments the d0 the function wrote. The same wrong comment was already scored WRONG in eight other builds on 2026-12-08, and the fix moves those to partial. docs/PRODUCTION-READINESS.md, 2026-12-12, has the record.

Renders that changed with no score change: a continuation call printed as an unresolved indirect call now reads `resume Callee(abort: false)` (actors `bump`, `deposit`; collections `setAt`; wrappers `first` getter, `addFirst`, `readFirst`; frames `bigTuple`), still partial for a raw store beside it. A raw register in a store address became `?` in four packs getters and `rep`, `tempAlloc`. Stack-guard tails gained `// no fall-through`. Notes on rows whose score did not move were left as written on 2026-12-08, so a few still call a now-named global raw.

The corpus is the pinned one: corpus/check.sh matched all 173 dylibs' code to MANIFEST.tsv. 41 input hashes in RUN.tsv differ from 2026-12-08's, the -O0 and -Onone builds that embed their build path. 73a8eaaf's renders were made again from a fresh release build of that revision (its binary hashes differently from the one recorded in 2026-12-08/RUN.tsv, since the build path differs), because the earlier run's renders were not kept.
