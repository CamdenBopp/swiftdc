#!/bin/bash
# The one gate every change passes before it reaches origin/dev.
#
#   Tools/integration-gate.sh          check HEAD against origin/dev
#   Tools/integration-gate.sh --push   check, then push HEAD to dev
#
# One gate runs at a time on this host (a lock), so two agents never
# measure or push over each other. It checks the committed HEAD of the
# worktree it is called from, in a worktree of its own ($SWIFTDC_GATE_TREE,
# default <repo>-gate, created on first use and kept for its incremental
# builds), so the caller can keep editing and building while it runs.
# Never edit in the gate's tree: each run resets it to the commit under
# test. In order:
#
#   1. HEAD fast-forwards origin/dev (rebase first if it does not).
#   1b. The privacy guard (Tools/privacy-check.py) and its own tests: the
#      lines the change adds and its commit messages, then the whole tree.
#      Home paths, installed-app paths, addresses, credential shapes, a
#      quoted source path from another binary and session links fail the
#      gate unless Tools/privacy-allow.txt lists them with a reason. The
#      identifiers of private apps are checked only where the git-ignored
#      Tools/audit/private-terms.txt exists in the calling checkout;
#      SWIFTDC_GATE_REQUIRE_TERMS=1 makes its absence a failure.
#   2. Fixtures come from the content-addressed cache (Tools/fixtures.sh).
#   3. The full enforcing suite, while the release build runs beside it
#      in .build-release, then renders and measures HEAD into the
#      blast-radius cache.
#   4. Blast radius against origin/dev's release binary, all four views,
#      fixtures and the swift-syntax dylibs. Every changed line must be
#      explained in its commit; the gate prints the counts and the diffs'
#      paths, it cannot judge them. The same step holds HEAD to the cost
#      budget (instructions retired and peak footprint, per render and on
#      four whole-image runs; Tools/blast-radius.sh --perf). A commit that
#      pays for something on purpose says so in a `Perf-cost: <reason>`
#      line, and the gate passes with the reason printed.
#   5. The fixed receiver audit with HEAD's release binary, and its
#      self-test: a clean run must observe all 42 cases and 42 controls,
#      and a failed render and a hidden call must each fail the audit by
#      the identity injected (Tools/receiver-audit.py --self-test).
#   6. The audit baseline: `swiftdc audit` on every fixture dylib with
#      HEAD's release binary, held to docs/audit/fixtures.tsv
#      (Tools/audit-baseline.py). More unexplained stores fail the gate,
#      and so do fewer, until the baseline is committed with the fix.
#   7. A bounded fuzz run with HEAD's release binary (Tools/fuzz.swift):
#      $SWIFTDC_GATE_FUZZ_CONTAINER (120) mutants of libSample's load
#      commands and $SWIFTDC_GATE_FUZZ_METADATA (40) of its metadata
#      sections, fixed seeds, every entry point. A trap, an exit code
#      above 1 (above 2 for `audit`) or a run over 60 s fails the gate. It is
#      a regression check, about three minutes; the 100,000-mutant
#      campaign of docs/STABLE-1.0.md (Q10) is run by hand.
#   8. With --push: git push origin HEAD:dev.
#
# Release binaries are kept per commit under $SWIFTDC_BINARY_CACHE, so the
# next gate's baseline is usually already built. A missing baseline is
# built once in a temporary worktree.
# One not written for $SWIFTDC_BINARY_CACHE_DAYS days (default 7) is
# dropped at the start of a gate, origin/dev's and HEAD's excepted.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo"
push=0
case ${1:-} in --push) push=1 ;; "") ;; *) echo "usage: $0 [--push]" >&2; exit 2 ;; esac

bins=${SWIFTDC_BINARY_CACHE:-$HOME/Library/Caches/swiftdc-binaries}
lockdir=${SWIFTDC_GATE_LOCK:-$HOME/Library/Caches/swiftdc-gate.lock}
mkdir -p "$bins"
until mkdir "$lockdir" 2> /dev/null; do
  owner=$(cat "$lockdir/pid" 2> /dev/null || true)
  if [ -n "$owner" ] && ! kill -0 "$owner" 2> /dev/null; then rm -rf "$lockdir"; continue; fi
  echo "gate: waiting for pid ${owner:-?}" >&2
  sleep 10
done
echo $$ > "$lockdir/pid"
trap 'rm -rf "$lockdir"' EXIT

step() { echo "gate: [$((SECONDS))s] $*" >&2; }
fail() { echo "gate: FAILED: $*" >&2; exit 1; }

# 1. Shape of the change, then the gate's own tree at that commit.
git fetch -q origin dev
base=$(git rev-parse origin/dev)
head=$(git rev-parse HEAD)
git merge-base --is-ancestor "$base" "$head" || fail "HEAD does not fast-forward origin/dev; rebase onto it"
[ "$base" != "$head" ] || fail "nothing to integrate: HEAD is origin/dev"
# A release binary is about 50 MB and one is kept for every commit a gate
# has seen: 272 of them, 12 GB, by 2026-11-27. Only origin/dev's and HEAD's
# are read here, so the ones no gate has written for a week go; a baseline
# missing below is rebuilt.
find "${bins:?}" -mindepth 1 -maxdepth 1 -mtime +"${SWIFTDC_BINARY_CACHE_DAYS:-7}" \
  ! -name "$base" ! -name "$head" -exec rm -rf {} +
tree=${SWIFTDC_GATE_TREE:-$repo-gate}
if ! git -C "$tree" rev-parse --git-dir > /dev/null 2>&1; then
  step "creating the gate tree $tree (its first build is cold)"
  git worktree add -q --detach "$tree" "$head"
fi
git -C "$tree" checkout -q --detach --force "$head"
git -C "$tree" clean -fdq
cd "$tree"
out=${SWIFTDC_GATE_OUT:-$tree/.build/gate}/$(git rev-parse --short HEAD)
rm -rf "$out"; mkdir -p "$out"
step "$(git rev-list --count "$base..$head") commit(s) over origin/dev, in $tree; output in $out"

# 1b. Privacy. The guard's own tests, the lines this change adds and its
# commit messages, then the whole tree. The gate tree is a clean checkout,
# so the git-ignored terms list is read from the calling one; without it
# the app identifier rule does not run, and the guard's output says so.
step "privacy guard"
python3 -I Tools/tests/test_privacy_check.py > "$out/privacy-tests.txt" 2>&1 ||
  fail "the privacy guard's own tests fail ($out/privacy-tests.txt)"
terms=$repo/Tools/audit/private-terms.txt
require=${SWIFTDC_GATE_REQUIRE_TERMS:+--require-terms}
prc=0
python3 -I Tools/privacy-check.py --terms "$terms" $require --diff "$base" --messages \
  > "$out/privacy-diff.txt" 2>&1 || prc=$?
cat "$out/privacy-diff.txt" >&2
case $prc in
  0) ;;
  1) fail "the change adds private content ($out/privacy-diff.txt; python3 -I Tools/privacy-check.py --explain)" ;;
  *) fail "privacy guard exited $prc ($out/privacy-diff.txt)" ;;
esac
prc=0
python3 -I Tools/privacy-check.py --terms "$terms" $require > "$out/privacy-tree.txt" 2>&1 || prc=$?
tail -n 3 "$out/privacy-tree.txt" >&2
case $prc in
  0) ;;
  1) fail "private content in the tree ($out/privacy-tree.txt)" ;;
  *) fail "privacy guard exited $prc ($out/privacy-tree.txt)" ;;
esac

release() { # release <sha> <scratch-path> <source-dir>
  (cd "$3" && swift build -c release --scratch-path "$2" > "$out/release-$1.log" 2>&1) ||
    return 1
  mkdir -p "$bins/$1"
  cp "$2/release/swiftdc" "$bins/$1/swiftdc.tmp" && mv "$bins/$1/swiftdc.tmp" "$bins/$1/swiftdc"
}

# 2. Fixtures.
step "fixtures"
Tools/fixtures.sh 2> "$out/fixtures.log" || fail "fixtures (see $out/fixtures.log)"

# 3. Suite, with the head's release build beside it.
step "release build of HEAD (background) and debug build"
# Once the release binary exists, render and measure it into the cache
# while the suite still runs (instruction counts do not depend on load),
# so step 4 finds HEAD's renders and cost runs already done.
{
  release "$head" "$tree/.build-release" "$tree" || exit 1
  Tools/blast-radius.sh "$bins/$head/swiftdc" "$bins/$head/swiftdc" "$out/prime" --real --perf \
    > "$out/prime.log" 2>&1 || exit 2
} &
rel=$!
swift build --build-tests > "$out/build.log" 2>&1 || fail "debug build (see $out/build.log)"
step "full enforcing suite"
if ! SWIFTDC_REQUIRE_FIXTURES=1 swift test --skip-build > "$out/suite.log" 2>&1; then
  grep -E "✘|failed" "$out/suite.log" | head -20 >&2
  fail "suite (see $out/suite.log)"
fi
grep -E "Test run with" "$out/suite.log" >&2 || true
relrc=0
wait $rel || relrc=$?
case $relrc in
  0) ;;
  1) fail "release build (see $out/release-$head.log)" ;;
  *) fail "rendering and measuring HEAD (see $out/prime.log)" ;;
esac

# 4. Blast radius against origin/dev.
if [ ! -x "$bins/$base/swiftdc" ]; then
  step "building the baseline $base in a temporary worktree"
  wt=$(mktemp -d "${TMPDIR:-/tmp}/swiftdc-gate-base.XXXXXX")
  git worktree add -q --detach "$wt" "$base"
  release "$base" "$wt/.build-release" "$wt" || { git worktree remove --force "$wt"; fail "baseline build"; }
  git worktree remove --force "$wt"
fi
step "blast radius and cost budget"
# The only override is a `Perf-cost: <reason>` line in a commit under test,
# so an accepted cost is on the record.
reason=$(git log --format=%B "$base..$head" | sed -n 's/^Perf-cost:[[:space:]]*//p' | paste -sd ';' -)
brc=0
SWIFTDC_PERF_OVERRIDE=$reason Tools/blast-radius.sh "$bins/$base/swiftdc" "$bins/$head/swiftdc" "$out/blast" --real --perf \
  > "$out/blast.txt" 2>&1 || brc=$?
cat "$out/blast.txt" >&2
if grep -q '^+rc=13[0-9]' "$out/blast/"*.diff 2> /dev/null; then
  fail "a render that did not trap before traps now (grep rc=13 in $out/blast)"
fi
case $brc in
  0) ;;
  3) fail "over the cost budget ($out/blast/perf.txt); if the cost is intended, say why in a 'Perf-cost: <reason>' line of the commit" ;;
  4) fail "cost unknown: renders without counts ($out/blast/perf.txt)" ;;
  *) fail "blast radius exited $brc (see $out/blast.txt)" ;;
esac

# 5. The fixed receiver audit observes every identity, and fails when one
# is not observed.
step "fixed receiver audit and its injected failures"
if ! python3 Tools/receiver-audit.py --self-test "$bins/$head/swiftdc" > "$out/receiver-audit.txt" 2>&1; then
  cat "$out/receiver-audit.txt" >&2
  fail "receiver audit ($out/receiver-audit.txt)"
fi
python3 Tools/receiver-audit.py "$bins/$head/swiftdc" >> "$out/receiver-audit.txt" 2>&1 \
  || fail "receiver audit ($out/receiver-audit.txt)"
cat "$out/receiver-audit.txt" >&2

# 6. The fixtures' unexplained operations against the committed baseline.
step "audit baseline"
arc=0
python3 Tools/audit-baseline.py "$bins/$head/swiftdc" > "$out/audit-baseline.txt" 2>&1 || arc=$?
cat "$out/audit-baseline.txt" >&2
case $arc in
  0) ;;
  1) fail "the render hides or drops more stores with no reason ($out/audit-baseline.txt)" ;;
  4) fail "fewer unexplained stores than docs/audit/fixtures.tsv: commit the baseline from Tools/audit-baseline.py --update" ;;
  *) fail "audit baseline exited $arc ($out/audit-baseline.txt)" ;;
esac

# 7. Malformed input fails as an error, never a trap or a hang.
step "bounded fuzz run"
for mode in container metadata; do
  case $mode in
    container) mutants=${SWIFTDC_GATE_FUZZ_CONTAINER:-120} seed=7 ;;
    metadata) mutants=${SWIFTDC_GATE_FUZZ_METADATA:-40} seed=1234 ;;
  esac
  # No mutants is no evidence: refuse rather than pass an empty run.
  [ "$mutants" -gt 0 ] || fail "the gate's fuzz run needs at least one $mode mutant"
  if ! swift Tools/fuzz.swift $mode Fixtures/Sample/libSample.dylib "$mutants" $seed "$bins/$head/swiftdc" \
      > "$out/fuzz-$mode.txt" 2>&1; then
    cat "$out/fuzz-$mode.txt" >&2
    fail "fuzz run ($out/fuzz-$mode.txt)"
  fi
  cat "$out/fuzz-$mode.txt" >&2
done

# 8. Push.
if [ $push = 1 ]; then
  step "pushing $head to origin/dev"
  git push origin "$head:refs/heads/dev"
fi
step "passed"
