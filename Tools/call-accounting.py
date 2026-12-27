#!/usr/bin/env python3
"""Does every call the render counts as shown appear in the text? (Q7)

    Tools/call-accounting.py <release swiftdc> [--jobs 4] [--list N] [input...]

`swiftdc audit` records a disposition for every call: rendered, hidden by
a named rule, folded into another statement, or unresolved. A hidden call
has a rule by construction. This checks the other half: a call counted
as rendered or folded has to be in the function's pseudocode, or its
omission is silent.

For each fixture Mach-O it reads `disasm --json` (each call's callee and
statement, and the function's statements) and the `render.call` probe
events of a `disasm --pseudo` run (each call's disposition). A call is
accounted for when the name it would print under occurs in one of the
function's statements. What a call prints under is not always its
callee's name (an Objective-C send prints its selector, a cast prints
`as?`), so a miss is a lead to read, not a proven omission: the output
groups misses by callee so the idioms stand out.

Exits 0 always: it measures. Prints totals, the callees most often
missed, and with --list the first N misses in full.
"""
import argparse, collections, json, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor


def fixtures(repo):
    listed = subprocess.run(
        ["git", "-C", repo, "ls-files", "-z", "--others", "--ignored", "--exclude-standard", "--", "Fixtures/Sample"],
        capture_output=True, check=True).stdout.split(b"\0")
    found = []
    for name in listed:
        path = os.path.join(repo, name.decode())
        if not name or ".dSYM/" in path or not path.endswith(".dylib") or not os.path.isfile(path):
            continue
        found.append(path)
    return sorted(found)


# Callees the views hide by rule wherever they appear, so one consumed by
# another call is hidden with it (`isGenericPlumbingCallee`, `isRuntimeNoise`
# in Pseudo.swift). By prefix: this tool cannot ask the rule itself.
PLUMBING = (
    "type metadata accessor for ", "type metadata completion function for ", "lazy protocol witness table accessor ",
    "protocol witness table accessor ", "associated type witness table accessor ", "demangling cache variable for ",
    "__swift_instantiateConcreteTypeFromMangledName", "default argument ", "outlined ", "swift_", "objc_retain",
    "objc_release", "objc_autorelease", "objc_opt_self", "objc_opt_class", "objc_storeStrong", "objc_claimAutoreleased",
)


def printed_names(callee):
    """The spellings a call to `callee` may print under."""
    head = callee.split(" : ")[0]
    # The name ends at the argument list: the first `(` outside generics
    # that is not the `(extension in M):` prefix.
    start = head.index("):") + 2 if head.startswith("(extension in ") and "):" in head else 0
    depth, cut = 0, len(head)
    for index in range(start, len(head)):
        character = head[index]
        if character == "<":
            depth += 1
        elif character == ">":
            depth -= 1
        elif character == "(" and depth == 0:
            cut = index
            break
    name = head[start:cut]
    if name.startswith("static "):
        name = name[len("static "):]
    names = {name, re.sub(r"<[^<>]*>", "", name)}
    if "." in name:
        names.add(name.rsplit(".", 1)[1])
    # An Objective-C send prints its selector's first keyword.
    if "$" in name:
        names.add(name.split("$", 1)[1].split(":")[0])
    return {n for n in names if n}


def account(binary, path):
    with tempfile.NamedTemporaryFile(suffix=".jsonl") as trace:
        pseudo = subprocess.run(
            [binary, "disasm", path, "--pseudo", "--probe", trace.name, "--probe-filter", "event=render.call"],
            capture_output=True)
        dispositions = {}
        for line in open(trace.name):
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if record.get("event") == "render.call":
                dispositions[int(record["address"], 16)] = record["fields"]
    document = subprocess.run([binary, "disasm", path, "--json", "--memory-budget", "0"], capture_output=True)
    if pseudo.returncode != 0 or document.returncode != 0:
        return None
    try:
        functions = json.loads(document.stdout)["functions"]
    except (json.JSONDecodeError, KeyError, TypeError):
        return None
    counts, misses = collections.Counter(), []
    for function in functions:
        statements = "\n".join(i["statement"] for i in function["instructions"] if i.get("statement"))
        for instruction in function["instructions"]:
            fields = dispositions.get(int(instruction["address"], 16))
            if fields is None:
                continue
            disposition = fields.get("disposition")
            counts[disposition] += 1
            callee = instruction.get("callee")
            if disposition not in ("rendered", "folded"):
                continue
            rule = fields.get("rule", "")
            # Rendered, or folded into its own exit or statement: the
            # instruction carries the line it is printed on.
            if disposition == "rendered" or rule in ("exit", "statement"):
                if instruction.get("statement"):
                    counts["accounted"] += 1
                else:
                    counts["missed " + (rule or disposition)] += 1
                    misses.append((os.path.basename(path), function["name"], instruction["address"], disposition,
                                   rule, callee or "?"))
                continue
            # Consumed by another statement: it is spelled there by name,
            # unless a rule hides it wherever it appears.
            if not callee:
                counts["consumed, no name"] += 1
            elif callee.startswith(PLUMBING):
                counts["consumed, hidden by rule"] += 1
            elif any(name in statements for name in printed_names(callee)):
                counts["accounted"] += 1
            else:
                counts["missed consumed"] += 1
                misses.append((os.path.basename(path), function["name"], instruction["address"], disposition,
                               rule, callee))
    return counts, misses


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("binary")
    parser.add_argument("inputs", nargs="*")
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--list", type=int, default=0)
    args = parser.parse_args()
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    inputs = args.inputs or fixtures(repo)
    if not inputs:
        print("no inputs: build the fixtures first (Tools/fixtures.sh)", file=sys.stderr)
        return 2
    totals, misses, failed = collections.Counter(), [], 0
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for result in pool.map(lambda path: account(args.binary, path), inputs):
            if result is None:
                failed += 1
                continue
            totals.update(result[0])
            misses += result[1]
    print("%d inputs, %d not read" % (len(inputs), failed))
    for key in sorted(totals):
        print("  %-18s %d" % (key, totals[key]))
    by_callee = collections.Counter((m[4] or m[3], m[5][:90]) for m in misses)
    print("most often missed (how it was counted, callee):")
    for (how, callee), count in by_callee.most_common(25):
        print("  %6d  %-16s %s" % (count, how, callee))
    for miss in misses[:args.list]:
        print("\t".join(miss))
    return 0


if __name__ == "__main__":
    sys.exit(main())
