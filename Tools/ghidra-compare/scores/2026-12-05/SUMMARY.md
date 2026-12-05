# Re-score of swiftdc's columns at efecd5db, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 3837ea3 | swiftdc 5f012f8 | swiftdc c2d82b6 | swiftdc c7903f8 | swiftdc efecd5db | Ghidra 12.2 |
|---|---|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 14% | 13% | 12% | 10% | 9% | 35% |
| Swift areas: body correct | 21% | 24% | 28% | 30% | 31% | 40% |
| All areas: interface correct | 67% | 67% | 68% | 68% | 68% | 78% |
| All areas: interface wrong | 14% | 10% | 10% | 3% | 3% | 10% |
| All areas: body correct | 26% | 33% | 34% | 35% | 37% | 54% |
| All areas: body wrong | 23% | 18% | 17% | 9% | 9% | 30% |
| All areas: body partial or declined | 51% | 49% | 48% | 55% | 54% | 16% |

swiftdc counts, 2,601 builds, c7903f8 to efecd5db: interface 1776 / 85 / 740 to 1770 / 85 / 746 (correct / wrong / declined); body 921 / 1154 / 245 / 281 to 967 / 1138 / 232 / 264 (correct / partial / wrong / declined). On the six Swift areas (1,077 builds) the body is correct on 338 (was 320) and wrong on 98 (was 109).

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 480 of 5,991 rendered functions changed text, 193 scored rows were examined and 68 changed score, 60 up and 8 down, by the per-area counts in each table's re-score paragraph. The eight down: `vla` in six frames builds, interface CORRECT to DECLINED, where a true `return // x0 = buffer0` comment came back and the rubric reads an x0 comment as no result claim; and `S2.subscript(i:j:)` in two packs builds, body DECLINED to WRONG, where `return ?` became `return (arg0 + arg1)` and the tables score a checked add shown without its overflow trap as WRONG (the makeColl precedent).

The input hashes in RUN.tsv are of a rebuilt corpus: 103 files differ from the 2026-12-03 run's as files, and every one's code matches MANIFEST.tsv (`corpus/check.sh`: 173 dylibs, 0 not matching).
