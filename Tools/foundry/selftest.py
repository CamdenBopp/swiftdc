#!/usr/bin/env python3
"""selftest.py: prove the generator's confirmations are not vacuous.

Each mutation makes the generator claim something false about its own
source, or emit source that does not compile. The run passes only when
every mutation is reported as a generator bug and the unmutated case is
clean. Usage: python3 selftest.py <scratch-dir>
"""
import copy, os, shutil, sys
import foundry_gen as g

out = sys.argv[1]
shutil.rmtree(out, ignore_errors=True)
VARIANTS = ["O0", "O2", "O2.stripped"]


def attempt(fam, params, mutate=None, index=0):
    orig = fam.build

    def build(p, r, samples):
        b = orig(p, r, samples)
        return mutate(copy.deepcopy(b)) if mutate else b
    fam.build = build
    try:
        g.make_case(fam, 99, index, params, out, VARIANTS, {"compiled": 0, "cached": 0}, [])
        return None
    except g.GeneratorBug as e:
        return str(e).splitlines()[0]
    finally:
        del fam.build


def bump(kind, sub="expression"):
    def m(b):
        hit = False
        for fn in b["functions"]:
            for f in fn["facts"]:
                if f["kind"] == kind and sub in f:
                    for s in f[sub]["samples"]:
                        s["value"] += 1
                    hit = True
        assert hit, kind
        return b
    return m


def set_key(kind, key, value):
    def m(b):
        hit = False
        for fn in b["functions"]:
            for f in fn["facts"]:
                if f["kind"] == kind:
                    f[key] = value
                    hit = True
        assert hit, kind
        return b
    return m


def swap_trace(kind, trace):
    return set_key(kind, "_trace", trace)


def break_source(b):
    b["source"].insert(1, "    long unused_local = 1;")
    return b


def add_call(b):
    b["functions"][0]["facts"].append({"kind": "calls", "callee": "foundry_drain"})
    return b


def forbid_used(b):
    b["functions"][0]["facts"].append({"kind": "must-not-contain", "text": "foundry_take_ptr"})
    return b


esc = g.FAMILIES["objc-local-escape"]
blk = g.FAMILIES["objc-blocks"]
E1 = dict(value="long-arith", callee="c-function", position="second", arith="addmul",
          after="reload", neighbors="none", nargs="1", arc="off")
E2 = dict(E1, after="discard-expr")
E3 = dict(E1, after="discard-const")
B1 = dict(storage="stack", captures="scalar", arguments="integer", returns="scalar",
          invocation="method", arc="on")

tests = [
    ("clean local-escape case", esc, E1, None, False),
    ("clean blocks case", blk, B1, None, False),
    ("call-argument value off by one", esc, E1, bump("call-argument"), True),
    ("stored-before-call value off by one", esc, E1, bump("stored-before-call"), True),
    ("address-of-local read from a non-pointer field", esc, E1,
     swap_trace("call-argument-address-of-local", (6, "k")), True),
    ("return-depends-on-call whose forwarded value IS returned", esc, E2,
     lambda b: (b["functions"][0]["facts"].append(
         {"kind": "return-depends-on-call", "callee": "foundry_tagged_ptr",
          "not_expression": next(f["expression"] for f in b["functions"][0]["facts"]
                                 if f["kind"] == "returns-expression")}), b)[1], True),
    ("returns-expression off by one", esc, E2, bump("returns-expression"), True),
    ("returns-constant wrong", esc, E3, set_key("returns-constant", "value", -1), True),
    ("must-not-contain of a callee that is called", esc, dict(E1, position="first"), forbid_used, True),
    ("block-literal with the wrong storage", blk, B1, set_key("block-literal", "storage", "heap"), True),
    ("block invoke call-argument off by one", blk, B1, bump("call-argument"), True),
    ("source that does not compile", esc, E1, break_source, True),
]
failed = 0
for i, (name, fam, params, mutate, want_bug) in enumerate(tests):
    got = attempt(fam, params, mutate, i)
    ok = (got is not None) == want_bug
    failed += not ok
    print("%s  %s%s" % ("ok  " if ok else "FAIL", name, (": " + got[:110]) if got else ""))

# A `calls` fact the binary does not satisfy is not a bug: it is dropped,
# with a note, and never reaches the manifest.
log = []
orig = esc.build
esc.build = lambda p, r, s: add_call(orig(p, r, s))
g.make_case(esc, 99, 50, E1, out, VARIANTS, {"compiled": 0, "cached": 0}, log)
del esc.build
import json
m = json.load(open(os.path.join(out, "objc-local-escape", "objc-local-escape-99-50", "case.json")))
dropped = not any(f.get("callee") == "foundry_drain" for f in m["functions"][0]["facts"])
print("%s  unconfirmed calls fact dropped with a note: %s" % ("ok  " if dropped and log else "FAIL", log[-1:]))
failed += not (dropped and log)
print("%d failed" % failed)
sys.exit(1 if failed else 0)
