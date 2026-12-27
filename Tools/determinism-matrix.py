#!/usr/bin/env python3
"""The determinism matrix of docs/STABLE-1.0.md (Q9).

    Tools/determinism-matrix.py <release swiftdc> [--runs 5] [--jobs 4] [--out DIR] [input...]

For every fixture Mach-O (the git-ignored products under Fixtures/Sample,
as Tools/blast-radius.sh lists them, or the inputs named) and each of the
five outputs (listing, --cfg, --pseudo, --structured, --json) it runs
`swiftdc disasm` in <runs> separate processes and compares the bytes and
the exit code. For --pseudo and --structured one more process runs with
SWIFTDC_SERIAL=1 and must match the parallel output.

Separate processes are the point: Swift seeds its hasher per process, so
repeating a call in one process proves nothing (DeterminismTests.swift).

Prints one line per mismatch and a summary. Exits 0 when every cell
agrees, 1 when any differs, 2 on a usage error. With --out, the differing
outputs are kept there for a diff.
"""
import argparse, hashlib, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

VIEWS = [("listing", []), ("cfg", ["--cfg"]), ("pseudo", ["--pseudo"]),
         ("structured", ["--structured"]), ("json", ["--json"])]
SERIAL_VIEWS = {"pseudo", "structured"}


def fixtures(repo):
    listed = subprocess.run(
        ["git", "-C", repo, "ls-files", "-z", "--others", "--ignored", "--exclude-standard", "--", "Fixtures/Sample"],
        capture_output=True, check=True).stdout.split(b"\0")
    found = []
    for name in listed:
        path = os.path.join(repo, name.decode())
        if not name or ".dSYM/" in path or not os.path.isfile(path):
            continue
        with open(path, "rb") as handle:
            if handle.read(4).hex() in ("cffaedfe", "cafebabe"):
                found.append(path)
    return sorted(found)


def run(binary, path, flags, serial):
    env = dict(os.environ)
    env.pop("SWIFTDC_SERIAL", None)
    if serial:
        env["SWIFTDC_SERIAL"] = "1"
    done = subprocess.run([binary, "disasm", path] + flags, capture_output=True, env=env)
    return done.returncode, done.stdout


def cell(args, path, view, flags):
    results = [run(args.binary, path, flags, False) for _ in range(args.runs)]
    labels = ["run %d" % (index + 1) for index in range(args.runs)]
    if view in SERIAL_VIEWS:
        results.append(run(args.binary, path, flags, True))
        labels.append("serial")
    keys = [(code, hashlib.sha256(out).hexdigest()) for code, out in results]
    if len(set(keys)) == 1:
        return None
    if args.out:
        for label, (_, out) in zip(labels, results):
            name = "%s.%s.%s" % (os.path.basename(path), view, label.replace(" ", ""))
            with open(os.path.join(args.out, name), "wb") as handle:
                handle.write(out)
    differing = [label for label, key in zip(labels, keys) if key != keys[0]]
    return "%s %s: %s differ from run 1 (exit codes %s)" % (
        os.path.basename(path), view, ", ".join(differing), sorted({code for code, _ in keys}))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("binary")
    parser.add_argument("inputs", nargs="*")
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--out")
    args = parser.parse_args()
    if not os.access(args.binary, os.X_OK) or args.runs < 2:
        print("usage: a runnable swiftdc and at least two runs", file=sys.stderr)
        return 2
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    inputs = args.inputs or fixtures(repo)
    if not inputs:
        # An empty list is not a pass: nothing was compared.
        print("no inputs: build the fixtures first (Tools/fixtures.sh)", file=sys.stderr)
        return 2
    if args.out:
        os.makedirs(args.out, exist_ok=True)
    cells = [(path, view, flags) for path in inputs for view, flags in VIEWS]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        mismatches = [line for line in pool.map(lambda c: cell(args, *c), cells) if line]
    for line in mismatches:
        print(line)
    processes = sum(args.runs + (1 if view in SERIAL_VIEWS else 0) for _, view, _ in cells)
    print("%d inputs, %d cells, %d processes: %d cells differ" % (len(inputs), len(cells), processes, len(mismatches)))
    return 1 if mismatches else 0


if __name__ == "__main__":
    sys.exit(main())
