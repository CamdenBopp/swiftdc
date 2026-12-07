# Readiness evidence ledger

The reviewed corpus scores and the engineering readiness estimates answer
different questions. `score.py snapshot` totals the hand-reviewed function
grades in `Tools/ghidra-compare/scores/<date>`. Its denominator, source
revision, executable hash, input count, and score-file hashes are recorded in
the resulting JSON. Correct, partial, wrong, and declined remain separate;
there is no synthetic percentage that gives partial output arbitrary credit.

The `assessments/` files preserve dated engineering judgments. The 83% for
Objective-C behavior and the weighted overall 84.55% from the December 6
report are estimates, not measured accuracy. `assessment` validates the
declared weights and computes the latter; it never derives it from fixture
scores. A changed estimate needs a written rationale and new date. Do not
edit an old assessment to make a trend look smoother.

To make a new reviewed snapshot after a corpus rerender and adjudication:

```sh
python3 Tools/readiness/score.py snapshot --date YYYY-MM-DD \
  --output Tools/readiness/snapshots/YYYY-MM-DD.json
python3 Tools/readiness/score.py trend Tools/readiness/snapshots/*.json \
  --output Tools/readiness/trend.csv
python3 Tools/readiness/score.py assessment-trend \
  Tools/readiness/assessments/*.json \
  --output Tools/readiness/assessment-trend.csv
```

The corpus `RUN.tsv` and `RUBRIC.md` must exist. Verify the 173 input code
hashes with `Tools/ghidra-compare/corpus/check.sh <built-corpus-dir>` when
building a new corpus; `score.py` records the input hashes but does not rerun
or review the decompiler. Compare changed renders against source and machine
code, adjudicate all changed scored rows, and record carry-forward rows and
limitations in the score directory. The snapshot is a reproducible tally of
those human grades, not an independent correctness oracle or a current-head
measurement when its pinned revision is older than HEAD.

`trend.csv` makes the denominator and grade mix visible per area. Compare
rates only across snapshots with the same corpus and rubric; a new corpus or
rubric needs an explicit break in the series. The committed December 3 and
December 5 snapshots are historical baselines. The December 6 assessment is
kept separately because its 83% Objective-C judgment cannot be calculated
from the 389 reviewed Objective-C fixture bodies.

The tests run from the repository root:

```sh
python3 -m unittest Tools/readiness/test_score.py
```
