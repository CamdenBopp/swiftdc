#!/usr/bin/env python3
"""foundry_gen_swift.py: seeded Swift fixture families for swiftdc.

Subcommands:
  gen     generate case directories, compile every variant, write case.json
  render  render every variant with a swiftdc binary, report exits and empties
  scan    triage the renders against the manifests (a reading aid, not the checker)

Python 3 standard library only. Compiles run one at a time under nice.
See README.md for the manifest fields and fact kinds.
"""
import argparse
import hashlib
import itertools
import json
import os
import random
import re
import shutil
import subprocess
import sys

GEN_VERSION = "1"
SCHEMA = 1
MASK = (1 << 64) - 1
BASE_VARIANTS = [("O0", "-Onone"), ("O2", "-O"), ("Os", "-Osize")]

# ---------------------------------------------------------------- utilities


def s64(v):
    v &= MASK
    return v - (1 << 64) if v >> 63 else v


def run_cmd(cmd, cwd=None, nice=False, timeout=600, stdin=None):
    if nice:
        cmd = ["nice", "-n", "15"] + list(cmd)
    p = subprocess.run(cmd, cwd=cwd, input=stdin, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout, p.stderr


_toolchain = None


def toolchain_id():
    global _toolchain
    if _toolchain is None:
        rc, out, err = run_cmd(["xcrun", "swiftc", "--version"])
        _toolchain = (out + err).strip()
    return _toolchain


def sha(data):
    if isinstance(data, str):
        data = data.encode()
    return hashlib.sha256(data).hexdigest()


def write_if_changed(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        with open(path) as f:
            if f.read() == text:
                return
    with open(path, "w") as f:
        f.write(text)


# ---------------------------------------------------------------- all-pairs


def all_combos(space):
    keys = list(space)
    for values in itertools.product(*(space[k] for k in keys)):
        yield dict(zip(keys, values))


def pairs_of(combo, keys):
    return [((keys[i], combo[keys[i]]), (keys[j], combo[keys[j]]))
            for i in range(len(keys)) for j in range(i + 1, len(keys))]


def pairwise_select(valid, keys, rng):
    """Greedy all-pairs over the VALID combinations: every pair of values that
    some valid combination contains is covered by a selected one."""
    uncovered = set()
    for _, c in valid:
        uncovered.update(pairs_of(c, keys))
    order = list(valid)
    rng.shuffle(order)
    cached = [(idx, c, pairs_of(c, keys)) for idx, c in order]
    chosen = []
    while uncovered:
        best, best_n = None, 0
        for item in cached:
            n = sum(1 for p in item[2] if p in uncovered)
            if n > best_n:
                best, best_n = item, n
        chosen.append((best[0], best[1]))
        uncovered.difference_update(best[2])
    return chosen


# ---------------------------------------------------------------- binary evidence


class Image:
    """Symbols and disassembly of one unstripped variant."""

    def __init__(self, path):
        self.path = path
        rc, out, err = run_cmd(["xcrun", "nm", "-n", path])
        if rc != 0:
            raise RuntimeError("nm failed: " + err)
        self.symbols = {}
        for line in out.splitlines():
            m = re.match(r"^([0-9a-f]{16}) (\S) (\S+)$", line)
            if m:
                self.symbols[m.group(3)] = (int(m.group(1), 16), m.group(2))
        rc, out, err = run_cmd(["xcrun", "llvm-objdump", "-d", "--no-show-raw-insn", path])
        if rc != 0:
            raise RuntimeError("objdump failed: " + err)
        self.blocks = {}
        cur = None
        for line in out.splitlines():
            m = re.match(r"^[0-9a-f]+ <(.+)>:$", line)
            if m:
                cur = self.blocks.setdefault(m.group(1), [])
                continue
            m = re.match(r"^\s*([0-9a-f]+):\s+(\S+)\s*(.*)$", line)
            if m and cur is not None:
                cur.append((int(m.group(1), 16), m.group(2), m.group(3).split(";")[0].strip()))
        self._demangled = None

    def demangled(self):
        if self._demangled is None:
            names = sorted(self.symbols)
            rc, out, err = run_cmd(["xcrun", "swift-demangle"], stdin="\n".join(names) + "\n")
            self._demangled = dict(zip(names, out.splitlines()))
        return self._demangled

    def text_hash(self):
        return text_hash(self.path)


def text_hash(path):
    rc, out, err = run_cmd(["xcrun", "otool", "-t", "-X", path])
    return sha("\n".join(l for l in out.splitlines() if not l.endswith(":")))


def split_ops(s):
    out, depth, cur = [], 0, ""
    for ch in s:
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
        if ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def regnum(op):
    m = re.fullmatch(r"[wx](\d+)", op)
    return int(m.group(1)) if m else None


NO_DEST = re.compile(r"^(str|stur|stp|cmp|cmn|tst|ccmp|ccmn|b|b\..*|cb.*|tb.*|ret|br|nop|bti|pac.*|aut.*|brk|prfm)")


def with_consts(insns):
    """Yield (insn, operands, constants-before): the register constants a
    linear scan knows before the instruction. A scan, not a dataflow proof:
    it is evidence that the operation is present, and the manifest says so."""
    consts = {}
    for ins in insns:
        ops = split_ops(ins[2])
        yield ins, ops, dict(consts)
        m = ins[1]
        if m in ("bl", "blr"):
            for r in range(19):
                consts.pop(r, None)
            continue
        if not ops:
            continue
        if m == "mov" and len(ops) == 2 and regnum(ops[0]) is not None:
            r = regnum(ops[0])
            if ops[1].startswith("#"):
                try:
                    consts[r] = int(ops[1][1:], 0)
                    continue
                except ValueError:
                    pass
            if ops[1] in ("wzr", "xzr"):
                consts[r] = 0
                continue
            consts.pop(r, None)
            continue
        if NO_DEST.match(m) and not m.startswith(("ldp",)):
            continue
        if m == "ldp" and len(ops) >= 2:
            for o in ops[:2]:
                if regnum(o) is not None:
                    consts.pop(regnum(o), None)
            continue
        if regnum(ops[0]) is not None:
            consts.pop(regnum(ops[0]), None)


def same(const, tag, width):
    """The constant is the tag in `width` bytes: -Onone writes tag 128 of a
    one-byte enum as `mov w0, #-0x80`."""
    return const is not None and (const - tag) % (1 << (8 * width)) == 0


def show(ins):
    return "%x: %s %s" % (ins[0], ins[1], ins[2])


def ev_store(insns, tag, width):
    """A byte (or half) store whose source register holds the tag constant."""
    names = ("strb", "sturb") if width == 1 else ("strh", "sturh")
    for ins, ops, consts in with_consts(insns):
        if ins[1] in names and ops:
            if (ops[0] == "wzr" and tag == 0) or same(consts.get(regnum(ops[0])), tag, width):
                return show(ins)
    return None


def ev_any_store(insns, width):
    names = ("strb", "sturb") if width == 1 else ("strh", "sturh")
    for ins in insns:
        if ins[1] in names:
            return show(ins)
    return None


def ev_compare(insns, tag, order):
    """`cmp reg, #tag`; a test against zero for tag 0. For `<` against tag k
    the compiler may write `cmp #k; lo` or `cmp #(k-1); ls`."""
    want = {tag} | ({tag - 1} if order else set())
    for ins in insns:
        ops = split_ops(ins[2])
        if ins[1] == "cmp" and len(ops) == 2 and ops[1].startswith("#"):
            try:
                if int(ops[1][1:], 0) in want:
                    return show(ins)
            except ValueError:
                pass
        if tag == 0 and not order and ins[1] in ("cbz", "cbnz"):
            return show(ins)
    return None


def ev_call(insns, callee, arg0=None, width=1):
    for ins, ops, consts in with_consts(insns):
        if ins[1] in ("bl", "b") and ins[2].endswith("<%s>" % callee):
            if arg0 is None or same(consts.get(0), arg0, width):
                return show(ins)
    return None


def ev_mentions(insns, text):
    for ins in insns:
        if text in ins[2]:
            return show(ins)
    return None


def ev_return(insns, tag, width):
    for ins, ops, consts in with_consts(insns):
        if ins[1] == "ret" and same(consts.get(0), tag, width):
            return show(ins)
    return None


# ---------------------------------------------------------------- names

CONS, VOW = "bdfgklmnprstvz", "aeiou"
RESERVED = {"defer", "super", "repeat", "never"}


def make_names(rng, n, taken=()):
    names, seen = [], set(taken) | RESERVED
    while len(names) < n:
        w = "".join(rng.choice(CONS if i % 2 == 0 else VOW) for i in range(5))
        if w not in seen:
            seen.add(w)
            names.append(w)
    return names


# ---------------------------------------------------------------- family: swift-enum

ENUM_SPACE = {
    "cases": [2, 3, 7, 256, 257, 300],
    "raw": ["none", "int-offset", "int-scrambled", "string"],
    "storage": ["class-field", "struct-field", "arg-class-field", "global"],
    "op": ["store", "select-store", "eq", "match", "order", "pass", "return"],
    "pick": ["first", "mid", "last"],
    "control": ["none", "optional", "payload", "byte"],
    "layout": ["enum-first", "after-int", "after-byte"],
}


def enum_invalid(p):
    """Why a combination cannot be generated, or None."""
    # Swift synthesizes Comparable only for an enum without a raw type, and a
    # hand-written `<` over rawValue would compare raw values, not tags.
    if p["op"] == "order" and p["raw"] != "none":
        return "order needs a synthesized Comparable, which a raw-valued enum cannot have"
    # `x < .first` is false for every x: the compiler folds the compare away,
    # so there is no operation to state a fact about.
    if p["op"] == "order" and p["pick"] == "first":
        return "`< first case` is constant false"
    # Two cases have no middle case distinct from the first and the last.
    if p["cases"] == 2 and p["pick"] == "mid":
        return "a 2-case enum has no middle case"
    # A global has no neighbouring fields, so only one layout is meaningful.
    if p["storage"] == "global" and p["layout"] != "enum-first":
        return "a global has no field layout"
    return None


def gen_enum(seed, index, p, mod):
    rng = random.Random("%s/swift-enum/%d/%d" % (GEN_VERSION, seed, index))
    n = p["cases"]
    width = 1 if n <= 256 else 2
    names = make_names(rng, n)
    raw = p["raw"]
    if raw == "int-offset":
        raws = [i + 1 for i in range(n)]
    elif raw == "int-scrambled":
        # a derangement of 0..<n: every raw value is the TAG of another case
        while True:
            raws = list(range(n))
            rng.shuffle(raws)
            if all(r != i for i, r in enumerate(raws)):
                break
    elif raw == "string":
        raws = list(names)
    else:
        raws = [None] * n
    xi = {"first": 0, "mid": n // 2, "last": n - 1}[p["pick"]]
    yi = rng.choice([i for i in range(n) if i != xi])
    interesting = []
    for i in (xi, yi, 0, n - 1):
        if i not in interesting:
            interesting.append(i)
    X, Y = names[xi], names[yi]
    int_raw = raw.startswith("int")

    def code_of(i):  # what code(_:) returns for case i
        return raws[i] * 2 + 1 if int_raw else 100 + interesting.index(i)

    def pick_of(a):  # which case pick(_:) returns
        return interesting[a] if 0 <= a < len(interesting) - 1 else interesting[-1]

    storage, op, control, layout = p["storage"], p["op"], p["control"], p["layout"]
    uint = "UInt8" if width == 1 else "UInt16"
    pay_names = make_names(rng, 3, names) if control == "payload" else []

    fields = []
    if layout == "after-int":
        fields.append(("count", "Int", "0"))
    elif layout == "after-byte":
        fields.append(("flag", "UInt8", "0"))
    fields.append(("e", "Kind", "." + names[0]))
    if control == "optional":
        fields.append(("maybe", "Kind?", "nil"))
    elif control == "payload":
        fields.append(("pay", "Pay", ".box(0)"))
    elif control == "byte":
        fields.append(("num", uint, "0"))
    fields.append(("tail", "Int", "0"))

    def L(f):
        return {"class-field": f, "struct-field": f, "arg-class-field": "s." + f, "global": "g_" + f}[storage]

    def target(f):
        return {"class-field": "self." + f, "struct-field": "self." + f,
                "arg-class-field": "s." + f, "global": "g_" + f}[storage]

    members, frees, funcs = [], [], {}

    def fn(name, params, ret, body, writes, comment):
        """Emit a function in the storage's context."""
        sig_ret = (" -> " + ret) if ret else ""
        if storage in ("class-field", "struct-field"):
            mut = "mutating " if (storage == "struct-field" and writes) else ""
            members.append("    // %s\n    @inline(never) public %sfunc %s(%s)%s { %s }" % (comment, mut, name, params, sig_ret, body))
        elif storage == "arg-class-field":
            ps = "_ s: Ship" + (", " + params if params else "")
            frees.append("// %s\n@inline(never) public func %s(%s)%s { %s }" % (comment, name, ps, sig_ret, body))
        else:
            frees.append("// %s\n@inline(never) public func %s(%s)%s { %s }" % (comment, name, params, sig_ret, body))

    def case_ref(i):
        return {"enum": "Kind", "case": names[i], "tag": i, "raw": raws[i]}

    def only(*idx):
        return {"kind": "enum-cases-only", "enum": "Kind", "allowed": sorted({names[i] for i in idx})}

    helpers = []
    # pick: an opaque source of cases for the executable oracle
    arms = "".join(" case %d: return .%s;" % (a, names[interesting[a]]) for a in range(len(interesting) - 1))
    helpers.append("// TRUE: " + ", ".join("%d -> .%s" % (a, names[pick_of(a)]) for a in range(len(interesting))) + " (default)\n"
                   "@inline(never) public func pick(_ i: Int) -> Kind { switch i {%s default: return .%s } }" % (arms, names[interesting[-1]]))
    funcs["pick"] = {"facts": [only(*interesting)]}
    if int_raw:
        helpers.append("@inline(never) public func code(_ k: Kind) -> Int { k.rawValue &* 2 &+ 1 }")
        funcs["code"] = {"facts": []}
    else:
        arms = "".join(" case .%s: return %d;" % (names[i], code_of(i)) for i in interesting)
        dflt = "" if len(interesting) == n else " default: return -1"
        helpers.append("@inline(never) public func code(_ k: Kind) -> Int { switch k {%s%s } }" % (arms, dflt))
        # No enum-cases-only here: a switch over Kind lowers to range tests
        # (`cmp w8, #127; b.gt`), and a render may truthfully name the case
        # at the boundary although the source never does.
        funcs["code"] = {"facts": []}

    pf = {"facts": []}
    funcs["primary"] = pf
    tgt = target("e")
    if op == "store":
        fn("primary", "", "", "%s = .%s" % (L("e"), X), True, "TRUE: %s = .%s (tag %d)" % (tgt, X, xi))
        pf["facts"] += [dict(case_ref(xi), kind="stores-enum-case", target=tgt, field="e", width=width), only(xi)]
    elif op == "select-store":
        fn("primary", "_ c: Bool", "", "%s = c ? .%s : .%s" % (L("e"), X, Y), True,
           "TRUE: %s = c ? .%s (tag %d) : .%s (tag %d)" % (tgt, X, xi, Y, yi))
        pf["facts"] += [{"kind": "stores-enum-select", "enum": "Kind", "target": tgt, "field": "e", "width": width,
                         "condition": "c", "then": case_ref(xi), "else": case_ref(yi)}, only(xi, yi)]
    elif op in ("eq", "match", "order"):
        if op == "eq":
            body, sym = "%s == .%s" % (L("e"), X), "=="
        elif op == "match":
            body, sym = "if case .%s = %s { return true }; return false" % (X, L("e")), "=="
        else:
            body, sym = "%s < .%s" % (L("e"), X), "<"
        fn("primary", "", "Bool", body, False, "TRUE: %s %s .%s (tag %d)" % (tgt, sym, X, xi))
        pf["facts"].append(dict(case_ref(xi), kind="compares-enum-case", op=sym, subject=tgt, field="e",
                                form={"eq": "operator", "match": "pattern", "order": "operator"}[op]))
        # `==` on a raw-valued enum compares rawValue: the inlined getter may
        # legitimately name every case, so the function is not limited to X.
        if op == "order":
            # `e < X` is `e <= (the case before X)`, and `e == first` when X
            # is the second case: the compiler picks, and a render in either
            # form is true. So the function is not limited to naming X.
            pf["facts"][-1]["also-true"] = dict(case_ref(xi - 1), op="<=")
        elif op != "eq" or raw == "none":
            pf["facts"].append(only(xi))
    elif op == "pass":
        helpers.append("nonisolated(unsafe) public var g_flip = false\n"
                       "// opaque: returns its argument unless g_flip. TRUE: g_flip ? .%s : k\n"
                       "@inline(never) public func echo(_ k: Kind) -> Kind { g_flip ? .%s : k }" % (Y, Y))
        funcs["echo"] = {"facts": [only(yi)]}
        fn("primary", "", "", "%s = echo(.%s)" % (L("e"), X), True, "TRUE: %s = echo(.%s) (argument tag %d)" % (tgt, X, xi))
        pf["facts"] += [{"kind": "calls", "callee": "@echo"},
                        dict(case_ref(xi), kind="passes-enum-case", callee="@echo", argument=0, width=width), only(xi)]
    elif op == "return":
        helpers.append("// TRUE: return .%s (tag %d)\n@inline(never) public func make() -> Kind { .%s }" % (X, xi, X))
        funcs["make"] = {"facts": [dict(case_ref(xi), kind="returns-enum-case", width=width), only(xi)]}
        fn("primary", "", "", "%s = make()" % L("e"), True, "TRUE: %s = make(), which returns .%s" % (tgt, X))
        pf["facts"] += [{"kind": "calls", "callee": "@make"}, only()]

    nil_bits = None
    if control == "optional":
        fn("control0", "", "", "%s = .%s" % (L("maybe"), X), True, "control: Optional<Kind>.some(.%s), not a Kind store" % X)
        fn("control1", "", "", "%s = nil" % L("maybe"), True, "control: Optional<Kind>.none. No case of Kind is stored")
        funcs["control0"] = {"facts": [{"kind": "stores-optional-enum", "enum": "Kind", "target": target("maybe"),
                                        "payload": case_ref(xi)}, only(xi)]}
        funcs["control1"] = {"facts": [{"kind": "stores-optional-enum", "enum": "Kind", "target": target("maybe"),
                                        "payload": None}, only()]}
    elif control == "payload":
        fn("control0", "", "", "%s = .%s" % (L("pay"), pay_names[1]), True,
           "control: Pay.%s is declaration index 2 but empty-case index 1 (box comes first)" % pay_names[1])
        fn("control1", "", "", "%s = .box(%d)" % (L("pay"), xi), True, "control: a payload equal to .%s's tag stays a number" % X)
        payonly = {"kind": "enum-cases-only", "enum": "Pay", "allowed": [pay_names[1]]}
        funcs["control0"] = {"facts": [payonly, only()]}
        funcs["control1"] = {"facts": [{"kind": "enum-cases-only", "enum": "Pay", "allowed": ["box"]}, only()]}
    elif control == "byte":
        fn("control0", "", "", "%s = %d" % (L("num"), xi), True, "control: a %s holding .%s's tag stays %d" % (uint, X, xi))
        funcs["control0"] = {"facts": [{"kind": "stores-constant", "target": target("num"), "value": xi, "width": width}, only()]}

    # ---- executable oracle
    if storage in ("class-field", "arg-class-field"):
        new, obj = "let s = Ship(); ", "s."
        call = (lambda a: "s.primary(%s)" % a) if storage == "class-field" else (lambda a: "primary(s%s)" % (", " + a if a else ""))
    elif storage == "struct-field":
        new, obj = "var s = Boat(); ", "s."
        call = lambda a: "s.primary(%s)" % a
    else:
        new, obj = "", "g_"
        call = lambda a: "primary(%s)" % a
    runs = {}
    domain = list(range(len(interesting) + 1))
    cd = ['@_cdecl("run_bits") public func runBits(_ i: Int) -> Int { Int(unsafeBitCast(pick(i), to: %s.self)) }' % uint]
    runs["run_bits"] = [([a], pick_of(a)) for a in domain]
    cd.append('@_cdecl("run_roundtrip") public func runRoundtrip(_ i: Int) -> Int { %s%se = pick(i); return code(%se) }' % (new, obj, obj))
    runs["run_roundtrip"] = [([a], code_of(pick_of(a))) for a in domain]
    if op == "store":
        body, exp = "%se = pick(i); %s; return code(%se)" % (obj, call(""), obj), lambda a: code_of(xi)
    elif op == "select-store":
        body, exp = "%s; return code(%se)" % (call("i & 1 == 1"), obj), lambda a: code_of(xi if a & 1 else yi)
    elif op in ("eq", "match"):
        body, exp = "%se = pick(i); return %s ? 1 : 0" % (obj, call("")), lambda a: int(pick_of(a) == xi)
    elif op == "order":
        body, exp = "%se = pick(i); return %s ? 1 : 0" % (obj, call("")), lambda a: int(pick_of(a) < xi)
    else:
        body, exp = "%se = pick(i); %s; return code(%se)" % (obj, call(""), obj), lambda a: code_of(xi)
    cd.append('@_cdecl("run_primary") public func runPrimary(_ i: Int) -> Int { %s%s }' % (new, body))
    runs["run_primary"] = [([a], exp(a)) for a in domain]
    if control == "optional":
        cd.append('@_cdecl("run_nilbits") public func runNilbits() -> Int { Int(unsafeBitCast(Optional<Kind>.none, to: %s.self)) }'
                  % ("UInt8" if n < 256 else "UInt16"))
        runs["run_nilbits"] = [([], None)]  # observed, not modelled

    # ---- source text
    out = ["// %s: generated by foundry_gen_swift.py v%s. Do not edit." % (mod, GEN_VERSION),
           "// parameters: " + ", ".join("%s=%s" % kv for kv in p.items()),
           "// A no-payload enum's stored value is its case's TAG (declaration index), not its raw value.",
           "// Kind: %d cases, %d-byte tag. The cases this file names:" % (n, width)]
    for i in interesting:
        out.append("//   .%s tag %d%s" % (names[i], i, "" if raws[i] is None else " raw %r" % (raws[i],)))
    out.append("")
    conf = {"none": "", "int-offset": ": Int", "int-scrambled": ": Int", "string": ": String"}[raw]
    if op == "order":
        conf = ": Comparable"
    out.append("public enum Kind%s {" % conf)
    for start in range(0, n, 8):
        chunk = []
        for i in range(start, min(n, start + 8)):
            if raw == "int-offset":
                chunk.append(names[i] + (" = 1" if i == 0 else ""))
            elif raw == "int-scrambled":
                chunk.append("%s = %d" % (names[i], raws[i]))
            else:
                chunk.append(names[i])
        out.append("    case " + ", ".join(chunk))
    out.append("}")
    if control == "payload":
        out.append("// single-payload control: the empty cases are numbered after the payload case")
        out.append("public enum Pay { case box(Int); case %s }" % ", ".join(pay_names))
    out.append("")
    decl = "\n".join("    public var %s: %s = %s" % f for f in fields)
    if storage in ("class-field", "arg-class-field"):
        out.append("public final class Ship {\n%s\n    public init() {}" % decl)
        out += members if storage == "class-field" else []
        out.append("}")
    elif storage == "struct-field":
        out.append("public struct Boat {\n%s\n    public init() {}" % decl)
        out += members
        out.append("}")
    else:
        for f in fields:
            out.append("nonisolated(unsafe) public var g_%s: %s = %s" % f)
    out.append("")
    out += helpers + frees
    out.append("")
    out += cd
    text = "\n".join(out) + "\n"

    owner = {"class-field": "Ship", "struct-field": "Boat"}.get(storage)
    spec = {
        "sources": {"src/case.swift": text},
        "funcs": funcs, "runs": runs, "owner": owner, "owned": ("primary", "control0", "control1"),
        "extra": {"enums": {"Kind": {"size": width, "raw-type": {"none": None, "string": "String"}.get(raw, "Int"),
                                     "cases": [[names[i], i, raws[i]] for i in range(n)]}}},
        "width": width,
    }
    if control == "payload":
        spec["extra"]["enums"]["Pay"] = {"size": 9, "raw-type": None, "single-payload": True,
                                         "cases": [["box", 0, None]] + [[pn, i + 1, None] for i, pn in enumerate(pay_names)]}
    return spec


def enum_evidence(fact, insns, img, sym_of):
    """Instruction evidence for one fact in one variant, or None."""
    k = fact["kind"]
    if k == "stores-enum-case":
        return ev_store(insns, fact["tag"], fact["width"])
    if k == "stores-enum-select":
        return ev_any_store(insns, fact["width"])
    if k == "compares-enum-case":
        return ev_compare(insns, fact["tag"], fact["op"] == "<")
    if k == "calls":
        return ev_call(insns, fact["callee"])
    if k == "passes-enum-case":
        return ev_call(insns, fact["callee"], fact["tag"], fact["width"])
    if k == "returns-enum-case":
        return ev_return(insns, fact["tag"], fact["width"])
    if k == "stores-constant":
        return ev_store(insns, fact["value"], fact["width"])
    return "source"  # enum-cases-only, stores-optional-enum: true of the source text


# ---------------------------------------------------------------- family: swift-async

ASYNC_SPACE = {
    "awaits": [0, 1, 2, 3],
    "shape": ["straight", "branch", "loop"],
    "throws": ["no", "yes"],
    "isolation": ["nonisolated", "actor"],
    "live": ["none", "int", "object"],
    "callee": ["swift", "objc", "mixed"],
}


def async_invalid(p):
    if p["awaits"] == 0:
        # With no await there is nothing to put in a branch or a loop, nothing
        # for a value to be live across, and no callee to choose.
        if p["shape"] != "straight" or p["live"] != "none" or p["callee"] != "swift":
            return "no await: shape, live and callee have nothing to vary"
    # Mixing a Swift and an Objective-C callee takes two await sites.
    if p["callee"] == "mixed" and p["awaits"] < 2:
        return "a mixed callee needs two awaits"
    # A counted loop keeps its counter and bound live across the await, so
    # "no value live across an await" cannot be honoured.
    if p["shape"] == "loop" and p["live"] == "none":
        return "a loop around an await always keeps its counter live"
    return None


OC_H = """// generated by foundry_gen_swift.py. An Objective-C class with completion-handler
// methods, which Swift imports as `async` (and `async throws` with an NSError).
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface FDYWorker : NSObject
// completes on a global queue with x * 3 + 2
- (void)computeWith:(NSInteger)x completionHandler:(void (^)(NSInteger))completionHandler;
// completes with x * 3 + 2, or with an error when x < 0
- (void)fetchWith:(NSInteger)x completionHandler:(void (^)(NSInteger, NSError * _Nullable))completionHandler;
@end
NS_ASSUME_NONNULL_END
"""

OC_M = """// generated by foundry_gen_swift.py
#import "oc.h"
@implementation FDYWorker
- (void)computeWith:(NSInteger)x completionHandler:(void (^)(NSInteger))completionHandler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completionHandler(x * 3 + 2); });
}
- (void)fetchWith:(NSInteger)x completionHandler:(void (^)(NSInteger, NSError * _Nullable))completionHandler {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (x < 0) completionHandler(0, [NSError errorWithDomain:@"FDY" code:1 userInfo:nil]);
        else completionHandler(x * 3 + 2, nil);
    });
}
@end
"""


class Thrown(Exception):
    pass


def gen_async(seed, index, p, mod):
    k, shape, throws = p["awaits"], p["shape"], p["throws"] == "yes"
    actor, live = p["isolation"] == "actor", p["live"]
    kinds = []
    for j in range(k):
        kinds.append({"swift": "swift", "objc": "objc", "mixed": "swift" if j % 2 == 0 else "objc"}[p["callee"]])
    uses_swift, uses_objc = "swift" in kinds, "objc" in kinds
    leaf = "leafT" if throws else "leafA"
    sel = "fetchWith:completionHandler:" if throws else "computeWith:completionHandler:"
    tr = "try " if throws else ""

    def call(kind, arg):
        if kind == "swift":
            return "%sawait %s(%s)" % (tr, leaf, arg)
        return "%sawait w.%s(with: %s)" % (tr, "fetch" if throws else "compute", arg)

    def model_call(kind, v):
        if throws and v < 0:
            raise Thrown()
        return s64(v * 2 + 1) if kind == "swift" else s64(v * 3 + 2)

    body = []
    if live == "int":
        body.append("let keep = x &* 7 &+ 3        // live across every await")
    if live == "object":
        body.append("let box = Box(x &* 5 &+ 1)    // a reference live across every await")
    if uses_objc:
        body.append("let w = FDYWorker()")
    body.append("var acc = x")
    if k == 0 and throws:
        body.append("if x < 0 { throw Oops.neg }")
    for j in range(k):
        last = j == k - 1
        if last and shape == "branch":
            body.append("if x > 4 { acc = %s } else { acc = acc &+ 9 }" % call(kinds[j], "acc"))
        elif last and shape == "loop":
            body.append("var i = 0")
            body.append("while i < (x & 3) { acc = %s; i &+= 1 }" % call(kinds[j], "acc &+ i"))
        else:
            body.append("acc = %s" % call(kinds[j], "acc"))
    if k == 0:
        body.append("acc = acc &* 5 &+ 1")
    if actor:
        body.append("total &+= acc")
    ret = "acc" + (" &+ keep" if live == "int" else "") + (" &+ box.v" if live == "object" else "")
    body.append("return " + ret)

    def model(x):
        acc = x
        try:
            if k == 0 and throws and x < 0:
                raise Thrown()
            for j in range(k):
                last = j == k - 1
                if last and shape == "branch":
                    acc = model_call(kinds[j], acc) if x > 4 else s64(acc + 9)
                elif last and shape == "loop":
                    for i in range(x & 3):
                        acc = model_call(kinds[j], s64(acc + i))
                else:
                    acc = model_call(kinds[j], acc)
            if k == 0:
                acc = s64(acc * 5 + 1)
        except Thrown:
            return -777
        if live == "int":
            acc = s64(acc + x * 7 + 3)
        if live == "object":
            acc = s64(acc + x * 5 + 1)
        return acc

    sig = "(_ x: Int) async %s-> Int" % ("throws " if throws else "")
    out = ["// %s: generated by foundry_gen_swift.py v%s. Do not edit." % (mod, GEN_VERSION),
           "// parameters: " + ", ".join("%s=%s" % kv for kv in p.items()),
           "// f0 has %d await site(s) in its source%s." % (k, "" if shape == "straight" or k == 0 else ", the last in a " + shape),
           "import Foundation", ""]
    if throws:
        out.append("public enum Oops: Error { case neg }")
    if uses_swift:
        if throws:
            out.append("// TRUE: throws when x < 0, else one suspension and x * 2 + 1\n"
                       "@inline(never) public func leafT(_ x: Int) async throws -> Int { if x < 0 { throw Oops.neg }; await Task.yield(); return x &* 2 &+ 1 }")
        else:
            out.append("// TRUE: one suspension, then x * 2 + 1\n"
                       "@inline(never) public func leafA(_ x: Int) async -> Int { await Task.yield(); return x &* 2 &+ 1 }")
    if live == "object":
        out.append("public final class Box { public var v: Int; public init(_ v: Int) { self.v = v } }")
    out.append("")
    ind = "        " if actor else "    "
    fbody = "\n".join(ind + l for l in body)
    if actor:
        out.append("public actor Counter {\n    var total = 0\n    public init() {}\n"
                   "    @inline(never) public func f0%s {\n%s\n    }\n}" % (sig, fbody))
        invoke = "await Counter().f0(x)"
    else:
        out.append("@inline(never) public func f0%s {\n%s\n}" % (sig, fbody))
        invoke = "await f0(x)"
    out.append("")
    out.append("// The executable oracle: runs f0 to completion on the global executor.")
    out.append("final class Res: @unchecked Sendable { var v = 0 }")
    inner = ("do { r.v = try %s } catch { r.v = -777 }" % invoke) if throws else ("r.v = %s" % invoke)
    out.append('@_cdecl("run_f0") public func runF0(_ x: Int) -> Int {\n'
               "    let r = Res(); let sem = DispatchSemaphore(value: 0)\n"
               "    Task.detached { %s; sem.signal() }\n"
               "    sem.wait(); return r.v\n}" % inner)
    text = "\n".join(out) + "\n"

    facts = [{"kind": "source-awaits", "count": k, "shape": shape if k else "none"}]
    if not throws:
        # A function that is not `throws` and calls nothing that throws has no error exit.
        facts.append({"kind": "must-not-contain", "text": "throw"})
    if uses_swift:
        facts.append({"kind": "calls", "callee": "@" + leaf, "awaited": True})
    if uses_objc:
        facts.append({"kind": "calls", "callee": "objc_msgSend", "selector": sel, "awaited": True})
    funcs = {"f0": {"facts": facts, "async": True}}
    if uses_swift:
        lf = [{"kind": "source-awaits", "count": 1, "shape": "straight"}]
        if not throws:
            lf.append({"kind": "must-not-contain", "text": "throw"})
        funcs[leaf] = {"facts": lf, "async": True}
    args = [0, 1, 2, 3, 5, 6, 7, 40] + ([-1, -9] if throws else [])
    spec = {
        "sources": {"src/case.swift": text},
        "funcs": funcs, "runs": {"run_f0": [([a], model(a)) for a in args]},
        "owner": "Counter" if actor else None, "owned": ("f0",), "extra": {}, "objc": uses_objc,
    }
    if uses_objc:
        spec["sources"]["src/oc.h"] = OC_H
        spec["sources"]["src/oc.m"] = OC_M
    return spec


def sil_suspensions(sil_text, symbol):
    """Count the potential suspension points of one function in final SIL:
    each hop_to_executor, each apply of an @async callee and each
    await_async_continuation becomes one resume funclet after coroutine
    splitting."""
    name = symbol[1:] if symbol.startswith("_") else symbol
    m = re.search(r"^sil [^\n]*@%s : [^\n]*\{\n(.*?)^\} // end sil function" % re.escape(name), sil_text, re.S | re.M)
    if not m:
        return None
    hops = awaits = conts = 0
    for line in m.group(1).splitlines():
        code = line.split("//")[0]
        if re.search(r"\bhop_to_executor\b", code):
            hops += 1
        elif re.search(r"\b(try_)?apply\b", code) and not re.search(r"\bpartial_apply\b", code) and "@async" in code:
            awaits += 1
        elif re.search(r"\bawait_async_continuation\b", code):
            conts += 1
    return {"hop_to_executor": hops, "async-apply": awaits, "await_async_continuation": conts,
            "total": hops + awaits + conts}


# ---------------------------------------------------------------- build

FAMILIES = {
    "swift-enum": (ENUM_SPACE, enum_invalid, gen_enum, "En"),
    "swift-async": (ASYNC_SPACE, async_invalid, gen_async, "As"),
}


class Stats:
    def __init__(self):
        self.built = self.cached = 0
        self.failures = []      # generator bugs: compile failures, model mismatches
        self.dropped = []       # facts restricted or dropped for lack of evidence


def cached_build(out_root, case_dir, commands, products, stats):
    """Run `commands` (cwd = the case directory) unless a build of the same
    inputs is cached. The key covers the toolchain, the commands and the
    bytes of every source file."""
    h = hashlib.sha256()
    h.update(toolchain_id().encode())
    h.update(json.dumps(commands).encode())
    src = os.path.join(case_dir, "src")
    for name in sorted(os.listdir(src)):
        with open(os.path.join(src, name), "rb") as f:
            h.update(name.encode() + b"\0" + f.read() + b"\0")
    slot = os.path.join(out_root, ".cache", h.hexdigest())
    if all(os.path.exists(os.path.join(slot, os.path.basename(pr))) for pr in products):
        for pr in products:
            dst = os.path.join(case_dir, pr)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(os.path.join(slot, os.path.basename(pr)), dst)
        stats.cached += 1
        return True, ""
    for pr in products:
        os.makedirs(os.path.dirname(os.path.join(case_dir, pr)), exist_ok=True)
    for cmd in commands:
        rc, so, se = run_cmd(cmd, cwd=case_dir, nice=True)
        if rc != 0:
            return False, "%s\n%s%s" % (" ".join(cmd), so, se)
    os.makedirs(slot, exist_ok=True)
    for pr in products:
        shutil.copyfile(os.path.join(case_dir, pr), os.path.join(slot, os.path.basename(pr)))
    stats.built += 1
    return True, ""


RUNNER = r"""
import ctypes, json, sys
lib = ctypes.CDLL(sys.argv[1])
out = {}
for name, calls in json.loads(sys.argv[2]).items():
    f = getattr(lib, name); f.restype = ctypes.c_long
    res = []
    for args in calls:
        f.argtypes = [ctypes.c_long] * len(args)
        res.append(f(*args))
    out[name] = res
print(json.dumps(out))
"""


def observe(dylib, runs):
    """Call the @_cdecl functions in a child process (a trap must not take
    the generator down)."""
    req = {name: [a for a, _ in calls] for name, calls in runs.items()}
    try:
        rc, so, se = run_cmd([sys.executable, "-c", RUNNER, dylib, json.dumps(req)], timeout=120)
    except subprocess.TimeoutExpired:
        return None, "timeout"
    if rc != 0:
        return None, "exit %d: %s" % (rc, se.strip()[-300:])
    return json.loads(so), ""


def find_symbol(img, mod, owner, name):
    """The mangled symbol of a generated function, found by its demangled
    name in the unstripped image (never built by hand)."""
    path = "%s.%s%s(" % (mod, (owner + ".") if owner else "", name)
    hits = [s for s, d in img.demangled().items() if d.startswith(path) and img.symbols[s][1] in "Tt"]
    return hits[0] if len(hits) == 1 else None


def build_case(out_root, family, seed, index, params, stats, do_build=True):
    space, invalid, gen, prefix = FAMILIES[family]
    case_id = "%s-%d-%d" % (family, seed, index)
    mod = "%s%dx%d" % (prefix, seed, index)
    case_dir = os.path.join(out_root, family, case_id)
    spec = gen(seed, index, params, mod)
    for rel, text in spec["sources"].items():
        write_if_changed(os.path.join(case_dir, rel), text)
    objc = spec.get("objc", False)

    variants, sil_cmds = [], {}
    for vname, flag in BASE_VARIANTS:
        cmds = []
        swiftc = ["xcrun", "swiftc", "-parse-as-library", flag, "-module-name", mod]
        if objc:
            cmds.append(["xcrun", "clang", "-c", "-fobjc-arc", "-O1", "src/oc.m", "-o", "bin/oc.o"])
            swiftc += ["-import-objc-header", "src/oc.h"]
        sil_cmds[vname] = swiftc + ["-emit-sil", "src/case.swift", "-o", "bin/%s.sil" % vname]
        swiftc = swiftc + ["-emit-library", "src/case.swift"] + (["bin/oc.o"] if objc else []) + ["-o", "bin/%s.dylib" % vname]
        cmds.append(swiftc)
        variants.append({"name": vname, "language": "swift", "command": swiftc, "commands": cmds,
                         "product": "bin/%s.dylib" % vname})
        strip = ["xcrun", "strip", "-x", "-o", "bin/%s.stripped.dylib" % vname, "bin/%s.dylib" % vname]
        variants.append({"name": vname + ".stripped", "language": "swift", "command": swiftc,
                         "commands": cmds + [strip], "product": "bin/%s.stripped.dylib" % vname,
                         "stripped-from": vname})
    manifest = {"schema": SCHEMA, "generator": "foundry_gen_swift.py", "generator-version": GEN_VERSION,
                "toolchain": toolchain_id().splitlines()[0],
                "family": family, "seed": seed, "index": index, "module": mod, "parameters": params,
                "sources": sorted(spec["sources"]), "variants": variants}
    manifest.update(spec["extra"])
    if not do_build:
        return case_dir, manifest, spec

    ok_variants = []
    for v in variants:
        ok, err = cached_build(out_root, case_dir, v["commands"], [v["product"]], stats)
        if not ok:
            stats.failures.append("%s %s: COMPILE FAILED\n%s" % (case_id, v["name"], err))
        else:
            ok_variants.append(v["name"])
    junk = os.path.join(case_dir, "bin", "oc.o")
    if os.path.exists(junk):
        os.remove(junk)
    bases = [n for n, _ in BASE_VARIANTS if n in ok_variants]
    if not bases:
        return case_dir, None, spec
    images = {n: Image(os.path.join(case_dir, "bin", n + ".dylib")) for n in bases}
    # a stripped variant inherits its base's evidence only if its code is the same bytes
    same_text = {}
    for n in bases:
        sp = os.path.join(case_dir, "bin", n + ".stripped.dylib")
        same_text[n] = (n + ".stripped") in ok_variants and text_hash(sp) == images[n].text_hash()
        if not same_text[n]:
            stats.failures.append("%s %s.stripped: __text differs from %s" % (case_id, n, n))

    # ---- symbols
    first = images[bases[0]]
    syms = {}
    for name in spec["funcs"]:
        owner = spec["owner"] if name in spec["owned"] else None
        s = find_symbol(first, mod, owner, name)
        if s is None or any(s not in images[n].symbols for n in bases):
            stats.failures.append("%s: no unique symbol for %s in every variant" % (case_id, name))
            continue
        syms[name] = s

    # ---- executable oracle: every variant must agree with the generator's model
    observed = {}
    for n in bases:
        got, err = observe(images[n].path, spec["runs"])
        if got is None:
            stats.failures.append("%s %s: run failed: %s" % (case_id, n, err))
            continue
        observed[n] = got
        for name, calls in spec["runs"].items():
            for (args, want), have in zip(calls, got[name]):
                if want is not None and want != have:
                    stats.failures.append("%s %s: %s%r returned %d, the generator's model says %d"
                                          % (case_id, n, name, tuple(args), have, want))
    run_ok = len(observed) == len(bases) and all(observed[n] == observed[bases[0]] for n in bases)
    if observed and not run_ok:
        stats.failures.append("%s: run results differ between variants" % case_id)

    # ---- SIL suspension structure (async only)
    sil = {}
    if family == "swift-async":
        for n in bases:
            ok, err = cached_build(out_root, case_dir, [sil_cmds[n]], ["bin/%s.sil" % n], stats)
            silp = os.path.join(case_dir, "bin", n + ".sil")
            if ok:
                with open(silp) as f:
                    sil[n] = f.read()
                os.remove(silp)
            else:
                stats.failures.append("%s %s: -emit-sil failed\n%s" % (case_id, n, err))

    def expand(names):
        outv = []
        for n, _ in BASE_VARIANTS:
            if n in names:
                outv.append(n)
                if same_text.get(n):
                    outv.append(n + ".stripped")
        return outv

    functions = []
    for name, f in spec["funcs"].items():
        if name not in syms:
            continue
        sym = syms[name]
        entry = {"symbol": sym, "display": first.demangled()[sym],
                 "addresses": {n: "0x%x" % images[n].symbols[sym][0] for n in bases}, "facts": []}
        funclets = {}
        if f.get("async"):
            entry["async"] = True
            for n in bases:
                fl = sorted((a, s) for s, (a, t) in images[n].symbols.items()
                            if s.startswith(sym) and re.fullmatch(r"T[QY]\d*_", s[len(sym):]))
                funclets[n] = fl
            entry["funclets"] = {n: [{"symbol": s, "address": "0x%x" % a,
                                      "kind": "await" if s[len(sym):].startswith("TQ") else "suspend"} for a, s in funclets[n]]
                                 for n in bases}
        for fact in f["facts"]:
            fact = dict(fact)
            for key in ("callee",):
                if isinstance(fact.get(key), str) and fact[key].startswith("@"):
                    target = fact[key][1:]
                    if target not in syms:
                        fact = None
                        break
                    fact[key] = syms[target]
                    fact["callee-display"] = first.demangled()[syms[target]]
            if fact is None:
                continue
            evidence = {}
            for n in bases:
                insns = list(images[n].blocks.get(sym, []))
                for a, s in funclets.get(n, []):
                    insns += images[n].blocks.get(s, [])
                if family == "swift-enum":
                    ev = enum_evidence(fact, insns, images[n], syms)
                elif fact["kind"] == "calls" and "selector" in fact:
                    ev = ev_mentions(insns, fact["selector"])
                elif fact["kind"] == "calls":
                    ev = ev_call(insns, fact["callee"])
                else:
                    ev = "source"
                if ev:
                    evidence[n] = ev
            if not evidence:
                stats.dropped.append("%s %s: %s dropped, no instruction evidence at any variant" % (case_id, name, fact["kind"]))
                continue
            if len(evidence) < len(bases):
                stats.dropped.append("%s %s: %s restricted to %s" % (case_id, name, fact["kind"], ",".join(evidence)))
            if set(evidence.values()) != {"source"}:
                fact["evidence"] = evidence
                fact["variants"] = expand(evidence)
            else:
                fact["variants"] = expand(bases)
            entry["facts"].append(fact)
        if f.get("async"):
            # one suspension-count fact per distinct count; the count is the
            # number of resume funclets, and it must equal the SIL count
            by_count = {}
            sil_counts = {}
            for n in bases:
                c = len(funclets[n])
                sc = sil_suspensions(sil.get(n, ""), sym)
                if sc is None or sc["total"] != c:
                    stats.dropped.append("%s %s %s: suspension-count dropped: %d funclet symbols, SIL says %s"
                                         % (case_id, name, n, c, sc and sc["total"]))
                    continue
                sil_counts[n] = sc
                by_count.setdefault(c, []).append(n)
            for c in sorted(by_count):
                ns = by_count[c]
                entry["facts"].append({"kind": "suspension-count", "count": c,
                                       "await-resumes": sum(1 for a, s in funclets[ns[0]] if s[len(sym):].startswith("TQ")),
                                       "sil": {n: sil_counts[n] for n in ns},
                                       "variants": expand(ns)})
        functions.append(entry)
    for name, calls in spec["runs"].items():
        if not observed:
            break
        got = observed[bases[0]][name]
        runs = [{"arguments": a, "result": r} for (a, _), r in zip(calls, got)]
        entry = {"symbol": "_" + name, "display": name, "cdecl": True,
                 "addresses": {n: "0x%x" % images[n].symbols["_" + name][0] for n in bases if "_" + name in images[n].symbols},
                 "facts": []}
        parts = name.split("_")
        impl = find_symbol(first, mod, None, parts[0] + "".join(w.capitalize() for w in parts[1:]))
        if impl:
            entry["implementation"] = {"symbol": impl, "display": first.demangled()[impl]}
        if run_ok:
            entry["run"] = runs[0]
            entry["runs"] = runs
            entry["run-variants"] = expand(bases)
        functions.append(entry)
    manifest["functions"] = functions
    if "enums" in manifest and observed and "run_nilbits" in spec["runs"]:
        manifest["enums"]["Kind"]["optional-none-bits"] = observed[bases[0]]["run_nilbits"][0]
    write_if_changed(os.path.join(case_dir, "case.json"), json.dumps(manifest, indent=1, sort_keys=False) + "\n")
    return case_dir, manifest, spec


def cmd_gen(a):
    stats = Stats()
    families = list(FAMILIES) if a.family == "all" else [a.family]
    filt = {}
    for kv in a.params or []:
        key, _, val = kv.partition("=")
        filt[key] = set(val.split(","))
    for family in families:
        space, invalid, gen, prefix = FAMILIES[family]
        for key in filt:
            if key not in space:
                sys.exit("unknown parameter %r for %s (have: %s)" % (key, family, ", ".join(space)))
        keys = list(space)
        # the index of a combination is its rank among the VALID combinations of
        # the whole space, so a case id means the same case in every mode
        valid, n_total, reasons = [], 0, {}
        for c in all_combos(space):
            n_total += 1
            why = invalid(c)
            if why:
                reasons[why] = reasons.get(why, 0) + 1
            else:
                valid.append((len(valid), c))
        pool = [(i, c) for i, c in valid if all(str(c[k]) in vs for k, vs in filt.items())]
        rng = random.Random("%s/%s/%d/select" % (GEN_VERSION, family, a.seed))
        if a.exhaustive:
            chosen = list(pool)
        else:
            chosen = pairwise_select(pool, keys, rng) if pool else []
        n_pair = len(chosen)
        if a.count and len(chosen) < a.count:
            have = {i for i, _ in chosen}
            rest = [x for x in pool if x[0] not in have]
            rng.shuffle(rest)
            chosen += rest[:a.count - len(chosen)]
        chosen.sort(key=lambda x: x[0])
        print("%s: total %d, excluded as invalid %d, valid %d, after --params %d, selected %d (%s %d, top-up %d)"
              % (family, n_total, n_total - len(valid), len(valid), len(pool), len(chosen),
                 "exhaustive" if a.exhaustive else "pairwise", n_pair, len(chosen) - n_pair))
        for why, cnt in sorted(reasons.items()):
            print("    invalid %5d: %s" % (cnt, why))
        if a.list:
            for i, c in chosen:
                print("  %s-%d-%d  %s" % (family, a.seed, i, " ".join("%s=%s" % kv for kv in c.items())))
            continue
        for i, c in chosen:
            build_case(a.out, family, a.seed, i, c, stats, do_build=not a.no_build)
    print("compiles: %d run, %d from cache" % (stats.built, stats.cached))
    print("facts restricted or dropped: %d" % len(stats.dropped))
    for d in stats.dropped:
        print("    " + d)
    print("generator failures: %d" % len(stats.failures))
    for f in stats.failures:
        print("    " + f)
    return 1 if stats.failures else 0


# ---------------------------------------------------------------- render and scan


def each_case(out_root):
    for family in sorted(os.listdir(out_root)):
        fdir = os.path.join(out_root, family)
        if family.startswith(".") or not os.path.isdir(fdir):
            continue
        for cid in sorted(os.listdir(fdir), key=lambda s: (len(s), s)):
            mp = os.path.join(fdir, cid, "case.json")
            if os.path.exists(mp):
                with open(mp) as f:
                    yield os.path.join(fdir, cid), cid, json.load(f)


def blocks_of(text):
    """Top-level `header {` ... `}` blocks of a --structured render."""
    out, head, body = [], None, []
    for line in text.splitlines():
        if head is None:
            if line.endswith("{") and not line.startswith((" ", "\t")):
                head, body = line[:-1].rstrip(), []
        elif line == "}":
            out.append((head, body))
            head = None
        else:
            body.append(line)
    return out


def function_blocks(blocks, display):
    """The entry block of a function and the blocks of its resume funclets."""
    own = [b for b in blocks if b[0] == display]
    fl = [b for b in blocks if re.fullmatch(r"\(\d+\) (await|suspend) resume partial function for " + re.escape(display), b[0])]
    return own, fl


def cmd_render(a):
    problems = folded = 0
    views = a.views.split(",")
    for case_dir, cid, m in each_case(a.out):
        for v in m["variants"]:
            dylib = os.path.join(case_dir, v["product"])
            if not os.path.exists(dylib):
                continue
            for view in views:
                dst = os.path.join(case_dir, "render", "%s.%s.txt" % (v["name"], view))
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                try:
                    rc, so, se = run_cmd([a.swiftdc, "disasm", dylib, "--" + view], timeout=a.timeout)
                except subprocess.TimeoutExpired:
                    rc, so, se = -999, "", "timeout"
                with open(dst, "w") as f:
                    f.write(so)
                if rc != 0 or not so.strip():
                    problems += 1
                    print("CRASH %s %s --%s: exit %d, %d bytes of output: %s" % (cid, v["name"], view, rc, len(so), se.strip()[-200:]))
                    continue
                if view != "structured":
                    continue
                blocks = blocks_of(so)
                heads = {b[0] for b in blocks}
                for fn in m.get("functions", []):
                    # exported names survive `strip -x`, so the function must be found by name in both
                    if fn["display"] not in heads and fn["symbol"] not in heads:
                        if re.search(r"^\s*//\s+%s$" % re.escape(fn["symbol"]), so, re.M):
                            folded += 1  # declined by name: identical code folding
                            continue
                        problems += 1
                        print("MISSING %s %s: no block for %s (the symbol table has %s)" % (cid, v["name"], fn["display"], fn["symbol"]))
    print("render problems: %d (functions listed under a folded address, not counted: %d)" % (problems, folded))
    return 1 if problems else 0


def cmd_scan(a):
    """Triage only: prints lines worth reading against the disassembly."""
    counts = {}

    def note(kind, msg):
        counts[kind] = counts.get(kind, 0) + 1
        if kind in a.show.split(","):
            print("%-10s %s" % (kind, msg))

    for case_dir, cid, m in each_case(a.out):
        enums = m.get("enums", {})
        for v in m["variants"]:
            rp = os.path.join(case_dir, "render", v["name"] + ".structured.txt")
            if not os.path.exists(rp):
                continue
            with open(rp) as f:
                blocks = blocks_of(f.read())
            for fn in m.get("functions", []):
                own, fl = function_blocks(blocks, fn["display"])
                if not own:
                    own, fl = function_blocks(blocks, fn["symbol"])
                if not own:
                    note("missing", "%s %s %s" % (cid, v["name"], fn["display"]))
                    continue
                lines = [l for b in own + fl for l in b[1]]
                text = "\n".join(lines)
                where = "%s %s %s" % (cid, v["name"], fn["display"].split("(")[0])
                for fact in fn["facts"]:
                    if "variants" in fact and v["name"] not in fact["variants"]:
                        continue
                    k = fact["kind"]
                    if k == "enum-cases-only":
                        for cname, _, _ in enums[fact["enum"]]["cases"]:
                            if cname not in fact["allowed"] and re.search(r"\.%s\b" % re.escape(cname), text):
                                hit = [l.strip() for l in lines if re.search(r"\.%s\b" % re.escape(cname), l)][0]
                                note("WRONG?", "%s names .%s, allowed %s: %s" % (where, cname, fact["allowed"], hit))
                    elif k in ("stores-enum-case", "returns-enum-case", "compares-enum-case", "passes-enum-case"):
                        named = re.search(r"\.%s\b" % re.escape(fact["case"]), text)
                        note("recovered" if named else "declined", "%s %s .%s (tag %d): %s"
                             % (where, k, fact["case"], fact["tag"], " | ".join(l.strip() for l in lines)[:200]))
                    elif k == "stores-enum-select":
                        both = all(re.search(r"\.%s\b" % re.escape(fact[s]["case"]), text) for s in ("then", "else"))
                        note("recovered" if both else "declined", "%s %s: %s" % (where, k, " | ".join(l.strip() for l in lines)[:200]))
                    elif k == "must-not-contain":
                        if fact["text"] in text:
                            hit = [l.strip() for l in lines if fact["text"] in l][0]
                            note("WRONG?", "%s contains %r: %s" % (where, fact["text"], hit))
                    elif k == "suspension-count":
                        mm = re.search(r"// async function: (\d+) resume funclet", text)
                        if mm and int(mm.group(1)) != fact["count"]:
                            note("WRONG?", "%s says %s resume funclets, the binary has %d" % (where, mm.group(1), fact["count"]))
                        elif mm:
                            note("recovered", "%s suspension-count %d" % (where, fact["count"]))
                        elif fact["count"] == 0:
                            note("recovered" if "await" not in text else "WRONG?", "%s suspension-count 0: %s" % (where, text[:120]))
                        else:
                            note("declined", "%s suspension-count %d not stated (%d funclet blocks found)" % (where, fact["count"], len(fl)))
    print("scan: " + ", ".join("%s %d" % kv for kv in sorted(counts.items())))
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("gen")
    g.add_argument("--family", default="all", choices=list(FAMILIES) + ["all"])
    g.add_argument("--seed", type=int, default=1)
    g.add_argument("--out", required=True)
    g.add_argument("--exhaustive", action="store_true", help="every valid combination instead of all-pairs")
    g.add_argument("--params", action="append", metavar="key=value[,value]", help="keep only combinations with these values")
    g.add_argument("--count", type=int, help="top the all-pairs selection up to this many cases with seeded random valid ones")
    g.add_argument("--list", action="store_true", help="print the selection and stop")
    g.add_argument("--no-build", action="store_true", help="write sources only (no manifest: facts need the binary)")
    g.set_defaults(fn=cmd_gen)
    r = sub.add_parser("render")
    r.add_argument("--out", required=True)
    r.add_argument("--swiftdc", required=True)
    r.add_argument("--views", default="structured")
    r.add_argument("--timeout", type=int, default=180)
    r.set_defaults(fn=cmd_render)
    s = sub.add_parser("scan")
    s.add_argument("--out", required=True)
    s.add_argument("--show", default="WRONG?,missing")
    s.set_defaults(fn=cmd_scan)
    a = ap.parse_args()
    sys.exit(a.fn(a))


if __name__ == "__main__":
    main()
