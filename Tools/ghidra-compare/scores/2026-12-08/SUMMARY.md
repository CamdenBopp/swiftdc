# Re-score of swiftdc's columns at 73a8eaaf, totalled by Tools/ghidra-compare/tally.py

| | swiftdc efecd5db | swiftdc f5d702d3 | swiftdc 73a8eaaf | Ghidra 12.2 |
|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 9% | 9% | 9% | 35% |
| Swift areas: body correct | 31% | 31% | 31% | 40% |
| All areas: interface correct | 68% | 68% | 68% | 78% |
| All areas: interface wrong | 3% | 3% | 3% | 10% |
| All areas: body correct | 37% | 38% | 38% | 54% |
| All areas: body wrong | 9% | 9% | 9% | 30% |
| All areas: body partial or declined | 54% | 53% | 53% | 16% |

swiftdc counts, 2,601 builds, f5d702d3 to 73a8eaaf: interface 1768 / 85 / 748 to 1768 / 86 / 747 (correct / wrong / declined); body 976 / 1129 / 232 / 264 to 982 / 1124 / 231 / 264 (correct / partial / wrong / declined). On the six Swift areas (1,077 builds) the body is correct on 339 (unchanged) and wrong on 97 (was 98).

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 114 of 5,991 rendered functions changed text across 69 commits, most of them coroutine accessors, value witnesses and metadata completion functions, which are not scored. 38 scored rows were examined and 9 changed score, 8 up and 1 down. Up: `-[L addArr:]` and `-[L addDict:]` in four objcrt builds (`@[@"p", @"q"]`, `@{@"k": @"v"}`), `-[U weakBlock]` in two (`block(__14-[U weakBlock]_block_invoke)`), and `Store.first.read` at pw -O and -Osize (`yield ?` where it read `return`). Down: `Wrap.double` at packs g2 O, DECLINED/PARTIAL to WRONG/WRONG. It now reads `return (type metadata for Self << 1)`, but the method of `extension Wrap where T == Int` is concrete, takes no metadata, and returns self.v << 1. That is a soundness regression from 17dbfc33 (issues.md same-type-extension-self-metadata).

Four renders lost a true raw register to `?` in a condition, with no score change: passIso (actors act1-Osize), dropK (collections coll2-Osize), vla_cond (frames cond) and the Store.subscript getter (packs g O, Osize, evo). 59fde19d made a register a call may have written read as unknown in a condition.

The corpus is the pinned one: corpus/check.sh matched all 173 dylibs' code to MANIFEST.tsv. The input hashes in RUN.tsv differ from 2026-12-07's for every -O0 and -Onone build, which embed their build path, and are equal for the rest. f5d702d3's renders were made again from a fresh release build of that revision (its binary hashes differently from the one recorded in 2026-12-07/RUN.tsv, since the build path differs), because the earlier run's renders were not kept.
