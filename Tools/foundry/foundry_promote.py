#!/usr/bin/env python3
"""foundry_promote.py <case-dir> --swiftdc <binary>

Print what the project needs to adopt a case as a permanent fixture, as
"Fixtures" in the project's CLAUDE.md asks: the source with a header comment
naming the lowering and the true behaviour, the build.sh stanza, and a Swift
Testing test named ...IfPresent. Nothing is installed: the three parts go to
standard output, each under a `=====` line naming the file it belongs in.

The test's expectations are taken from what the given swiftdc renders today:
a recovered fact becomes an expectation on the rendered line, a `wrong` fact
becomes an expectation that is RED today (marked), a declined fact becomes a
comment. Read the render against the source before adopting any of it.
"""
import argparse
import json
import os
import re
import sys

import foundry_common as fc
import foundry_check

REPO_FIXTURES = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "Fixtures", "Sample")   # read only, for the name-collision check


def camel(text, upper_first=True):
    words = [w for w in re.split(r"[^A-Za-z0-9]+", text) if w]
    out = "".join(w[0].upper() + w[1:] for w in words)
    return out if upper_first else out[0].lower() + out[1:]


def swift_literal(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def fact_prose(fact):
    kind = fact.get("kind")
    if kind == "returns-constant":
        return "returns %s on every path" % fact["value"]
    if kind == "calls":
        what = "sends %s" % fact["selector"] if fact.get("selector") else "calls %s" % fact.get("callee")
        if fact.get("arguments") is not None:
            what += " with (%s)" % ", ".join("_" if a is None else str(a) for a in fact["arguments"])
        return what
    if kind == "stores-field":
        return "stores %s to %s" % (fact.get("value", "a value"), fact["field"])
    if kind == "must-not-contain":
        return "never `%s`" % fact["text"]
    if kind == "must-contain":
        return "`%s`" % fact["text"]
    where = fact.get("selector") or fact.get("callee-display") or fact.get("callee") or fact.get("target") or ""
    if isinstance(fact.get("expression"), dict):
        return "%s %s%s is %s" % (kind, where, " " + fact["register"] if fact.get("register") else "", fact["expression"].get("text"))
    if fact.get("case"):
        return "%s %s .%s (tag %s)" % (kind, where, fact["case"], fact.get("tag"))
    brief = {k: v for k, v in fact.items() if k not in ("kind", "variants", "evidence", "sil") and not isinstance(v, (dict, list))}
    return "%s %s" % (kind, json.dumps(brief, sort_keys=True))


def lowering(image, symbol, cache, limit=6):
    lines = fc.objdump_function(image, symbol, cache)
    insns = []
    for line in lines:
        parts = line.split("\t")
        if len(parts) >= 3:
            text = " ".join(p.strip() for p in parts[2:]).split(" ; ")[0]
            # Frame setup and teardown say nothing about the lowering.
            if not re.match(r"^((stp|ldp) x\d+, x\d+, \[sp|(sub|add) sp, sp|(add|mov) x29, |pacibsp|retab|autibsp)", text):
                insns.append(text)
    if not insns:
        return None
    return "; ".join(insns[:limit]) + ("; … (%d instructions)" % len(insns) if len(insns) > limit else "")


def expectation_lines(record, render):
    """Rendered lines that carry a recovered or wrong fact, to expect in the test."""
    fact, evidence = record["fact"], record.get("evidence") or ""
    stripped = [l.strip() for l in render]
    kind = fact.get("kind")
    if kind == "returns-constant":
        return [l for l in stripped if l.startswith("return")]
    if kind == "stores-field":
        statement = evidence.split(": ", 1)[-1].split("; 0x")[0]
        return [l for l in stripped if statement and statement in l][:1]
    if kind == "calls":
        m = re.search(r"statement=(.*)$", evidence)
        statement = m.group(1) if m else ""
        if statement and statement != "None":
            hits = [l for l in stripped if statement in l]
            if hits:
                return hits[:1]
        needle = fact.get("selector") or fc.strip_underscore(fact.get("callee", "")).split("(")[0].split(".")[-1]
        return [l for l in stripped if needle and needle in l][:1]
    if kind == "must-contain":
        return [fact["text"]]
    if kind == "suspension-count" and evidence.startswith("structured: "):
        return [evidence[len("structured: "):]]
    return []


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("case")
    ap.add_argument("--swiftdc", required=True)
    ap.add_argument("--name", help="fixture name in CamelCase (default: from the case id)")
    ap.add_argument("--behaviour", help="the behaviour the test names, e.g. 'a send before a stub send is printed'")
    ap.add_argument("--variants", help="comma-separated variants to adopt (default: all)")
    ap.add_argument("--cache", default=fc.DEFAULT_CACHE)
    args = ap.parse_args()
    case_dir = os.path.abspath(args.case)
    swiftdc = os.path.abspath(args.swiftdc)
    with open(os.path.join(case_dir, "case.json")) as f:
        manifest = json.load(f)
    if args.variants:
        keep = args.variants.split(",")
        manifest["variants"] = [v for v in manifest["variants"] if v["name"] in keep]
        if not manifest["variants"]:
            sys.exit("no variant matches --variants")
    cid = fc.case_id(manifest, case_dir)
    name = args.name or camel("foundry " + str(manifest.get("family", cid))) + "S%sN%s" % (manifest.get("seed", 0), manifest.get("index", 0))
    warnings = []
    if len(manifest["sources"]) != 1:
        warnings.append("the case has %d sources; every one is printed, and the stanza names them all" % len(manifest["sources"]))
    extension = os.path.splitext(manifest["sources"][0])[1]
    source_names = {}
    for index, source in enumerate(manifest["sources"]):
        stem = os.path.splitext(os.path.basename(source))[0]
        source_names[source] = name.lower() + ("" if index == 0 else "_" + stem) + os.path.splitext(source)[1]
    products = {v["name"]: "lib%s.%s.dylib" % (name, v["name"]) for v in manifest["variants"]}
    try:
        existing = {n.lower() for n in os.listdir(REPO_FIXTURES)}
        for wanted in list(source_names.values()) + list(products.values()):
            if wanted.lower() in existing:
                warnings.append("NAME COLLISION: %s already exists in Fixtures/Sample; pass --name" % wanted)
        with open(os.path.join(REPO_FIXTURES, "build.sh")) as f:
            if re.search(r"\blib%s\." % re.escape(name), f.read()):
                warnings.append("NAME COLLISION: build.sh already builds lib%s.*" % name)
    except OSError:
        warnings.append("could not read %s to check the names are unused" % REPO_FIXTURES)

    # What swiftdc says today, per variant.
    results = {}
    for variant in manifest["variants"]:
        results[variant["name"]] = {f["symbol"]: f for f in
                                    foundry_check.check_variant(swiftdc, case_dir, manifest, variant, args.cache)["functions"]}

    # ---- the source, with its header comment
    unstripped = [v for v in manifest["variants"] if not v["name"].endswith(".stripped")] or manifest["variants"]
    shown_variant = unstripped[-1]
    for variant in unstripped:
        if any(f["verdict"] in ("wrong", "crash") for f in results[variant["name"]].values()):
            shown_variant = variant
            break
    image = os.path.join(case_dir, shown_variant["product"])
    parameters = ", ".join("%s=%s" % kv for kv in sorted((manifest.get("parameters") or {}).items()))
    header = ["// %s (foundry case %s, family %s%s)." % (source_names[manifest["sources"][0]], cid, manifest.get("family"),
                                                         ": " + parameters if parameters else ""),
              "// Generated source, not from any app. TRUE is the source's behaviour from the case manifest;",
              "// the instructions are llvm-objdump's at %s." % shown_variant["name"]]
    for function in manifest.get("functions", []):
        truths = "; ".join(fact_prose(f) for f in function.get("facts", []) if f.get("kind") != "must-not-contain")
        nevers = "; ".join(fact_prose(f) for f in function.get("facts", []) if f.get("kind") == "must-not-contain")
        low = lowering(image, function.get("symbol", ""), args.cache)
        header.append("//   %s: %sTRUE: %s%s" % (function.get("display") or function.get("symbol"),
                                               "`%s`. " % low if low else "", truths or "(no positive fact)",
                                               ". " + nevers if nevers else ""))
        if function.get("run"):
            header.append("//     run: (%s) returned %s natively" % (", ".join(str(a) for a in function["run"].get("arguments", [])),
                                                                     function["run"].get("result")))
    out = []
    for w in warnings:
        out.append("// WARNING: " + w)
    for source in manifest["sources"]:
        out.append("===== Fixtures/Sample/%s" % source_names[source])
        with open(os.path.join(case_dir, source)) as f:
            body = f.read()
        for other, renamed in source_names.items():
            # An #import of a sibling source follows its new name.
            body = body.replace('"%s"' % os.path.basename(other), '"%s"' % renamed)
        out += (header + ["//"] if source == manifest["sources"][0] else []) + [body.rstrip("\n")]

    # ---- the build.sh stanza
    levels = ", ".join("-" + v["name"] for v in manifest["variants"])
    what = args.behaviour or "foundry case %s: %s%s" % (cid, manifest.get("family"), " (" + parameters + ")" if parameters else "")
    out += ["", "===== Fixtures/Sample/build.sh (append)",
            'echo "==> %s (%s, %s)"' % (what.replace('"', "'"), ", ".join(source_names.values()), levels)]
    steps = [(v, list(c)) for v in manifest["variants"] for c in (v.get("commands") or [v["command"]])]
    for variant, command in steps:
        if command[:2] == ["xcrun", "clang"]:
            command = ["$CLANG"] + command[2:]
        elif command[:2] == ["xcrun", "swiftc"]:
            command = ["$SWIFTC"] + command[2:]
        else:
            warnings.append("variant %s: command does not start with xcrun clang or xcrun swiftc" % variant["name"])
        rewritten, skip = [], False
        for index, arg in enumerate(command):
            if skip:
                skip = False
                continue
            if arg == "-o" and index + 1 < len(command) and command[index + 1] == variant["product"]:
                rewritten += ["-o", products[variant["name"]]]
                skip = True
                continue
            plain = arg.replace(case_dir + os.sep, "")
            if plain not in source_names and re.match(r"^bin/[\w.+-]+$", plain):
                # An intermediate product: the fixture directory is flat.
                plain = "%s_%s" % (name.lower(), os.path.basename(plain))
            rewritten.append(source_names.get(plain, plain))
        out.append(" ".join(a if re.fullmatch(r"[\w@%+=:,./$-]+", a) else "'" + a.replace("'", "'\\''") + "'" for a in rewritten))

    # ---- the test
    test_name = camel((args.behaviour or "foundry %s keeps its facts" % cid), upper_first=False) + "IfPresent"
    images = [products[v["name"]] for v in manifest["variants"]]
    t = ["", "===== Tests/SwiftDecompilerCoreTests/%sTests.swift" % name,
         "import Foundation", "import Testing", "@testable import SwiftDecompilerCore", "",
         "/// %s states each body's behaviour." % source_names[manifest["sources"][0]],
         "private let images = [%s]" % ", ".join(swift_literal(i) for i in images), "",
         "private func bodies(in image: String) async throws -> [String: String]? {",
         '    let path = "Fixtures/Sample/\\(image)"',
         "    guard FileManager.default.fileExists(atPath: path) else { return nil }",
         "    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }",
         "    return Dictionary(functions.map { ($0.displayName, $0.renderStructured()) }, uniquingKeysWith: { first, _ in first })",
         "}", "",
         "/// %s." % (args.behaviour or "Foundry case %s (%s)" % (cid, manifest.get("family"))),
         "/// Expectations are the render of swiftdc sha256 %s; prove each red by mutation before adopting." % fc.sha256(swiftdc)[:12],
         "@Test(arguments: images)",
         "func %s(image: String) async throws {" % test_name,
         "    guard let bodies = try await bodies(in: image) else { return }",
         '    func body(_ name: String) throws -> String { try #require(bodies[name], "\\(image): no \\(name)") }']
    for function in manifest.get("functions", []):
        symbol = function.get("symbol")
        per_variant = {}
        display = None
        for variant in manifest["variants"]:
            entry = results[variant["name"]].get(symbol, {})
            display = display or entry.get("name")
            lines = []
            if entry.get("verdict") in ("crash", "not-located"):
                lines.append("// %s at %s: %s" % (entry.get("verdict"), variant["name"], entry.get("reason")))
            for record in entry.get("facts", []):
                fact, status = record["fact"], record["status"]
                if fact.get("kind") == "must-not-contain":
                    mark = "  // RED today: the render holds it" if status == "wrong" else ""
                    lines.append("#expect(!text.contains(%s), Comment(rawValue: text))%s" % (swift_literal(fact["text"]), mark))
                elif status == "recovered":
                    for line in expectation_lines(record, entry.get("render", [])):
                        lines.append("#expect(text.contains(%s), Comment(rawValue: text))" % swift_literal(line))
                elif status == "wrong":
                    lines.append("// WRONG today (%s): %s" % (fact_prose(fact), record.get("note")))
                    for line in expectation_lines(record, entry.get("render", [])):
                        lines.append("#expect(!text.contains(%s), Comment(rawValue: text))  // RED today" % swift_literal(line))
                else:
                    lines.append("// %s: %s (%s)" % (status, fact_prose(fact)[:150], record.get("note")))
            per_variant[variant["name"]] = lines
        if display is None:
            t.append("    // %s: not found in any variant's render" % symbol)
            continue
        t.append("    do {")
        chained = any(results[v["name"]].get(symbol, {}).get("members", 1) > 1 for v in manifest["variants"])
        if chained:
            # An async function's body is its entry and its resume funclets.
            t.append("        let name = %s" % swift_literal(display))
            t.append("        _ = try body(name)")
            t.append('        let text = bodies.filter { $0.key == name || $0.key.hasSuffix("partial function for " + name) }')
            t.append('            .sorted { $0.key < $1.key }.map(\\.value).joined(separator: "\\n")')
        else:
            t.append("        let text = try body(%s)" % swift_literal(display))
        every = [l for l in per_variant[manifest["variants"][0]["name"]]
                 if all(l in per_variant[v["name"]] for v in manifest["variants"])]
        for line in every:
            t.append("        " + line)
        for variant in manifest["variants"]:
            rest = [l for l in per_variant[variant["name"]] if l not in every]
            if rest:
                t.append("        if image == %s {" % swift_literal(products[variant["name"]]))
                t += ["            " + l for l in rest]
                t.append("        }")
        t.append("    }")
    t.append("}")
    sys.stdout.write("\n".join(["// WARNING: " + w for w in warnings if "command does not" in w] + out + t) + "\n")


if __name__ == "__main__":
    main()
