#!/usr/bin/env python3
"""digest.py <out> <family> [indices...]: print each case's source beside
the swiftdc render of its manifest functions at every variant, for reading.
Identical renders at several variants are printed once."""
import json, os, re, sys
out, fam = sys.argv[1], sys.argv[2]
want = set(sys.argv[3:])
def blocks(text):
    res, cur, name = {}, [], None
    for line in text.splitlines():
        m = re.match(r"^(\S.*) \{$", line)
        if m and name is None:
            name, cur = m.group(1), [line]
        elif name is not None:
            cur.append(line)
            if line == "}":
                res[name] = "\n".join(cur); name = None
    return res
d = os.path.join(out, fam)
for case in sorted(os.listdir(d), key=lambda s: (len(s), s)):
    if want and case.rsplit("-", 1)[1] not in want: continue
    m = json.load(open(os.path.join(d, case, "case.json")))
    print("=" * 30, case)
    print("".join(open(os.path.join(d, case, "src/case.m")).readlines()[1:]).strip())
    for fn in m["functions"]:
        seen = {}
        for v in m["variants"]:
            vn = v["name"]
            if vn not in fn["addresses"]: continue
            b = blocks(open(os.path.join(out, "_renders", fam, case, vn + ".structured.txt")).read())
            body = b.get(fn["symbol"]) or b.get("sub_" + fn["addresses"][vn][2:])
            if body is None:
                body = "<<NO RENDER>>"
            body = re.sub(r"^\S+ \{", "{", body)
            seen.setdefault(body, []).append(vn)
        for body, vs in seen.items():
            print("--- %s @ %s" % (fn["symbol"], ",".join(vs)))
            print(body)
