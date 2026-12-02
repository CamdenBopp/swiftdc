#!/usr/bin/env python3
"""Score the fixed x20 caller-receiver audit with one swiftdc binary.

Usage: Tools/receiver-audit.py <swiftdc> [--tsv out.tsv]

84 identities: 14 members x 2 providers x 3 optimization levels. The native
oracle (Fixtures/Sample/receiver-native-oracle) classifies each of the 28
provider members by running it. A member that takes self in x20 (by address
or by reference) is a case, 42 in all; the rest are companion controls, 42.
Exits 2 if any image, classification or identity is missing."""
import re, subprocess, sys, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIX = os.path.join(ROOT, "Fixtures/Sample")
MEMBERS = ["One.sum", "One.twice", "One.bump", "One.fixed", "FrozenOne.sum", "Two.sum", "Four.sum",
           "Five.sum", "Five.fixed", "Holder.sum", "Opaque.sum", "Empty.sum", "Flag.sum", "Counter.sum"]
PROVIDERS = [("libReceiverKit.dylib", "libReceiverUse"), ("libReceiverKitResilient.dylib", "libReceiverUseResilient")]
LEVELS = [("", "Onone"), (".opt", "O"), (".size", "Osize")]

def conventions():
    out = subprocess.run([os.path.join(FIX, "receiver-native-oracle")], capture_output=True, text=True, cwd=ROOT)
    if out.returncode != 0: sys.exit("native oracle failed:\n" + out.stdout + out.stderr)
    result = {}
    for line in out.stdout.splitlines():
        if not line.startswith("OBS "): continue
        p = line.split()
        held = {k for k, v in (x.split("=") for x in p[4:]) if v == "1"}
        if "none" in held: answer = "none"
        elif len(held) == 1: answer = held.pop()
        else: sys.exit("no single convention: " + line)
        result[(p[1], p[2])] = answer
    return result

def render(binary, image, caller):
    out = subprocess.run([binary, "disasm", os.path.join(FIX, image), "--pseudo", "-f", caller + "("],
                         capture_output=True, text=True, cwd=ROOT)
    return out.stdout

def call_text(text, member):
    """The rendered call to `member` with its parenthesized arguments, or None."""
    m = re.search(r"\.%s\(" % re.escape(member), text)
    if not m:
        m = re.search(r"\.%s(\.getter)?\(" % re.escape(member), text)
        if not m: return None
    depth, i = 0, m.end() - 1
    for j in range(i, len(text)):
        if text[j] == "(": depth += 1
        elif text[j] == ")":
            depth -= 1
            if depth == 0: return text[m.start() + 1 : j + 1]
    return None

def receiver(call):
    m = re.match(r"[^()]*\(self: ", call)
    if not m: return None
    depth, start = 0, m.end()
    for j in range(start, len(call)):
        c = call[j]
        if c == "(": depth += 1
        elif c == ")":
            if depth == 0: return call[start:j]
            depth -= 1
        elif c == "," and depth == 0: return call[start:j]
    return None

def main():
    binary = sys.argv[1]
    conv = conventions()
    if len(conv) != 28: sys.exit("expected 28 provider classifications, found %d" % len(conv)) or 2
    rows = []
    for kit, use in PROVIDERS:
        for suffix, level in LEVELS:
            image = use + suffix + ".dylib"
            if not os.path.exists(os.path.join(FIX, image)): print("MISSING image", image); sys.exit(2)
            for member in MEMBERS:
                c = conv.get((kit, member))
                if c is None: print("MISSING classification", kit, member); sys.exit(2)
                caller = "use" + "".join(w[:1].upper() + w[1:] for w in member.split("."))
                text = render(binary, image, caller)
                call = call_text(text, member)
                kind = "case" if c in ("address", "reference") else "control"
                if call is None: status, recv = "untested", ""
                else:
                    recv = receiver(call)
                    status = "omitted" if recv is None else "unknown" if recv == "?" else "named"
                rows.append((use, level, member, c, kind, status, recv or "", (call or "").replace("\n", " ")[:160]))
    cases = [r for r in rows if r[4] == "case"]; controls = [r for r in rows if r[4] == "control"]
    if len(rows) != 84 or len(cases) != 42 or len(controls) != 42:
        print("identity count wrong: %d rows, %d cases, %d controls" % (len(rows), len(cases), len(controls))); sys.exit(2)
    if "--tsv" in sys.argv:
        with open(sys.argv[sys.argv.index("--tsv") + 1], "w") as f:
            f.write("provider\tlevel\tmember\tconvention\tkind\tstatus\treceiver\tcall\n")
            for r in rows: f.write("\t".join(r) + "\n")
    def tally(rs):
        t = {}
        for r in rs: t[r[5]] = t.get(r[5], 0) + 1
        return t
    print("cases   ", tally(cases)); print("controls", tally(controls))

main()
