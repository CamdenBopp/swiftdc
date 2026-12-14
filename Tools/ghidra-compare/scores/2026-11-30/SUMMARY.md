# Re-score of swiftdc's columns at c2d82b6, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 3837ea3 | swiftdc 5f012f8 | swiftdc c2d82b6 | Ghidra 12.2 |
|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 14% | 13% | 12% | 35% |
| Swift areas: body correct | 21% | 24% | 28% | 40% |
| All areas: interface correct | 67% | 67% | 68% | 78% |
| All areas: interface wrong | 14% | 10% | 10% | 10% |
| All areas: body correct | 26% | 33% | 34% | 54% |
| All areas: body wrong | 23% | 18% | 17% | 30% |
| All areas: body partial or declined | 51% | 49% | 48% | 16% |

swiftdc counts, 2,601 builds, 5f012f8 to c2d82b6: interface 1748 / 263 / 590 to 1760 / 256 / 585 (correct / wrong / declined); body 862 / 990 / 466 / 283 to 895 / 970 / 448 / 288 (correct / partial / wrong / declined).

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 427 function builds examined and 115 changed score, by the per-area counts in each table's re-score paragraph (three of the examined rows are macro accessors outside the totals).
