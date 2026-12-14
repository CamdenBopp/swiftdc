#!/usr/bin/env python3
"""foundry_diff.py <swiftdc-A> <swiftdc-B> <cases-dir>

The mutant search. Render every image with both binaries in the four text
views and report the functions whose output differs, smallest source first,
with the differing lines and, for a case, the manifest facts of the function
and the checker's verdict under each binary: that verdict says which of the
two renders is right.

<cases-dir> is a directory of cases (case.json at any depth) or a plain
directory of Mach-O files with no manifest.
"""
import argparse
import difflib
import json
import os
import sys

import foundry_common as fc
import foundry_check


both_fail = {}   # image -> the failure both binaries gave


def diff_image(a, b, image, cache, views):
    """{view: {...}} holding only the views that differ."""
    out = {}
    for view in views:
        ra, rb = fc.render(a, image, view, cache), fc.render(b, image, view, cache)
        if ra.failed or rb.failed:
            if ra.failed and rb.failed and ra.failure() == rb.failure():
                # The same refusal from both binaries is not a difference.
                both_fail.setdefault(image, ra.failure())
            else:
                out[view] = {"failureA": ra.failure(), "failureB": rb.failure(), "functions": []}
            continue
        if ra.out == rb.out:
            continue
        fa = fc.keyed(fc.split_functions(view, ra.out))
        fb = fc.keyed(fc.split_functions(view, rb.out))
        functions = []
        for key in sorted(set(fa) | set(fb), key=lambda k: (k[0], k[1])):
            la, lb = fa.get(key), fb.get(key)
            if la == lb:
                continue
            lines = [l for l in difflib.unified_diff(la or [], lb or [], "A", "B", lineterm="", n=0)
                     if not l.startswith(("---", "+++", "@@"))]
            functions.append({"name": key[0] or "(outside any function)", "occurrence": key[1],
                              "onlyIn": "B" if la is None else "A" if lb is None else None, "lines": lines})
        if not functions:
            functions.append({"name": "(whole output)", "occurrence": 0, "onlyIn": None,
                              "lines": ["outputs differ only in function order or blank lines"]})
        out[view] = {"functions": functions}
    return out


def manifest_function(manifest, checked, name):
    """The manifest entry for a rendered function name, through the checker's
    location of each manifest function (by nm address), then by name."""
    for function in manifest.get("functions", []):
        located = checked.get(function.get("symbol"), {}).get("name")
        if name in (located, function.get("display"), function.get("symbol"), fc.strip_underscore(function.get("symbol", ""))):
            return function
    return None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("a")
    ap.add_argument("b")
    ap.add_argument("cases")
    ap.add_argument("--report", help="JSON report path (default: <check>/reports/diff-<shaA>-<shaB>.json)")
    ap.add_argument("--cache", default=fc.DEFAULT_CACHE)
    ap.add_argument("--views", default=",".join(fc.TEXT_VIEWS))
    ap.add_argument("--max-lines", type=int, default=12, help="differing lines shown per function in the text summary")
    ap.add_argument("--expect-diff", metavar="NAME",
                    help="exit 0 only if a function whose name contains NAME differs (a predicate for foundry_min)")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    a, b = os.path.abspath(args.a), os.path.abspath(args.b)
    for binary in (a, b):
        if not os.path.isfile(binary):
            sys.exit("no such swiftdc binary: " + binary)
    views = [v for v in args.views.split(",") if v]
    root = os.path.abspath(args.cases)
    report = {"a": a, "b": b, "aSha256": fc.sha256(a), "bSha256": fc.sha256(b), "directory": root,
              "views": views, "images": 0, "differing": []}
    if report["aSha256"] == report["bSha256"]:
        print("warning: A and B are the same binary", file=sys.stderr)

    units = []   # (size, label, image path, case dir, manifest, variant)
    cases = fc.load_cases(root)
    for case_dir, manifest in cases:
        if "_error" in manifest:
            continue
        size = fc.source_size(case_dir, manifest)
        for variant in manifest.get("variants", []):
            image = os.path.join(case_dir, variant["product"])
            if os.path.isfile(image):
                units.append((size, "%s %s" % (fc.case_id(manifest, case_dir), variant["name"]), image, case_dir, manifest, variant))
    if not cases:
        for image in fc.macho_files(root):
            units.append((os.path.getsize(image), os.path.basename(image), image, None, None, None))
    units.sort(key=lambda u: (u[0], u[1]))
    report["images"] = len(units)

    for done, (size, label, image, case_dir, manifest, variant) in enumerate(units, 1):
        differing = diff_image(a, b, image, args.cache, views)
        if not args.quiet and (differing or done % 50 == 0):
            print("[%d/%d] %s: %s" % (done, len(units), label, "differs in " + ",".join(differing) if differing else "same"),
                  file=sys.stderr)
        if not differing:
            continue
        entry = {"label": label, "image": image, "sizeBytes": size,
                 "sizeOf": "source" if manifest else "image", "views": differing}
        if manifest:
            checks = {}
            for side, binary in (("A", a), ("B", b)):
                result = foundry_check.check_variant(binary, case_dir, manifest, variant, args.cache)
                checks[side] = {f["symbol"]: f for f in result["functions"]}
            names = {f["name"] for v in differing.values() for f in v["functions"]}
            facts = {}
            for name in sorted(names):
                function = manifest_function(manifest, checks["B"], name) or manifest_function(manifest, checks["A"], name)
                if function is None:
                    continue
                symbol = function.get("symbol")
                facts[name] = {"symbol": symbol, "facts": function.get("facts", []), "run": function.get("run"),
                               "verdictA": checks["A"].get(symbol, {}).get("verdict"),
                               "verdictB": checks["B"].get(symbol, {}).get("verdict"),
                               "factsA": [(f["fact"].get("kind"), f["status"], f.get("evidence")) for f in checks["A"].get(symbol, {}).get("facts", [])],
                               "factsB": [(f["fact"].get("kind"), f["status"], f.get("evidence")) for f in checks["B"].get(symbol, {}).get("facts", [])]}
            entry["caseId"] = fc.case_id(manifest, case_dir)
            entry["variant"] = variant["name"]
            entry["parameters"] = manifest.get("parameters", {})
            entry["manifest"] = facts
        report["differing"].append(entry)

    report["bothFail"] = both_fail
    path = args.report or os.path.join(fc.HERE, "reports", "diff-%s-%s.json" % (report["aSha256"][:12], report["bSha256"][:12]))
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w") as f:
        json.dump(report, f, indent=1, sort_keys=True)

    if not args.quiet:
        out = ["A %s (sha256 %s)" % (a, report["aSha256"][:12]), "B %s (sha256 %s)" % (b, report["bSha256"][:12]),
               "%d images, %d differ, %d fail the same way under both; smallest %s first" % (
                   len(units), len(report["differing"]), len(both_fail), "source" if cases else "image")]
        for image in sorted(both_fail):
            out.append("  both fail: %s: %s" % (os.path.basename(image), both_fail[image][:110]))
        for entry in report["differing"]:
            out.append("")
            out.append("%s  (%d bytes of %s)  %s" % (entry["label"], entry["sizeBytes"], entry["sizeOf"], entry["image"]))
            shown = set()
            for view in views:
                v = entry["views"].get(view)
                if v is None:
                    continue
                if "failureA" in v:
                    out.append("  %s: A %s; B %s" % (view, v["failureA"] or "ok", v["failureB"] or "ok"))
                for function in v["functions"]:
                    where = "  only in %s" % function["onlyIn"] if function["onlyIn"] else ""
                    out.append("  %s: %s%s" % (view, function["name"], where))
                    for line in function["lines"][:args.max_lines]:
                        out.append("      " + line)
                    if len(function["lines"]) > args.max_lines:
                        out.append("      … %d more lines" % (len(function["lines"]) - args.max_lines))
                    m = entry.get("manifest", {}).get(function["name"])
                    if m and function["name"] not in shown:
                        shown.add(function["name"])
                        out.append("      manifest %s: A is %s, B is %s" % (m["symbol"], m["verdictA"], m["verdictB"]))
                        for fact in m["facts"]:
                            out.append("        fact %s" % json.dumps(fact, sort_keys=True))
        sys.stdout.write("\n".join(out) + "\n\nJSON report: %s\n" % path)
    if args.expect_diff:
        hit = any(args.expect_diff in f["name"] for e in report["differing"] for v in e["views"].values() for f in v["functions"])
        sys.exit(0 if hit else 1)
    sys.exit(1 if report["differing"] else 0)


if __name__ == "__main__":
    main()
