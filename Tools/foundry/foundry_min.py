#!/usr/bin/env python3
"""foundry_min.py <case-dir> --predicate '<command>'

Shrink a case's source while a predicate stays true. The case is copied into
a work directory; each candidate source is recompiled there with the case's
recorded command, then the predicate runs (exit 0 = still interesting).
Three passes of delta debugging: whole top-level units (functions, methods,
declarations), then statements and blocks inside bodies, then single lines.

The predicate runs with the work copy as its working directory and these
variables set: FOUNDRY_CASE (the work copy, a case directory), FOUNDRY_WORK.
Nothing is written outside the work directory by this tool: the original
case is only read, and a recorded command whose output would land outside
the work copy is refused.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

import foundry_common as fc

OUTPUT_OPTIONS = re.compile(r"^(-o|-MF|-emit-[a-z-]+-path|-index-store-path|-module-cache-path|-working-directory)$")


def code_of(line):
    """The line without string literals and // comments, for brace counting."""
    line = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
    line = re.sub(r"'(?:\\.|[^'\\])'", "''", line)
    return line.split("//")[0]


def depths(lines):
    """Brace depth before each line."""
    out, depth = [], 0
    for line in lines:
        out.append(depth)
        code = code_of(line)
        depth += code.count("{") - code.count("}")
    return out


def top_level_units(lines):
    """Runs of lines that form one top-level thing; a comment block directly
    above joins the unit below it."""
    before = depths(lines)
    units, current, pending_comment = [], [], []
    depth_after = before[1:] + [before[-1] + code_of(lines[-1]).count("{") - code_of(lines[-1]).count("}")] if lines else []
    for i, line in enumerate(lines):
        stripped = line.strip()
        if not current and before[i] == 0:
            if not stripped:
                if pending_comment:
                    units.append(pending_comment)
                    pending_comment = []
                continue
            if stripped.startswith("//"):
                pending_comment.append(i)
                continue
            current = pending_comment + [i]
            pending_comment = []
        else:
            current.append(i)
        code = code_of(line).strip()
        if depth_after[i] == 0 and (code.endswith(("}", ";")) or code.startswith(("@", "#", "import ")) or not code.endswith(("(", ",", "\\"))):
            units.append(current)
            current = []
    if current:
        units.append(current)
    if pending_comment:
        units.append(pending_comment)
    return units


def statement_units(lines):
    """Inside bodies: a balanced single line, or a block from the line that
    opens it to the line that closes it."""
    before = depths(lines)
    units, i = [], 0
    while i < len(lines):
        code = code_of(lines[i])
        delta = code.count("{") - code.count("}")
        if before[i] >= 1 and lines[i].strip():
            if delta == 0 and "{" not in code:
                units.append([i])
            elif delta > 0:
                j, depth = i, before[i] + delta
                while depth > before[i] and j + 1 < len(lines):
                    j += 1
                    c = code_of(lines[j])
                    depth += c.count("{") - c.count("}")
                if code_of(lines[j]).strip() == "}":
                    units.append(list(range(i, j + 1)))
        i += 1
    return units


def line_units(lines):
    return [[i] for i, line in enumerate(lines) if line.strip()]


class Minimiser:
    def __init__(self, work, case, source, commands, predicate, max_tests, log):
        self.work, self.case, self.source = work, case, source
        self.commands, self.predicate = commands, predicate
        self.max_tests, self.tests, self.log = max_tests, 0, log
        self.seen = {}

    def interesting(self, lines):
        text = "\n".join(lines) + "\n"
        key = hashlib.sha256(text.encode()).hexdigest()
        if key in self.seen:
            return self.seen[key]
        if self.tests >= self.max_tests:
            return False
        self.tests += 1
        with open(os.path.join(self.case, self.source), "w") as f:
            f.write(text)
        env = dict(os.environ, FOUNDRY_CASE=self.case, FOUNDRY_WORK=self.work, TMPDIR=os.path.join(self.work, "tmp"))
        ok = True
        for command in self.commands:
            try:
                p = subprocess.run(["nice", "-n", "15"] + command, cwd=self.case, env=env,
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
                ok = p.returncode == 0
            except (subprocess.TimeoutExpired, OSError):
                ok = False
            if not ok:
                break
        result = False
        if ok:
            try:
                result = subprocess.run(["/bin/sh", "-c", self.predicate], cwd=self.case, env=env,
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300).returncode == 0
            except subprocess.TimeoutExpired:
                result = False
        self.log.write("test %d: %d lines, compile %s, predicate %s\n" % (self.tests, len(lines), "ok" if ok else "FAILED", result))
        self.log.flush()
        self.seen[key] = result
        return result

    def ddmin(self, lines, make_units):
        """Remove units while the predicate holds. Returns the smaller lines."""
        n = 2
        while True:
            units = make_units(lines)
            if not units:
                return lines
            n = min(n, len(units))
            size = max(1, len(units) // n)
            chunks = [units[i:i + size] for i in range(0, len(units), size)]
            reduced = False
            for chunk in chunks:
                drop = {i for unit in chunk for i in unit}
                candidate = [l for i, l in enumerate(lines) if i not in drop]
                if len(candidate) < len(lines) and self.interesting(candidate):
                    lines, reduced = candidate, True
                    n = max(n - 1, 2)
                    break
            if reduced:
                continue
            if size == 1 or self.tests >= self.max_tests:
                return lines
            n = min(len(units), n * 2)


def safe_command(command, original, case, work):
    """The recorded command with the original case's absolute path pointed at
    the work copy; refused if an output option resolves outside the work
    directory."""
    out = [arg.replace(original, case) if original in arg else arg for arg in command]
    for index, arg in enumerate(out[:-1]):
        if OUTPUT_OPTIONS.match(arg):
            target = os.path.realpath(os.path.join(case, out[index + 1]))
            if not (target + os.sep).startswith(os.path.realpath(work) + os.sep):
                sys.exit("refusing: %s %s writes outside the work directory" % (arg, out[index + 1]))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("case")
    ap.add_argument("--predicate", required=True, help="shell command; exit 0 means still interesting")
    ap.add_argument("--variant", action="append", help="recompile only these variants (default: all)")
    ap.add_argument("--source", help="minimise only this source (default: every entry of `sources`)")
    ap.add_argument("--work", help="work directory (default: <check>/minwork/<case-id>); it is emptied first")
    ap.add_argument("--max-tests", type=int, default=400)
    args = ap.parse_args()
    original = os.path.realpath(args.case)
    with open(os.path.join(original, "case.json")) as f:
        manifest = json.load(f)
    work = os.path.realpath(args.work or os.path.join(fc.HERE, "minwork", fc.case_id(manifest, original)))
    if (original + os.sep).startswith(work + os.sep) or (work + os.sep).startswith(original + os.sep):
        sys.exit("the work directory and the case must not contain each other")
    if os.path.exists(work):
        if not os.path.exists(os.path.join(work, ".foundry-min")):
            sys.exit("refusing to empty %s: it was not made by foundry_min" % work)
        shutil.rmtree(work)
    case = os.path.join(work, "case")
    os.makedirs(os.path.join(work, "tmp"))
    open(os.path.join(work, ".foundry-min"), "w").close()
    os.makedirs(case)
    shutil.copy(os.path.join(original, "case.json"), case)
    for source in manifest["sources"]:
        os.makedirs(os.path.dirname(os.path.join(case, source)), exist_ok=True)
        shutil.copy(os.path.join(original, source), os.path.join(case, source))
    variants = [v for v in manifest["variants"] if not args.variant or v["name"] in args.variant]
    if not variants:
        sys.exit("no variant matches")
    for v in variants:
        os.makedirs(os.path.dirname(os.path.join(case, v["product"])), exist_ok=True)
    commands = [safe_command(c, original, case, work) for v in variants for c in (v.get("commands") or [v["command"]])]
    log = open(os.path.join(work, "min.log"), "w")
    status = 0
    for source in ([args.source] if args.source else manifest["sources"]):
        with open(os.path.join(case, source)) as f:
            lines = f.read().split("\n")
        while lines and not lines[-1]:
            lines.pop()
        m = Minimiser(work, case, source, commands, args.predicate, args.max_tests, log)
        if not m.interesting(lines):
            print("%s: the unreduced case is not interesting (compile failed or predicate non-zero); see %s"
                  % (source, os.path.join(work, "min.log")))
            status = 2
            continue
        start = len(lines)
        for name, units in (("units", top_level_units), ("statements", statement_units), ("lines", line_units)):
            lines = m.ddmin(lines, units)
            print("%s: after %-10s %d lines (%d tests)" % (source, name, len([l for l in lines if l.strip()]), m.tests))
        # Leave the smallest interesting source and its products on disk.
        m.seen.clear()
        m.max_tests += 1
        final = m.interesting(lines)
        print("%s: %d -> %d lines, %d compiles+predicates, final state interesting: %s"
              % (source, start, len(lines), m.tests, final))
        if not final:
            status = 3
    print("minimised case: " + case)
    sys.exit(status)


if __name__ == "__main__":
    main()
