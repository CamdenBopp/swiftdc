# Re-score of swiftdc's columns at f5d702d3, totalled by Tools/ghidra-compare/tally.py

| | swiftdc c7903f8 | swiftdc efecd5db | swiftdc f5d702d3 | Ghidra 12.2 |
|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 10% | 9% | 9% | 35% |
| Swift areas: body correct | 30% | 31% | 31% | 40% |
| All areas: interface correct | 68% | 68% | 68% | 78% |
| All areas: interface wrong | 3% | 3% | 3% | 10% |
| All areas: body correct | 35% | 37% | 38% | 54% |
| All areas: body wrong | 9% | 9% | 9% | 30% |
| All areas: body partial or declined | 55% | 54% | 53% | 16% |

swiftdc counts, 2,601 builds, efecd5db to f5d702d3: interface 1770 / 85 / 746 to 1768 / 85 / 748 (correct / wrong / declined); body 967 / 1138 / 232 / 264 to 976 / 1129 / 232 / 264 (correct / partial / wrong / declined). On the six Swift areas (1,077 builds) the body is correct on 339 (was 338) and wrong on 98 (unchanged).

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 24 of 5,991 rendered functions changed text across 52 commits, 22 scored rows were examined and 11 changed score, 9 up and 2 down. Up: `-[Kid scale]` in six objcrt builds (`return ([super scale] * 3.0)`), `-[L addDbl:]` in two (`@(3.5)`), and `ident` at packs g Onone (`return result`). Down: `passAddr` and `passArrAddr` at globals cglob3_O0, interface CORRECT to DECLINED, where a true `return // x0 = extVal` comment now ends a void function and the rubric reads an x0 comment as no result claim (the `passKStr` and 2026-12-05 `vla` precedent).

One true detail was lost outside the scored rows: a merged `withMutation` specialization at wrappers obs -Osize now passes `?` where it passed the key path `arg0` (lost at 9ac22ee2; issues.md `merged-spec-keypath-lost`).

The corpus is the 2026-12-05 build: every input hash in RUN.tsv matches that run's.
