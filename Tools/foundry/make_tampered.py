#!/usr/bin/env python3
"""Copy two generator cases into selftest/ with manifests made FALSE on
purpose, to prove the sample-evaluating and enum checkers can say `wrong`.

    python3 make_tampered.py ../objc/sample ../swift/out

Every function verdict of selftest/selftest-tampered-* should be `wrong`
where a tampered fact was `recovered` in the true manifest.
"""
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def copy_case(src, family, keep):
    with open(os.path.join(src, "case.json")) as f:
        m = json.load(f)
    dst = os.path.join(HERE, "selftest", family, "%s-%s-%s" % (family, m["seed"], m["index"]))
    if os.path.exists(dst):
        shutil.rmtree(dst)
    os.makedirs(os.path.join(dst, "bin"))
    m["variants"] = [v for v in m["variants"] if v["name"] in keep]
    for v in m["variants"]:
        shutil.copy(os.path.join(src, v["product"]), os.path.join(dst, v["product"]))
    for s in m["sources"]:
        os.makedirs(os.path.dirname(os.path.join(dst, s)), exist_ok=True)
        shutil.copy(os.path.join(src, s), os.path.join(dst, s))
    m["family"] = family
    m["parameters"] = {"purpose": "tampered-manifest", "from": os.path.basename(src)}
    return dst, m


def main():
    objc, swift = sys.argv[1], sys.argv[2]
    dst, m = copy_case(os.path.join(objc, "objc-local-escape", "objc-local-escape-7-0"), "selftest-tampered-objc", ["O0", "Os"])
    for fn in m["functions"]:
        kept = []
        for fact in fn["facts"]:
            if fact["kind"] == "call-argument":          # every sample off by one
                for s in fact["expression"]["samples"]:
                    s["value"] += 1
                kept.append(fact)
            elif fact["kind"] == "returns-constant":
                kept.append({"kind": "returns-expression", "expression": {"text": "arg0 + 1", "samples": [
                    {"inputs": {"arg0": 3, "arg1": 5}, "value": 4}, {"inputs": {"arg0": 10, "arg1": 2}, "value": 11}]}})
                kept.append({"kind": "return-depends-on-call", "callee": "foundry_recv"})
            elif fact["kind"] == "call-argument-address-of-local":
                kept.append(dict(fact, register="x2", index=0))   # x2 is (arg0 + 73), not a local
        fn["facts"] = kept
    json.dump(m, open(os.path.join(dst, "case.json"), "w"), indent=1)

    root = os.path.join(swift, "swift-enum")
    done = set()
    for name in sorted(os.listdir(root)):
        with open(os.path.join(root, name, "case.json")) as f:
            probe = json.load(f)
        op = probe["parameters"].get("op")
        if op not in ("return", "pass") or op in done:
            continue
        done.add(op)
        dst, m = copy_case(os.path.join(root, name), "selftest-tampered-swift", ["O2"])
        names = [c[0] for c in m["enums"]["Kind"]["cases"]]
        for fn in m["functions"]:
            kept = []
            for fact in fn["facts"]:
                if fact["kind"] in ("returns-enum-case", "passes-enum-case"):
                    other = next(n for n in names if n != fact["case"])
                    kept.append(dict(fact, case=other, tag=names.index(other)))   # the wrong case
                elif fact["kind"] == "enum-cases-only":
                    kept.append(dict(fact, allowed=[]))                           # no case may be named
            fn["facts"] = kept
        json.dump(m, open(os.path.join(dst, "case.json"), "w"), indent=1)
    print("wrote selftest/selftest-tampered-objc and selftest/selftest-tampered-swift")


if __name__ == "__main__":
    main()
