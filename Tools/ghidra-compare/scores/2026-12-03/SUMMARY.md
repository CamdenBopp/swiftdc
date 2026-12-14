# Re-score of swiftdc's columns at c7903f8, totalled by Tools/ghidra-compare/tally.py

| | swiftdc 3837ea3 | swiftdc 5f012f8 | swiftdc c2d82b6 | swiftdc c7903f8 | Ghidra 12.2 |
|---|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 14% | 13% | 12% | 10% | 35% |
| Swift areas: body correct | 21% | 24% | 28% | 30% | 40% |
| All areas: interface correct | 67% | 67% | 68% | 68% | 78% |
| All areas: interface wrong | 14% | 10% | 10% | 3% | 10% |
| All areas: body correct | 26% | 33% | 34% | 35% | 54% |
| All areas: body wrong | 23% | 18% | 17% | 9% | 30% |
| All areas: body partial or declined | 51% | 49% | 48% | 55% | 16% |

swiftdc counts, 2,601 builds, c2d82b6 to c7903f8: interface 1760 / 256 / 585 to 1776 / 85 / 740 (correct / wrong / declined); body 895 / 970 / 448 / 288 to 921 / 1154 / 245 / 281 (correct / partial / wrong / declined). On the six Swift areas (1,077 builds) the body is correct on 320 (was 300) and wrong on 109 (was 126).

Rows whose swiftdc render changed were re-scored (the other rows and both Ghidra columns are copied): 431 rows examined and 253 changed score, 252 up and 1 down, by the per-area counts in each table's re-score paragraph. One row went down: coll3.mod3 at -O, whose new loop update printed an unsigned test as a signed `<`.
