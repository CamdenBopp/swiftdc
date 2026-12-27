#!/usr/bin/env python3
"""First-pass cause for each swiftdc row scored WRONG, from the row's note.

Usage: Tools/ghidra-compare/wrong-causes.py <scores-dir> [--tsv]

Reads the rows by-level.py lists with --wrong and matches the swiftdc half
of each note against the patterns below, in order. A cause starts with
`false:` (something shown is not what the code does) or `omitted:`
(something the code does is absent with no marker). This reads notes, not
renders: a note can be stale, so a count here is a lead until its rows are
re-rendered. A row no pattern matches is printed and makes the exit 1.

Prints the count per cause and language; --tsv prints one line per row.
"""
import re, subprocess, sys, csv, io, collections
from pathlib import Path

RULES = [
    ("false: a value or structure shown is not the code",
     r"`self->_aname = arg0`|meaning different values|still renders unconditional|fabricated `if|where the binary stores"),
    ("omitted: overflow or precondition trap", r"trap"),
    ("omitted: loop or switch-arm statement",
     r"silently missing|\+= ?v|accumul|acc |acc\+|acc and|arms? (render )?empty|counter increment|`t \+= x`|i \+= 1|`t = 0`|arms for"),
    ("omitted: store (initial value, buffer, zeroing)",
     r"initial|lead literal|lead-segment|initialis|nil zeroing|nil fill|buf\[63\]|store .*dropped|\"Hello, \" prefix"),
    ("omitted: receiver or argument of a call",
     r"are dropped|receiver|omits? (the array|self)|without (the array|self|array)|drops? (the )?(self|array|x2|offset)|"
     r"drops the array|rubric: a call drops|setter without self|subscript\.getter\(arg1\)|sink\(\?, \?\)`"),
    ("omitted: captured parameter in a closure header", r"captur"),
    ("omitted: result (no return, bare return)",
     r"no return|bare `?return|return .*missing|missing from|with no `?return|value missing|tail-call result|also `return \?`|no yield"),
]
# Notes that say only "as at -O": the cause of the row they point at.
SAME_AS = {("strings", "bracket (s5)", "Osize"): "omitted: store (initial value, buffer, zeroing)"}


def swiftdc_part(note):
    match = re.search(r"(swiftdc|(?<![A-Za-z])S[: ])", note)
    return note[match.start():] if match else note


def main():
    here = Path(__file__).parent
    listing = subprocess.run([sys.executable, str(here / "by-level.py"), sys.argv[1], "--wrong"],
                             capture_output=True, text=True, check=True).stdout
    rows = list(csv.DictReader(io.StringIO(listing), delimiter="\t", quoting=csv.QUOTE_NONE))
    counts, unmatched, out = collections.Counter(), [], []
    for row in rows:
        note = swiftdc_part(row["note"])
        cause = SAME_AS.get((row["area"], row["function"], row["build"])) or next(
            (name for name, pattern in RULES if re.search(pattern, note)), None)
        if cause is None:
            unmatched.append(row)
            continue
        counts[(cause, row["language"])] += 1
        out.append([row[k] for k in ("area", "line", "function", "build", "language", "level", "kind", "interface", "body")] + [cause])
    if "--tsv" in sys.argv[2:]:
        print("\t".join(["area", "line", "function", "build", "language", "level", "kind", "interface", "body", "cause"]))
        for line in out:
            print("\t".join(line))
    else:
        causes = collections.Counter()
        for (cause, _), n in counts.items():
            causes[cause] += n
        for cause, n in sorted(causes.items(), key=lambda item: (-item[1], item[0])):
            split = ", ".join(f"{language} {counts[(cause, language)]}" for language in ("swift", "c", "objc", "asm") if counts[(cause, language)])
            print(f"{n:4}  {cause}  ({split})")
        print(f"{sum(causes.values()):4}  builds scored wrong on either axis")
    for row in unmatched:
        print(f"unclassified: {row['area']}.md:{row['line']} {row['function']} [{row['build']}]", file=sys.stderr)
    return 1 if unmatched else 0


if __name__ == "__main__":
    sys.exit(main())
