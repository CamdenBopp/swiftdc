#!/usr/bin/env python3
"""Measure swiftdc's readiness from oracles instead of judgment.

Usage:
  Tools/readiness/measure.py <swiftdc> [--corpus DIR] [--scores DIR]
                             [--limit N] [--jobs N] [--out DIR]

Every number this prints comes from comparing swiftdc's output with an
independent source on a fixed corpus, by a command anyone can re-run:

  load        every image in the corpus loads and yields functions
              (oracle: the linker's LC_FUNCTION_STARTS says there are some)
  robustness  truncated and corrupted copies end in a clean error, not a
              signal or a hang (oracle: the process exit status)
  boundaries  function starts against LC_FUNCTION_STARTS plus the __text
              symbols (xcrun dyld_info, nm)
  symbols     each symbolized Swift function's name against Apple's
              demangler (xcrun swift-demangle --no-sugar: swiftdc spells
              `Swift.Optional<A>`, not `A?`)
  stripped    names recovered after `strip -x -T` (local and Swift symbols
              removed) against the names of the unstripped build
  xrefs       direct call edges (caller function, callee) against
              llvm-objdump's `bl` targets
  emulator    raw x0 facts against native execution
              (`swiftdc score --width-flags`)
  graded:A    the committed per-function rubric table for area A
              (Tools/ghidra-compare/scores/<date>/A.md, swiftdc body
              column); a reader's grade against source and disassembly,
              reported as graded, not as an oracle

Each metric counts outcomes: correct, partial, wrong (swiftdc claimed
something the oracle refutes) and declined (it claimed nothing). Its score
is (correct + partial_credit * partial) / total, with a Wilson 95%
interval. A capability's score is the mean of its metrics' scores; a
capability with no metric that ran is unmeasured and is left out of the
overall, which says how many capabilities it covers. The mapping and the
group weights are in capabilities.json beside this script.

The corpus figures describe these fixtures, not accuracy on arbitrary
apps. Write the output directory into docs/ only with the commit it was
measured at.
"""
import argparse, collections, json, math, os, random, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ORDER = ["correct", "partial", "wrong", "declined"]
PARTIAL_CREDIT = 0.5
EXAMPLES = 8
TIMEOUT = 300


def run(args, timeout=TIMEOUT, stdin=None):
    """(exit status, stdout, stderr); a timeout is status None."""
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout, input=stdin, errors="replace")
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired:
        return None, "", "timeout"


class Tally:
    def __init__(self, name, kind):
        self.name, self.kind = name, kind
        self.counts = dict.fromkeys(ORDER, 0)
        self.examples = {k: [] for k in ORDER}

    def add(self, outcome, example=None, n=1):
        self.counts[outcome] += n
        if example is not None and len(self.examples[outcome]) < EXAMPLES:
            self.examples[outcome].append(example)

    @property
    def total(self):
        return sum(self.counts.values())

    def score(self):
        n = self.total
        if n == 0:
            return None
        return (self.counts["correct"] + PARTIAL_CREDIT * self.counts["partial"]) / n

    def interval(self):
        """Wilson 95% interval on the credited proportion."""
        n, p = self.total, self.score()
        if p is None:
            return None
        z = 1.96
        centre = (p + z * z / (2 * n)) / (1 + z * z / n)
        half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
        return max(0.0, centre - half), min(1.0, centre + half)

    def json(self):
        return {"metric": self.name, "kind": self.kind, "total": self.total, **self.counts,
                "score": self.score(), "interval": self.interval(),
                "examples": {k: v for k, v in self.examples.items() if v and k != "correct"}}


# ---------------------------------------------------------------- oracles

def function_starts(path):
    """LC_FUNCTION_STARTS, defined __text symbols, and ObjC method IMPs
    from `otool -ov` (an image can carry neither of the first two)."""
    starts = set()
    rc, out, _ = run(["xcrun", "dyld_info", "-function_starts", str(path)])
    if rc == 0:
        for line in out.splitlines():
            m = re.match(r"\s+0x([0-9A-Fa-f]+)", line)
            if m:
                starts.add(int(m.group(1), 16))
    rc, out, _ = run(["nm", "-m", "-n", "-U", str(path)])
    if rc == 0:
        for line in out.splitlines():
            m = re.match(r"([0-9a-f]+) \(__TEXT,__text\) ", line)
            if m:
                starts.add(int(m.group(1), 16))
    rc, out, _ = run(["otool", "-ov", str(path)])
    if rc == 0:
        for line in out.splitlines():
            m = re.match(r"\s+imp\s+0x[0-9a-f]+ \(0x([0-9a-f]+)\)", line)
            if m:
                starts.add(int(m.group(1), 16))
    return starts


def has_starts_table(path):
    rc, out, _ = run(["xcrun", "dyld_info", "-function_starts", str(path)])
    return rc == 0 and re.search(r"^\s+0x[0-9A-Fa-f]+", out, re.M) is not None


def objdump_calls(path):
    """(calls, text): (call address, target, target symbol) for every
    direct `bl` in __text, and the (first, last) address of __text."""
    rc, out, _ = run(["xcrun", "llvm-objdump", "-d", "--no-show-raw-insn", "--no-leading-headers", str(path)])
    calls = []
    if rc != 0:
        return None
    section, first, last = None, None, None
    for line in out.splitlines():
        if line.startswith("Disassembly of section "):
            section = line.split()[-1].rstrip(":")
            continue
        if section != "__TEXT,__text":
            continue
        m = re.match(r"\s*([0-9a-f]+):", line)
        if m:
            a = int(m.group(1), 16)
            first = a if first is None else min(first, a)
            last = a if last is None else max(last, a)
        m = re.match(r"\s*([0-9a-f]+):\s+bl\s+0x([0-9a-f]+)(?: <([^>+]+)>)?", line)
        if m:
            calls.append((int(m.group(1), 16), int(m.group(2), 16), m.group(3)))
    return calls, (first, last)


def demangle(symbols):
    if not symbols:
        return {}
    # From a file: a pipe in both directions deadlocked once the
    # demangler's output filled its pipe before it had read all input.
    with tempfile.NamedTemporaryFile("w", suffix=".txt") as names:
        names.write("\n".join(symbols) + "\n")
        names.flush()
        with open(names.name) as source:
            try:
                p = subprocess.run(["xcrun", "swift-demangle", "--compact", "--no-sugar"], stdin=source,
                                   capture_output=True, text=True, timeout=TIMEOUT, errors="replace")
                rc, out = p.returncode, p.stdout
            except subprocess.TimeoutExpired:
                rc, out = None, ""
    lines = out.split("\n") if rc == 0 else []
    return {s: d for s, d in zip(symbols, lines)}


def swiftdc_functions(swiftdc, path):
    """(status, [function]) from `disasm --json`."""
    rc, out, err = run([swiftdc, "disasm", str(path), "--json"])
    if rc != 0:
        return rc, None
    try:
        document = json.loads(out)
        # `swiftdc-disasm/1`: an object holding the functions. A bare array
        # is the output of a build before 2026-12-27.
        if isinstance(document, dict):
            if not str(document.get("schema", "")).startswith("swiftdc-disasm/"):
                return rc, None
            return rc, document["functions"]
        return rc, document
    except json.JSONDecodeError:
        return rc, None


def folded_names(path):
    """The demangled names of every __text address that carries more than
    one symbol: identical bodies the linker or the compiler folded. Each
    name is true of the address, so the stripped metric accepts any.

    A fixture that is itself partly stripped (`libX.stripped.dylib`) has
    lost the local names of a folded address, and swiftdc can still name
    one from a witness table. Its unstripped sibling (`libX.dylib`), the
    same code at the same addresses, supplies them."""
    by_address = collections.defaultdict(set)
    path = Path(path)
    sibling = path.with_name(path.name.replace(".stripped", ""))
    for image in {path, sibling}:
        if not image.exists():
            continue
        rc, out, _ = run(["nm", "-m", "-n", "-U", str(image)])
        if rc == 0:
            for line in out.splitlines():
                m = re.match(r"([0-9a-f]+) \(__TEXT,__text\) .* (\S+)$", line)
                if m:
                    by_address[int(m.group(1), 16)].add(m.group(2))
    shared = {a: s for a, s in by_address.items() if len(s) > 1}
    names = demangle(sorted({s for group in shared.values() for s in group}))
    return {a: {names.get(s, s) for s in group} for a, group in shared.items()}


def hx(value):
    return "none" if value is None else f"{value:#x}"


def address(value):
    return int(value, 16) if isinstance(value, str) else int(value)


# ---------------------------------------------------------------- metrics

KIND_LABEL = re.compile(r"^(?:static )?(?P<owner>.+?)(?:: [^.]+)?\.(?:method|getter|setter|modify|read|init|override)$")


def is_swift_symbol(symbol):
    """A Swift-mangled symbol or a Swift runtime helper: what the stripped
    metric is about. A hand-written label (`genuine` in mangledhelper.s)
    names nothing metadata could know."""
    bare = symbol.lstrip("_")
    return bare.startswith("$s") or bare.startswith("swift_")


def stripped_outcome(got, want):
    """Grade a name recovered after stripping against the true symbol's.

    correct: the same name, or a second true name for the same address (a
    witness-table role `protocol witness for R in conformance T : P` on a
    function whose symbol is T's own implementation). partial: true but
    incomplete, naming the owner and declining the rest (`T.getter`,
    `resume #1 of sub_…`, `(unknown context at …)`, a helper without its
    numeric suffix). wrong: anything else, including an allocating
    initializer named `T.init`, which is a different function.
    """
    g, w = got.lstrip("_"), want.lstrip("_")
    if g == w:
        return "correct"
    m = re.search(r" in conformance (\S+) : ", got)
    if got.startswith("protocol witness for ") and m and m.group(1) + "." in want:
        return "correct"
    if got.endswith(".init") and "__allocating_init" in want:
        return "wrong"
    if want.startswith("vtable thunk for ") and "dispatching to " + got in want:
        return "partial"  # named for the method the thunk dispatches to
    if got.startswith("resume #") or "(unknown context at " in got or w.startswith(g):
        return "partial"
    m = KIND_LABEL.match(got)
    if m and m.group("owner").rsplit(".", 1)[-1] + "." in want:
        return "partial"
    # A witness named by its conformance and requirement kind:
    # `Box: Fetcher.method` for `protocol witness for … in conformance
    # M.Box : M.Fetcher`.
    m = re.match(r"^(?:static )?(?P<type>[^:]+): (?P<proto>[^.]+)\.(?:method|getter|setter|modify|read|init)$", got)
    if m and re.search(r"conformance .*\b" + re.escape(m.group("type")) + r"\b.* : \S*\b"
                       + re.escape(m.group("proto")) + r"\b", want):
        return "partial"
    return "wrong"


def measure_image(swiftdc, path, scratch):
    """Per-image outcomes for load, boundaries, symbols, stripped, xrefs."""
    out = {k: Tally(k, "oracle") for k in ("load", "boundaries", "symbols", "stripped", "xrefs")}
    oracle_starts = function_starts(path)
    rc, functions = swiftdc_functions(swiftdc, path)
    name = path.name
    if functions is None:
        outcome = "wrong" if rc is None or rc < 0 else "declined"
        out["load"].add(outcome, f"{name}: status {rc}")
        return out
    if oracle_starts and not functions:
        out["load"].add("wrong", f"{name}: no functions, the linker lists {len(oracle_starts)}")
        return out
    out["load"].add("correct")

    found = {address(f["address"]): f for f in functions}
    complete = has_starts_table(path)
    disassembly = objdump_calls(path)
    calls = disassembly[0] if disassembly else None
    if calls:
        # A direct call's target inside __text proves a function begins
        # there, even in an image with no starts table and few symbols.
        # Without a starts table nothing proves where an uncalled function
        # begins, so there an extra start is not checked.
        first, last = disassembly[1]
        oracle_starts = oracle_starts | {t for _, t, _ in calls if first <= t <= last}
    for start in sorted(oracle_starts | set(found)):
        if start not in oracle_starts and not complete:
            continue
        if start in oracle_starts and start in found:
            out["boundaries"].add("correct")
        elif start in oracle_starts:
            out["boundaries"].add("declined", f"{name}: missed 0x{start:x}")
        else:
            out["boundaries"].add("wrong", f"{name}: extra start 0x{start:x} ({found[start]['name'][:80]})")

    symbolized = [f for f in functions if f.get("source") == "symbol" and f.get("symbol", "").lstrip("_").startswith("$s")]
    names = demangle(sorted({f["symbol"] for f in symbolized}))
    for f in symbolized:
        apple = names.get(f["symbol"])
        if apple is None or apple == f["symbol"]:
            continue  # Apple's demangler cannot read it: no oracle
        if f["name"] == apple:
            out["symbols"].add("correct")
        elif apple.startswith("@objc ") and f["name"][:2] in ("-[", "+["):
            out["symbols"].add("correct")  # the @objc thunk named by its selector: a second true name
        else:
            out["symbols"].add("wrong", f"{name}: {f['name'][:100]}  ≠  {apple[:100]}")

    stripped = scratch / name
    shutil.copyfile(path, stripped)
    if run(["xcrun", "strip", "-x", "-T", str(stripped)])[0] == 0:
        src, after = swiftdc_functions(swiftdc, stripped)
        if after is not None:
            kept = {address(f["address"]): f for f in after}
            folded = None
            for start, f in found.items():
                if f.get("source") != "symbol" or not is_swift_symbol(f.get("symbol", "")):
                    continue
                g = kept.get(start)
                if g is not None and g.get("source") == "symbol":
                    continue  # the symbol survived stripping: nothing to identify
                if g is None or g["name"].startswith("sub_"):
                    out["stripped"].add("declined")
                else:
                    outcome = stripped_outcome(g["name"], f["name"])
                    if outcome == "wrong":
                        if folded is None:
                            folded = folded_names(path)
                        if g["name"] in folded.get(start, ()):
                            outcome = "correct"  # the other true name of a folded address
                    out["stripped"].add(outcome, None if outcome == "correct"
                                        else f"{name}: {g['name'][:90]}  for  {f['name'][:90]}")
        else:
            out["stripped"].add("wrong", f"{name}: stripped copy failed, status {src}")
    stripped.unlink(missing_ok=True)

    if calls is not None and oracle_starts:
        starts = sorted(oracle_starts)
        import bisect
        def owner(a):
            i = bisect.bisect_right(starts, a) - 1
            return starts[i] if i >= 0 else None
        truth_by_site = {a: (owner(a), t) for a, t, _ in calls}
        symbol_at = {a: sym for a, _, sym in calls}
        claimed_by_site, inlined = {}, {}
        for f in functions:
            fa = address(f["address"])
            for insn in f.get("instructions", []):
                site = address(insn["address"])
                # swiftdc splices an outlined helper's body in place of its
                # `bl` and keeps the edge as `inlined bl <helper>`.
                m = re.search(r"inlined bl (\S+)", insn.get("annotation", ""))
                if m:
                    inlined[site] = (fa, m.group(1))
                elif insn.get("controlFlow") == "call" and insn.get("branchTarget") is not None \
                        and insn.get("text", "").startswith("bl\t"):  # `blr` is indirect: objdump has no target
                    claimed_by_site[site] = (fa, address(insn["branchTarget"]))
        for site, (fa, helper) in inlined.items():
            by_address = re.fullmatch(r"sub_([0-9a-f]+)", helper)
            if site in truth_by_site and (
                    int(by_address.group(1), 16) == truth_by_site[site][1] if by_address
                    else (symbol_at.get(site) or "").lstrip("_") == helper.lstrip("_")):
                claimed_by_site[site] = (fa, truth_by_site[site][1])
            elif site in truth_by_site:
                claimed_by_site[site] = (fa, -1)  # names a different helper than the binary calls
        for site, edge in truth_by_site.items():
            got = claimed_by_site.get(site)
            if got is None:
                out["xrefs"].add("declined", f"{name}: no edge at 0x{site:x}")
            elif got == edge:
                out["xrefs"].add("correct")
            elif got[1] == edge[1] and edge[0] not in found:
                # The target is right; the true owner is a start swiftdc
                # missed (counted as a declined boundary), so it was merged.
                out["xrefs"].add("partial", f"{name}: 0x{site:x} owner {hx(got[0])}, true owner {hx(edge[0])} not found")
            else:
                out["xrefs"].add("wrong", f"{name}: 0x{site:x} claims {hx(got[0])}→{hx(got[1])}, objdump {hx(edge[0])}→{hx(edge[1])}")
        for site in claimed_by_site.keys() - truth_by_site.keys():
            out["xrefs"].add("wrong", f"{name}: call at 0x{site:x} objdump does not list")
    return out


def mutants(path, scratch, seed):
    """Three corrupted copies: truncated, header zeroed, bytes flipped."""
    data = path.read_bytes()
    rnd = random.Random(seed)
    made = []
    for kind in ("truncated", "load-commands-zeroed", "bytes-flipped"):
        blob = bytearray(data)
        if kind == "truncated":
            blob = blob[: max(64, len(blob) * 3 // 5)]
        elif kind == "load-commands-zeroed":
            blob[32:min(len(blob), 32 + 256)] = bytes(min(len(blob), 32 + 256) - 32)
        else:
            for _ in range(64):
                i = rnd.randrange(len(blob))
                blob[i] ^= 1 << rnd.randrange(8)
        target = scratch / f"{path.stem}.{kind}{path.suffix}"
        target.write_bytes(bytes(blob))
        made.append(target)
    return made


def measure_robustness(swiftdc, images, scratch, sample, jobs):
    tally = Tally("robustness", "oracle")
    chosen = sorted(images)[:: max(1, len(images) // sample)][:sample]
    work = []
    for i, image in enumerate(chosen):
        for mutant in mutants(image, scratch, seed=i):
            for command in (["disasm", "--structured"], ["dump"], ["interface"], ["objc"], ["xrefs"]):
                work.append((mutant, command))

    def one(item):
        mutant, command = item
        rc, _, err = run([swiftdc, command[0], str(mutant), *command[1:]], timeout=120)
        return item, rc, err

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for (mutant, command), rc, err in pool.map(one, work):
            label = f"{mutant.name} {command[0]}"
            if rc is None:
                tally.add("wrong", f"{label}: hang")
            elif rc < 0 or rc >= 128:
                tally.add("wrong", f"{label}: signal {rc}")
            else:
                tally.add("correct")
    for f in scratch.glob("*.truncated*"):
        f.unlink()
    for f in scratch.glob("*.load-commands-zeroed*"):
        f.unlink()
    for f in scratch.glob("*.bytes-flipped*"):
        f.unlink()
    return tally


def measure_emulator(swiftdc, corpus, scratch):
    tally = Tally("emulator", "oracle")
    fixture = corpus / "libWidthFlagProbes.dylib"
    if not fixture.exists():
        return tally
    report = scratch / "width-score.json"
    rc, _, err = run([swiftdc, "score", str(fixture), "--width-flags", "--output", str(report)])
    if not report.exists():
        tally.add("wrong", f"score failed: status {rc} {err[:200]}")
        return tally
    counts = json.loads(report.read_text())["counts"]
    tally.add("correct", n=counts.get("verified", 0))
    tally.add("wrong", n=counts.get("refuted", 0))
    tally.add("declined", n=counts.get("not-evaluated", 0) + counts.get("missing", 0))
    return tally


def measure_graded(scores_dir):
    """The swiftdc body column of each committed area table."""
    sys.path.insert(0, str(ROOT / "Tools" / "ghidra-compare"))
    import tally as ghidra_tally
    out, total = {}, Tally("graded:all", "graded")
    for table in sorted(scores_dir.glob("*.md")):
        if table.stem.isupper():
            continue  # RUBRIC, SUMMARY
        rows, counts = ghidra_tally.tally(table)
        if rows == 0:
            continue
        body = counts[3]
        t = Tally(f"graded:{table.stem}", "graded")
        for outcome in ORDER:
            t.add(outcome, n=body[outcome])
            total.add(outcome, n=body[outcome])
        out[t.name] = t
    out[total.name] = total
    return out


# ---------------------------------------------------------------- report

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("swiftdc")
    ap.add_argument("--corpus", default=str(ROOT / "Fixtures" / "Sample"))
    ap.add_argument("--scores", default=None, help="score tables (default: the newest Tools/ghidra-compare/scores/<date>)")
    ap.add_argument("--limit", type=int, default=0, help="measure only the first N images")
    ap.add_argument("--max-mb", type=float, default=8.0, help="skip images larger than this")
    ap.add_argument("--robustness-sample", type=int, default=20)
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 2) // 2))
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    swiftdc = str(Path(args.swiftdc).resolve())
    corpus = Path(args.corpus)
    images = sorted(p for p in corpus.glob("*.dylib") if p.stat().st_size <= args.max_mb * 1e6)
    if args.limit:
        images = images[: args.limit]
    scores_dir = Path(args.scores) if args.scores else sorted((ROOT / "Tools" / "ghidra-compare" / "scores").glob("20*"))[-1]
    manifest = json.loads((HERE / "capabilities.json").read_text())

    scratch = Path(tempfile.mkdtemp(prefix="swiftdc-readiness-"))
    try:
        metrics = {k: Tally(k, "oracle") for k in ("load", "boundaries", "symbols", "stripped", "xrefs")}
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            for i, result in enumerate(pool.map(lambda p: measure_image(swiftdc, p, scratch), images)):
                for key, t in result.items():
                    for outcome in ORDER:
                        metrics[key].counts[outcome] += t.counts[outcome]
                        for ex in t.examples[outcome]:
                            if len(metrics[key].examples[outcome]) < 8:
                                metrics[key].examples[outcome].append(ex)
                print(f"{i + 1}/{len(images)} images", file=sys.stderr, flush=True) if (i + 1) % 50 == 0 else None
        print(file=sys.stderr)
        metrics["robustness"] = measure_robustness(swiftdc, images, scratch, args.robustness_sample, args.jobs)
        metrics["emulator"] = measure_emulator(swiftdc, corpus, scratch)
        metrics.update(measure_graded(scores_dir))
    finally:
        shutil.rmtree(scratch, ignore_errors=True)

    capabilities = []
    for cap in manifest["capabilities"]:
        ran = [metrics[m] for m in cap["metrics"] if m in metrics and metrics[m].total > 0]
        if not ran:
            capabilities.append({**cap, "score": None, "interval": None, "measuredBy": []})
            continue
        score = sum(t.score() for t in ran) / len(ran)
        low = sum(t.interval()[0] for t in ran) / len(ran)
        high = sum(t.interval()[1] for t in ran) / len(ran)
        wrong = sum(t.counts["wrong"] for t in ran)
        capabilities.append({**cap, "score": score, "interval": [low, high], "wrong": wrong,
                             "measuredBy": [f"{t.name} ({t.kind}, n={t.total})" for t in ran]})

    groups = {}
    for group, weight in manifest["groups"].items():
        members = [c for c in capabilities if c["group"] == group]
        measured = [c for c in members if c["score"] is not None]
        groups[group] = {"weight": weight, "measured": len(measured), "of": len(members),
                         "score": sum(c["score"] for c in measured) / len(measured) if measured else None}
    scored = {g: v for g, v in groups.items() if v["score"] is not None}
    weight = sum(v["weight"] for v in scored.values())
    overall = sum(v["weight"] * v["score"] for v in scored.values()) / weight if weight else None

    rc, version, _ = run([swiftdc, "--version"])
    revision = run(["git", "-C", str(ROOT), "rev-parse", "HEAD"])[1].strip()
    report = {"schema": "swiftdc-readiness-report/1", "swiftdc": version.strip(), "revision": revision,
              "corpus": str(corpus), "images": len(images), "scores": str(scores_dir),
              "partialCredit": PARTIAL_CREDIT,
              "metrics": {k: t.json() for k, t in sorted(metrics.items())},
              "capabilities": capabilities, "groups": groups, "overall": overall,
              "measuredCapabilities": sum(1 for c in capabilities if c["score"] is not None),
              "capabilityCount": len(capabilities)}

    def pct(x):
        return "   —  " if x is None else f"{100 * x:5.1f}%"

    lines = [f"swiftdc readiness, measured ({revision[:8]}, {len(images)} images)", "",
             f"{'metric':22} {'kind':7} {'n':>7} {'correct':>8} {'partial':>8} {'wrong':>7} {'declined':>9} {'score':>7}  95% interval"]
    for k, t in sorted(metrics.items()):
        iv = t.interval()
        lines.append(f"{k:22} {t.kind:7} {t.total:7} {t.counts['correct']:8} {t.counts['partial']:8} {t.counts['wrong']:7} "
                     f"{t.counts['declined']:9} {pct(t.score())}  " + (f"{pct(iv[0])}–{pct(iv[1]).strip()}" if iv else ""))
    lines += ["", f"{'capability':44} {'score':>7}  {'interval':15} measured by"]
    for c in capabilities:
        iv = c["interval"]
        lines.append(f"{c['name']:44} {pct(c['score'])}  " + (f"{pct(iv[0])}–{pct(iv[1]).strip():8}" if iv else f"{'unmeasured':15}")
                     + "  " + ", ".join(c["measuredBy"]))
    lines += [""]
    for g, v in groups.items():
        lines.append(f"{g:44} {pct(v['score'])}  weight {v['weight']:.2f}, {v['measured']} of {v['of']} capabilities measured")
    lines.append(f"{'Overall (measured capabilities only)':44} {pct(overall)}  "
                 f"{report['measuredCapabilities']} of {report['capabilityCount']} capabilities")
    text = "\n".join(lines)
    print(text)
    if args.out:
        out = Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "readiness.json").write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n")
        (out / "readiness.txt").write_text(text + "\n")


if __name__ == "__main__":
    main()
