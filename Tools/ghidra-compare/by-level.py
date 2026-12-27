#!/usr/bin/env python3
"""Split the per-function score tables by language and optimization level.

Usage: Tools/ghidra-compare/by-level.py <scores-dir> [--wrong]

Reads the same rows tally.py counts, with the same rule, so the totals
reconcile: the sum over every group here, plus the phantom rows, is
tally.py's total. A phantom row is a totals-table header whose cells are
score words (`| tool | axis | CORRECT | PARTIAL | WRONG | DECLINED |`);
tally.py counts it as a function (issues.md `tally-phantom-rows`). Each
is listed and left out of the split.

A build's level comes from its label: clang's -O0, -O1, -O2, -Os, -Oz
and swiftc's -Onone, -O, -Osize, which also say the language. A label
that names no level is looked up in NAMED below, taken from
corpus/build.sh. A label in neither is an error: nothing is binned by
guess. Levels: none (-O0, -Onone), speed (-O, -O1, -O2), size (-Os,
-Osize, -Oz). A build with instrumentation, hardening or a linker
feature on top of its level is a variant; the rest are standard.

--wrong prints one tab-separated line per swiftdc row scored WRONG on
either axis, for classification by cause.

Exits 1 when the totals do not reconcile or a label is unclassified.
"""
import re, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from tally import score, ORDER, COLUMNS, tally  # noqa: E402

CLANG = {"o0": "none", "o1": "speed", "o2": "speed", "os": "size", "oz": "size"}
SWIFTC = {"onone": "none", "o": "speed", "osize": "size"}
# What a variant label adds to its level.
VARIANTS = {"asan", "tsan", "ubsan", "cov", "prof", "pcg", "bti", "sp", "nosp", "omit", "pat", "pat0", "clash", "evo"}
# (area, label) -> (language, level, variant), for labels that name no level.
NAMED = {
    ("frames", "cond"): ("c", "speed", False),
    ("frames", "f2_asan"): ("c", "speed", True), ("frames", "f2_tsan"): ("c", "speed", True),
    ("frames", "f2_bti"): ("c", "speed", True), ("frames", "f2_cov"): ("c", "speed", True),
    ("frames", "f2_nosp"): ("c", "speed", True), ("frames", "f2_omit"): ("c", "speed", True),
    ("frames", "f2_pat"): ("c", "speed", True), ("frames", "f2_pat0"): ("c", "none", True),
    ("frames", "f2_pcg"): ("c", "speed", True), ("frames", "f2_sp"): ("c", "speed", True),
    ("frames", "f2_ubsan"): ("c", "speed", True),
    ("frames", "frames_asan"): ("c", "speed", True), ("frames", "frames_tsan"): ("c", "speed", True),
    ("frames", "frames_bti"): ("c", "speed", True), ("frames", "frames_clash"): ("c", "speed", True),
    ("frames", "frames_cov"): ("c", "speed", True), ("frames", "frames_omit"): ("c", "speed", True),
    ("frames", "frames_pat"): ("c", "speed", True), ("frames", "frames_pcg"): ("c", "speed", True),
    ("frames", "frames_sp"): ("c", "speed", True), ("frames", "frames_ubsan"): ("c", "speed", True),
    ("frames", "sf_asan"): ("swift", "speed", True), ("frames", "sf_cov"): ("swift", "speed", True),
    ("frames", "sf_prof"): ("swift", "speed", True), ("frames", "sf_tsan"): ("swift", "speed", True),
    ("linker", "regcall"): ("asm", "speed", False), ("linker", "alias"): ("asm", "speed", True),
    ("linker", "shapes"): ("asm", "speed", False), ("linker", "shapes2"): ("asm", "speed", False),
    ("linker", "shapes_nofs"): ("asm", "speed", True), ("linker", "shapes_x"): ("asm", "speed", True),
    ("linker", "shapes_nofs_x"): ("asm", "speed", True),
    ("linker", "cold"): ("c", "speed", True), ("linker", "icf"): ("c", "speed", True),
    ("linker", "outl"): ("c", "size", True),
    ("linker", "fso"): ("swift", "speed", False), ("linker", "merge"): ("swift", "speed", True),
    ("linker", "merge2"): ("swift", "speed", False), ("linker", "spec"): ("swift", "speed", False),
    ("packs", "f evo"): ("swift", "speed", True), ("packs", "g evo"): ("swift", "speed", True),
    ("packs", "g2 evo"): ("swift", "speed", True),
}


def classify(area, label):
    """(language, level, variant) for one build label, or None."""
    label = re.sub(r"[*`]", "", label).strip()
    if (area, label) in NAMED:
        return NAMED[(area, label)]
    tokens = [t.lower() for t in re.split(r"[\s\-_]+", label) if t]
    if not tokens:
        return None
    last = tokens[-1]
    variant = any(t in VARIANTS for t in tokens)
    if last in CLANG:
        return ("objc" if area == "objcrt" else "c", CLANG[last], variant)
    if last in SWIFTC:
        return ("swift", SWIFTC[last], variant)
    return None


def is_phantom(cells):
    return cells[0].lower().startswith("tool")


def rows(directory):
    """Every row tally.py counts: (area, line, cells, scores, labels)."""
    for path in sorted(Path(directory).glob("*.md")):
        if path.stem == "RUBRIC":
            continue
        counted = True
        for number, line in enumerate(path.read_text().split("\n"), 1):
            if line.startswith("#"):
                counted = "outside the totals" not in line.lower()
                continue
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if not counted or len(cells) < 6:
                continue
            scores = [score(c) for c in cells[2:6]]
            if None in scores:
                continue
            labels = [b.strip() for b in cells[1].split(",") if b.strip()] or [""]
            yield path.stem, number, cells, scores, labels


def main():
    directory = sys.argv[1]
    wrong_only = "--wrong" in sys.argv[2:]
    groups, phantoms, unknown, wrong = {}, [], [], []
    real = [dict.fromkeys(ORDER, 0) for _ in COLUMNS]
    real_rows = 0
    for area, number, cells, scores, labels in rows(directory):
        if is_phantom(cells):
            phantoms.append((area, number, scores, len(labels)))
            continue
        for label in labels:
            kind = classify(area, label)
            if kind is None:
                unknown.append((area, number, label))
                continue
            real_rows += 1
            for column, value in zip(real, scores):
                column[value] += 1
            entry = groups.setdefault(kind, [0, [dict.fromkeys(ORDER, 0) for _ in COLUMNS]])
            entry[0] += 1
            for column, value in zip(entry[1], scores):
                column[value] += 1
            if "wrong" in scores[2:4]:
                note = cells[6] if len(cells) > 6 else ""
                wrong.append((area, number, re.sub(r"[*`]", "", cells[0]), label, *kind[:2],
                              "variant" if kind[2] else "standard", scores[2], scores[3], note))

    if wrong_only:
        print("\t".join(["area", "line", "function", "build", "language", "level", "kind", "interface", "body", "note"]))
        for row in wrong:
            print("\t".join(str(c) for c in row))
        return 0 if not unknown else 1

    def cell(column):
        return " / ".join(str(column[k]) for k in ORDER)

    print(f"{'language':8} {'level':6} {'kind':9} {'rows':>5}  swiftdc interface (C/P/W/D)  |  swiftdc body (C/P/W/D)  |  body wrong  |  Ghidra body (C/P/W/D)")
    for kind in sorted(groups, key=lambda k: (k[0], ["none", "speed", "size"].index(k[1]), k[2])):
        count, columns = groups[kind]
        rate = 100 * columns[3]["wrong"] / count
        print(f"{kind[0]:8} {kind[1]:6} {'variant' if kind[2] else 'standard':9} {count:5}  {cell(columns[2]):28}  |  {cell(columns[3]):22}  |  {rate:5.1f}%      |  {cell(columns[1])}")
    print()
    for language in sorted({k[0] for k in groups}):
        for level in ["none", "speed", "size"]:
            picked = [groups[k] for k in groups if k[0] == language and k[1] == level]
            if not picked:
                continue
            count = sum(p[0] for p in picked)
            body = {key: sum(p[1][3][key] for p in picked) for key in ORDER}
            interface = {key: sum(p[1][2][key] for p in picked) for key in ORDER}
            print(f"{language:8} {level:6} all       {count:5}  interface wrong {100 * interface['wrong'] / count:4.1f}%, "
                  f"body correct {100 * body['correct'] / count:4.1f}%, body wrong {100 * body['wrong'] / count:4.1f}%")
    print()
    print(f"real rows {real_rows}: " + "  |  ".join(f"{name} {cell(column)}" for name, column in zip(COLUMNS, real)))
    print(f"phantom rows {sum(p[3] for p in phantoms)} (totals-table headers counted by tally.py, left out above):")
    for area, number, scores, weight in phantoms:
        print(f"  {area}.md:{number}  counted as " + ", ".join(f"{n} {s}" for n, s in zip(COLUMNS, scores)))

    # Reconcile with tally.py: real rows plus phantoms must equal its totals.
    tallied_rows, tallied = 0, [dict.fromkeys(ORDER, 0) for _ in COLUMNS]
    for path in sorted(Path(directory).glob("*.md")):
        if path.stem == "RUBRIC":
            continue
        count, counts = tally(path)
        tallied_rows += count
        for into, column in zip(tallied, counts):
            for key in ORDER:
                into[key] += column[key]
    summed = [dict(column) for column in real]
    for _, _, scores, weight in phantoms:
        for column, value in zip(summed, scores):
            column[value] += weight
    summed_rows = real_rows + sum(p[3] for p in phantoms) + len(unknown)
    reconciled = summed_rows == tallied_rows and (unknown or summed == tallied)
    print(f"tally.py total {tallied_rows}: " + "  |  ".join(f"{name} {cell(column)}" for name, column in zip(COLUMNS, tallied)))
    print("reconciled with tally.py: " + ("yes" if reconciled and not unknown else "NO"))
    for area, number, label in unknown:
        print(f"unclassified label: {area}.md:{number} '{label}'", file=sys.stderr)
    return 0 if reconciled and not unknown else 1


if __name__ == "__main__":
    sys.exit(main())
