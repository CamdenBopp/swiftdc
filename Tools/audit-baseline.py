#!/usr/bin/env python3
"""Hold the fixtures' unexplained operations to a committed baseline.

    Tools/audit-baseline.py <swiftdc> [--update] [--jobs N]

Runs `swiftdc audit --json` on every Fixtures/Sample/*.dylib with the
given binary (a release build: the debug one takes several times longer)
and compares each image's findings, counted by reason, with
docs/audit/fixtures.tsv.

    exit 0   every image matches the baseline
    exit 1   an image has more findings of some reason than its baseline,
             a new image has findings, or an audit that used to run fails
    exit 4   an image has fewer: a fix. Rerun with --update and commit
             the file with the change that earned it.

--update rewrites the baseline from this run. A rise is never updated
away without a reason in the commit: each new finding is a store the
render hides or drops with no rule that makes that right.
"""
import concurrent.futures, glob, json, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASELINE = os.path.join(ROOT, "docs", "audit", "fixtures.tsv")


def audit(binary, path):
    run = subprocess.run([binary, "audit", path, "--json"], capture_output=True)
    if run.returncode != 0:
        return None
    counts = {}
    for finding in json.loads(run.stdout)["findings"]:
        key = finding["operation"] + " " + finding["reason"]
        counts[key] = counts.get(key, 0) + 1
    return counts


def read_baseline():
    rows = {}
    if not os.path.exists(BASELINE):
        return rows
    for line in open(BASELINE):
        if line.startswith("#") or not line.strip():
            continue
        image, reason, count = line.rstrip("\n").split("\t")
        rows.setdefault(image, {})
        if reason != "-":
            rows[image][reason] = int(count)
    return rows


def write_baseline(results):
    os.makedirs(os.path.dirname(BASELINE), exist_ok=True)
    with open(BASELINE, "w") as out:
        out.write("# image\treason\tcount. Written by Tools/audit-baseline.py --update; `-` is an image with none.\n")
        for image in sorted(results):
            counts = results[image]
            if not counts:
                out.write(f"{image}\t-\t0\n")
            for reason in sorted(counts):
                out.write(f"{image}\t{reason}\t{counts[reason]}\n")


def compare(baseline, results, failed):
    """(rises, falls): lines for findings above and below the baseline."""
    rises, falls = [], []
    for image in sorted(failed):
        if image in baseline:
            rises.append(f"{image}: the audit fails, and it ran for the baseline")
    for image in sorted(results):
        was, now = baseline.get(image), results[image]
        if was is None:
            if now:
                rises.append(f"{image}: new image with {sum(now.values())} findings")
            else:
                falls.append(f"{image}: new image, no findings")
            continue
        for reason in sorted(set(was) | set(now)):
            a, b = was.get(reason, 0), now.get(reason, 0)
            if b > a:
                rises.append(f"{image}: {reason} {a} -> {b}")
            elif b < a:
                falls.append(f"{image}: {reason} {a} -> {b}")
    for image in sorted(set(baseline) - set(results) - set(failed)):
        falls.append(f"{image}: no longer built")
    return rises, falls


def main(arguments):
    update = "--update" in arguments
    jobs = 4
    if "--jobs" in arguments:
        jobs = int(arguments[arguments.index("--jobs") + 1])
    positional = [a for i, a in enumerate(arguments)
                  if not a.startswith("--") and (i == 0 or arguments[i - 1] != "--jobs")]
    if len(positional) != 1:
        sys.exit(__doc__)
    binary = positional[0]
    images = sorted(glob.glob(os.path.join(ROOT, "Fixtures", "Sample", "*.dylib")))
    if not images:
        sys.exit("audit-baseline: no fixture dylib found; run Tools/fixtures.sh")
    results, failed = {}, []
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for path, counts in zip(images, pool.map(lambda p: audit(binary, p), images)):
            name = os.path.basename(path)
            if counts is None:
                failed.append(name)
            else:
                results[name] = counts
    total = sum(sum(c.values()) for c in results.values())
    print(f"audit-baseline: {len(results)} images audited, {len(failed)} failed, {total} findings")
    if update:
        write_baseline(results)
        print(f"audit-baseline: wrote {os.path.relpath(BASELINE, ROOT)}")
        return 0
    rises, falls = compare(read_baseline(), results, failed)
    for line in rises:
        print("  MORE  " + line)
    for line in falls:
        print("  fewer " + line)
    if rises:
        print("audit-baseline: findings rose; explain each in the commit, then --update")
        return 1
    if falls:
        print("audit-baseline: findings fell; rerun with --update and commit the baseline")
        return 4
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
