#!/usr/bin/env python3
"""foundry_check.py <swiftdc> <cases-dir>

Render every case, variant and function with the given swiftdc and give each
function one verdict: recovered, declined, wrong or crash. See README.md for
what each fact kind is checked against.
"""
import argparse
import json
import os
import re
import subprocess
import sys

import foundry_common as fc
import foundry_expr

ORDER = ["crash", "wrong", "declined", "recovered", "unjustified", "unchecked", "not-located"]
FINDINGS = ("crash", "wrong")


# ------------------------------------------------------------ literal values

def parse_int(text):
    """An integer literal exactly, or None. `42`, `-1`, `0x2a`."""
    t = text.strip()
    while t.startswith("(") and t.endswith(")"):
        t = t[1:-1].strip()
    if re.fullmatch(r"-?\d+", t):
        return int(t)
    if re.fullmatch(r"-?0x[0-9a-fA-F]+", t):
        return int(t, 16)
    return None


def parse_number(text):
    v = parse_int(text)
    if v is not None:
        return v
    t = text.strip()
    if re.fullmatch(r"-?\d+\.\d+(e[+-]?\d+)?", t):
        return float(t)
    return None


def compare_literal(text, want, bits=None):
    """'equal', 'different' or 'unknown' for a rendered value against the
    manifest's. A value is only 'different' when it is a literal that cannot
    be the wanted one at any width the fact allows."""
    got = parse_number(text)
    if got is None:
        if isinstance(want, bool) and text.strip() in ("true", "false"):
            return "equal" if (text.strip() == "true") == want else "different"
        return "unknown"
    if isinstance(want, bool):
        want = int(want)
    if isinstance(want, float) or isinstance(got, float):
        return "equal" if float(got) == float(want) else "different"
    if got == want:
        return "equal"
    widths = [bits] if bits else [64]
    for w in widths:
        if (got - want) % (1 << w) == 0:
            return "equal"
    if not bits and (got - want) % (1 << 32) == 0:
        # `mov w0, #-1` reads 0xffffffff in x0: not a contradiction unless
        # the fact says the value is 64 bits wide.
        return "unknown"
    return "different"


# ----------------------------------------------------------- function context

class Context:
    """Everything a fact checker may read about one function at one variant.
    For an async function `members` is the entry and every resume funclet
    swiftdc put in its chain: a source-level call may sit in any of them."""

    def __init__(self, swiftdc, dylib, cache, members, structured, pseudo, truth_calls, variant=None,
                 manifest_function=None, extra_ranges=None):
        self.swiftdc, self.dylib, self.cache = swiftdc, dylib, cache
        self.members = members
        self.json = members[0]
        self.name = self.json["name"]
        self.structured = structured      # lines of every member, or None when the block is missing
        self.pseudo = pseudo
        self.variant = variant
        self.manifest_function = manifest_function or {}
        self.instructions = [i for m in members for i in m["instructions"]]
        self.addresses = [int(i["address"], 16) for i in self.instructions]
        self._by_address = {int(i["address"], 16): i for i in self.instructions}
        self.truth_calls = {a: t for a, t in truth_calls.items() if a in self._by_address}
        # Resume funclets the manifest read from the symbol table belong to
        # the function whether or not swiftdc chained them.
        for lo, hi in extra_ranges or []:
            self.truth_calls.update({a: t for a, t in truth_calls.items() if lo <= a < hi})
        self._callees = None
        self.callee_source = None

    def statements(self):
        """[(address, statement)] from the JSON view: one per instruction
        that has a recovered statement."""
        return [(int(i["address"], 16), i["statement"]) for i in self.instructions if i.get("statement")]

    def instruction(self, address):
        return self._by_address.get(address)

    def callees(self):
        """{address: callee name swiftdc fixed for the call or branch there}.
        Read from `lab`, which prints the typed Instruction.callee; when lab
        gives nothing for a function, from the JSON annotation's leading
        `→ name` note (text)."""
        if self._callees is not None:
            return self._callees
        out, sources = {}, set()
        for member in self.members:
            start = int(member["address"], 16)
            found = False
            for needle in (member["name"], member.get("symbol", "")):
                if not needle or found:
                    continue
                r = fc.render(self.swiftdc, self.dylib, "lab", self.cache, function=needle)
                if r.failed:
                    continue
                block = None
                for line in r.out.splitlines():
                    head = re.match(r"^(\S.*?)  @ 0x([0-9a-f]+)$", line)
                    if head:
                        block = int(head.group(2), 16)
                        found = found or block == start
                        continue
                    if block != start:
                        continue
                    m = re.match(r"^  ([0-9a-f]+)  .*?  ; → (.*?)(?:  ; .*)?$", line)
                    if m:
                        out[int(m.group(1), 16)] = m.group(2)
            if found:
                sources.add("lab")
                continue
            for i in member["instructions"]:
                note = i.get("annotation") or ""
                if note.startswith("→ ") and i.get("controlFlow") in ("call", "branch"):
                    out[int(i["address"], 16)] = note[2:].split("  ")[0]
                    sources.add("json-annotation")
        self.callee_source = "+".join(sorted(sources)) or None
        self._callees = out
        return out


# ------------------------------------------------------------------- facts
# A checker returns (status, evidence, note). status is one of recovered,
# declined, wrong, unjustified (the binary does not hold what the manifest
# says), unchecked.

def _selector_in(statement, selector):
    pieces = [p + ":" for p in selector.split(":") if p] if ":" in selector else None
    if pieces is None:
        return re.search(r"[ \]]%s\]" % re.escape(selector), statement) is not None
    pattern = ".*?".join(r"(?<![\w$])%s" % re.escape(p) for p in pieces)
    return re.search(pattern, statement) is not None


def _name_matches(name, fact):
    """Does a callee name (swiftdc's or objdump's) name the fact's callee?"""
    if name is None:
        return False
    callee = fc.strip_underscore(fact.get("callee", ""))
    selector = fact.get("selector")
    n = fc.strip_underscore(name)
    if selector is not None and callee.startswith("objc_msgSend"):
        return n == "%s$%s" % (callee, selector)
    if n == callee:
        return True
    symbol = fact.get("symbol")
    if symbol and fc.strip_underscore(symbol) == n:
        return True
    if fact.get("callee-display") and fact["callee-display"] == name:
        return True
    return bool(callee) and fact.get("match") == "contains" and callee in n


def check_calls(fact, ctx):
    claimed = ctx.callees()
    statements = dict(ctx.statements())
    selector = fact.get("selector")
    callee = fc.strip_underscore(fact.get("callee", ""))
    exact_sites = sorted(a for a, t in ctx.truth_calls.items() if _name_matches(t, fact))
    # A send through plain objc_msgSend carries its selector in x1: objdump
    # names the call but not the selector.
    generic_sites = sorted(a for a, t in ctx.truth_calls.items()
                           if selector is not None and fc.strip_underscore(t) == callee)

    def site_recovers(address):
        name = claimed.get(address)
        if _name_matches(name, fact):
            return True
        if selector is not None and name is not None and fc.strip_underscore(name) == callee:
            return _selector_in(statements.get(address, ""), selector)
        return False

    def show(address):
        insn = ctx.instruction(address) or {}
        return "0x%x: %s  ; callee=%s  statement=%s" % (
            address, (insn.get("text") or "").replace("\t", " "), claimed.get(address), statements.get(address))

    candidates = exact_sites + generic_sites or sorted(claimed)
    hits = [a for a in candidates if site_recovers(a)]
    if hits:
        status, evidence = "recovered", show(hits[0])
        wanted = fact.get("arguments")
        if wanted is not None:
            args = (ctx.instruction(hits[0]) or {}).get("arguments") or []
            if selector is not None:
                args = args[2:]
            for index, want in enumerate(wanted):
                if want is None:
                    continue
                got = args[index] if index < len(args) else "?"
                verdict = compare_literal(got, want, fact.get("bits"))
                if verdict == "different":
                    return "wrong", show(hits[0]), "argument %d renders %s, the source passes %r" % (index, got, want)
                if verdict == "unknown":
                    status = "declined"
            if status == "declined":
                return status, evidence, "callee named, an argument is not a literal"
        return status, evidence, None
    # No site names the callee. A site objdump resolves to exactly this
    # symbol, where swiftdc fixed another name, contradicts the fact.
    for address in exact_sites:
        name = claimed.get(address)
        # `sub_<address>` is swiftdc's placeholder for a target it did not
        # name: a decline, not another callee.
        if name and re.fullmatch(r"(sub|loc|fn)_[0-9a-fA-F]+", name):
            return "declined", show(address), "the call is named only by address (%s); objdump names %s" % (
                name, ctx.truth_calls[address])
        if name and name != "?" and not (selector and selector in name) and callee not in name:
            return "wrong", show(address), "objdump: this site calls %s; swiftdc names %s" % (
                ctx.truth_calls[address], name)
    if selector is not None and not exact_sites and len(generic_sites) == 1:
        statement = statements.get(generic_sites[0], "")
        if re.search(r"\[.+ [\w$]+[:\]]", statement) and not _selector_in(statement, selector):
            return "wrong", show(generic_sites[0]), \
                "the function's only send renders another selector than %s" % selector
    if not exact_sites and not generic_sites:
        return "unjustified", None, "objdump shows no call to %s%s in this function" % (
            callee, "$" + selector if selector else "")
    return "declined", "; ".join(show(a) for a in (exact_sites + generic_sites)[:3]), "call site not named"


def _return_expressions(ctx):
    out = []
    for address, statement in ctx.statements():
        m = re.match(r"^return\b(.*)$", statement)
        if m:
            out.append(("json 0x%x" % address, m.group(1)))
    for line in ctx.structured or []:
        m = re.match(r"^\s*return\b(.*)$", line)
        if m:
            out.append(("structured", m.group(1)))
    cleaned = []
    for where, expr in out:
        expr = expr.strip()
        comment = re.match(r"^// x0 = (.*)$", expr)
        if comment:
            expr = comment.group(1).strip()
        cleaned.append((where, expr))
    return cleaned


def check_returns_constant(fact, ctx):
    want = fact["value"]
    exprs = _return_expressions(ctx)
    if not exprs:
        return "declined", None, "no return statement rendered"
    verdicts = [(where, expr, compare_literal(expr, want, fact.get("bits")) if expr else "unknown")
                for where, expr in exprs]
    for where, expr, verdict in verdicts:
        if verdict == "different":
            return "wrong", "%s: return %s" % (where, expr), "the source returns %r on every path" % (want,)
    if all(v == "equal" for _, _, v in verdicts):
        return "recovered", "%s: return %s" % verdicts[0][:2], None
    odd = [e for _, e, v in verdicts if v != "equal"]
    return "declined", "return " + (odd[0] or "(no value)"), "a return is not the literal"


def _views(fact, ctx, default):
    names = [fact["view"]] if fact.get("view") else default
    return [(n, getattr(ctx, n)) for n in names if getattr(ctx, n) is not None]


def check_must_not_contain(fact, ctx):
    for view, lines in _views(fact, ctx, ["structured", "pseudo"]):
        for line in lines:
            if fact["text"] in line:
                return "wrong", "%s: %s" % (view, line.strip()), "the render holds text the source rules out"
    return "recovered", None, None


def check_must_contain(fact, ctx):
    for view, lines in _views(fact, ctx, ["structured"]):
        for line in lines:
            if fact["text"] in line:
                return "recovered", "%s: %s" % (view, line.strip()), None
    return "declined", None, "text not in the render"


def check_stores_field(fact, ctx):
    field = fact["field"]
    names = {field, field.lstrip("_"), "_" + field.lstrip("_")}
    pattern = re.compile(r"^(?:let |var )?(.+?)(?:\.|->)(%s) = (.+)$" % "|".join(re.escape(n) for n in sorted(names)))
    stores = []
    for address, statement in ctx.statements():
        m = pattern.match(statement)
        if m and (not fact.get("object") or m.group(1) == fact["object"]):
            stores.append((address, statement, m.group(3)))
    if not stores:
        return "declined", None, "no store to %s rendered" % field
    if "value" not in fact:
        return "recovered", "0x%x: %s" % stores[0][:2], None
    verdicts = [compare_literal(value, fact["value"], fact.get("bits")) for _, _, value in stores]
    for store, verdict in zip(stores, verdicts):
        if verdict == "equal":
            return "recovered", "0x%x: %s" % store[:2], None
    if all(v == "different" for v in verdicts):
        return "wrong", "; ".join("0x%x: %s" % s[:2] for s in stores), \
            "every rendered store to %s holds another literal than %r" % (field, fact["value"])
    return "declined", "0x%x: %s" % stores[0][:2], "the stored value is not a literal"


# ---- kinds that carry an expression with samples (see foundry_expr.py)

def _call_sites(fact, ctx):
    """Addresses where swiftdc names the fact's callee, in address order."""
    claimed = ctx.callees()
    statements = dict(ctx.statements())
    selector = fact.get("selector")
    callee = fc.strip_underscore(fact.get("callee", ""))
    out = []
    for address in sorted(claimed):
        name = claimed[address]
        if _name_matches(name, fact):
            out.append(address)
        elif selector is not None and fc.strip_underscore(name) == callee and _selector_in(statements.get(address, ""), selector):
            out.append(address)
    return out


def _argument_text(fact, ctx, address):
    """The rendered argument the fact speaks of, from the JSON `arguments`
    array (x0, x1, …): by register when the fact names one, else by index
    (after self and _cmd for a send)."""
    args = (ctx.instruction(address) or {}).get("arguments") or []
    register = fact.get("register")
    if isinstance(register, str) and re.fullmatch(r"x\d+", register):
        index = int(register[1:])
    else:
        index = fact.get("index", 0) + (2 if fact.get("selector") is not None else 0)
    return args[index] if index < len(args) else None


def _site_line(ctx, address):
    insn = ctx.instruction(address) or {}
    return "0x%x: %s  arguments=%s  statement=%s" % (address, (insn.get("text") or "").replace("\t", " "),
                                                    insn.get("arguments"), insn.get("statement"))


def check_call_argument(fact, ctx):
    sites = _call_sites(fact, ctx)
    if not sites:
        return "declined", None, "no call site names the callee"
    results = []
    for address in sites:
        text = _argument_text(fact, ctx, address)
        if text is None or text in ("?", "…"):
            results.append((address, "unknown", "argument not rendered"))
            continue
        verdict, detail = foundry_expr.compare_samples(text, fact["expression"], fact.get("size", 8))
        results.append((address, verdict, detail))
    for address, verdict, detail in results:
        if verdict == "equal":
            return "recovered", _site_line(ctx, address), None
    if all(v == "different" for _, v, _ in results):
        return "wrong", "; ".join(_site_line(ctx, a) for a, _, _ in results), \
            "source argument is %s; %s" % (fact["expression"].get("text"), results[0][2])
    return "declined", _site_line(ctx, results[0][0]), results[0][2]


def check_call_argument_address_of_local(fact, ctx):
    sites = _call_sites(fact, ctx)
    if not sites:
        return "declined", None, "no call site names the callee"
    texts = [(a, _argument_text(fact, ctx, a)) for a in sites]
    for address, text in texts:
        if text and re.fullmatch(r"&?\(?(local|var|stack)_[0-9a-fA-Fx]+\)?", text):
            return "recovered", _site_line(ctx, address), None
    if all(text is not None and (parse_int(text) is not None or re.fullmatch(r"arg\d+|self", text)) for _, text in texts):
        return "wrong", "; ".join(_site_line(ctx, a) for a, _ in texts), \
            "the source passes the address of a local; the render passes %s" % texts[0][1]
    return "declined", _site_line(ctx, texts[0][0]), "argument is not shown as a local"


def check_stored_before_call(fact, ctx):
    sites = _call_sites(fact, ctx)
    if not sites:
        return "declined", None, "no call site names the callee"
    if fact.get("offset", 0) != 0:
        return "declined", None, "a member at a non-zero offset has no name to look for"
    for address in sites:
        local = _argument_text(fact, ctx, address)
        if not local or not re.fullmatch(r"&?(local|var|stack)_[0-9a-fA-Fx]+", local):
            continue
        local = local.lstrip("&")
        stores = [(a, s) for a, s in ctx.statements()
                  if a < address and re.match(r"^(?:let |var )?%s = " % re.escape(local), s)]
        if not stores:
            continue
        where, statement = stores[-1]
        value = statement.split(" = ", 1)[1]
        shown = "0x%x: %s; %s" % (where, statement, _site_line(ctx, address))
        if "expression" in fact:
            verdict, detail = foundry_expr.compare_samples(value, fact["expression"], fact.get("size", 8))
            if verdict == "equal":
                return "recovered", shown, None
            if verdict == "different":
                return "wrong", shown, "the source stores %s before the call; %s" % (fact["expression"].get("text"), detail)
            return "declined", shown, detail
        wanted = fc.strip_underscore(fact.get("call_result", {}).get("callee", ""))
        if re.fullmatch(r"r\d+", value) or (wanted and wanted in value):
            return "recovered", shown, None
        if parse_int(value) is not None:
            return "wrong", shown, "the source stores the result of %s; the render stores a literal" % wanted
        return "declined", shown, "the stored value is not shown as a call result"
    return "declined", _site_line(ctx, sites[0]), "no store to the passed local is rendered before the call"


def _single_return(ctx):
    """The function's one body-level return expression in --structured, or
    None: with several returns each holds only on its own path."""
    returns = [l for l in ctx.structured or [] if re.match(r"^\s*return\b", l)]
    if len(returns) != 1 or not re.match(r"^    return\b", returns[0]):
        return None
    expr = returns[0].strip()[len("return"):].strip()
    comment = re.match(r"^// x0 = (.*)$", expr)
    return comment.group(1).strip() if comment else expr


def check_returns_expression(fact, ctx):
    expr = _single_return(ctx)
    if not expr:
        return "declined", None, "not exactly one body-level return with a value"
    verdict, detail = foundry_expr.compare_samples(expr, fact["expression"], fact.get("size", 8))
    shown = "structured: return " + expr
    if verdict == "equal":
        return "recovered", shown, None
    if verdict == "different":
        return "wrong", shown, "the source returns %s; %s" % (fact["expression"].get("text"), detail)
    return "declined", shown, detail


def check_return_depends_on_call(fact, ctx):
    expr = _single_return(ctx)
    if not expr:
        return "declined", None, "not exactly one body-level return with a value"
    shown = "structured: return " + expr
    if fact.get("not_expression"):
        verdict, _ = foundry_expr.compare_samples(expr, fact["not_expression"], fact.get("size", 8))
        if verdict == "equal":
            return "wrong", shown, "the render returns %s, the value from before the call; the run returned otherwise" \
                % fact["not_expression"].get("text")
    callee = fc.strip_underscore(fact.get("callee", ""))
    selector = fact.get("selector")
    if re.search(r"\br\d+\b", expr) or (callee and callee in expr) or (selector and _selector_in(expr, selector)):
        return "recovered", shown, None
    if parse_int(expr) is not None:
        return "wrong", shown, "the source's return depends on a call; the render returns a literal"
    return "declined", shown, "the return does not show the call's result"


def check_block_literal(fact, ctx):
    invoke = fc.strip_underscore(fact.get("invoke", ""))
    for line in ctx.structured or []:
        if invoke and invoke.lstrip("_") in line:
            return "recovered", "structured: " + line.strip(), None
    return "declined", None, "the invoke function is not named in the render"


def check_suspension_count(fact, ctx):
    """Typed: the --json `async.chain` of the entry against the resume
    funclets the manifest read from the symbol table for this variant
    (`funclets`, keyed by the unstripped variant's name). A funclet in
    swiftdc's chain that is not one of the function's is a misattribution."""
    info = ctx.json.get("async") or {}
    chain = info.get("chain") or []
    base = "funclets"
    listed = {base: ctx.funclets} if getattr(ctx, "funclets", None) is not None else {}
    if base not in listed:
        if not chain:
            return "declined", None, "the render gives the function no async chain"
        if "count" in fact and len(chain) - 1 > fact["count"]:
            return "declined", "chain %s" % chain, "no funclet symbols for this function; chain is longer than count"
        return "declined", "chain %s" % chain, "no funclet symbols for this function"
    want = {int(f["address"], 16) for f in listed[base]}
    got = {int(a, 16) for a in chain[1:]}
    shown = "async.chain %s" % chain
    extra = got - want
    if extra:
        return "wrong", shown, "chain holds %s, not a resume funclet of this function by its symbols" % \
            ", ".join("0x%x" % a for a in sorted(extra))
    kinds = {"await": "await-return", "suspend": "continuation"}
    for funclet in listed[base]:
        member = next((m for m in ctx.members if int(m["address"], 16) == int(funclet["address"], 16)), None)
        told = (member or {}).get("async", {}).get("kind")
        if member is not None and told not in (None, "unknown") and kinds.get(funclet.get("kind")) not in (None, told):
            return "wrong", "%s kind=%s" % (funclet["address"], told), \
                "the symbol %s is a %s funclet" % (funclet.get("symbol"), funclet.get("kind"))
    if got != want:
        lacks = ", ".join("%s @%s" % (f.get("symbol"), f["address"]) for f in listed[base] if int(f["address"], 16) not in got)
        # The entry's header states a count. A stated count that is not the
        # function's is a claim, not a decline.
        for line in ctx.structured or []:
            stated = re.match(r"^\s*// async function: (\d+) resume funclet\(s\)", line)
            if stated and int(stated.group(1)) != len(want):
                return "wrong", "structured: " + line.strip(), \
                    "the symbol table gives this function %d resume funclets; the render states %s and lacks %s" % (
                        len(want), stated.group(1), lacks)
        return "declined", shown, "chain lacks %s" % lacks
    return "recovered", shown, None


# ---- enum kinds: a no-payload enum's stored value is its case's tag

def _declared_cases(ctx, enum):
    cases = ((getattr(ctx, "manifest", {}).get("enums") or {}).get(enum) or {}).get("cases") or []
    return {c[0] for c in cases}


def _cases_named(text, enum, declared):
    """Case names of `enum` a rendered text spells as Enum.case."""
    found = re.findall(r"(?<![\w$])%s\.([A-Za-z_]\w*)" % re.escape(enum), text)
    return [n for n in found if n in declared] if declared else \
        [n for n in found if n not in ("init", "rawValue", "allCases", "hashValue", "hash", "self", "Type")]


def _target_stores(ctx, target):
    return [(a, s, s.split(" = ", 1)[1]) for a, s in ctx.statements()
            if re.match(r"^(?:let |var )?%s = " % re.escape(target), s)]


def _judge_case(value, fact_case, ctx, width=None):
    """recovered / wrong / declined for one rendered value that should be the case."""
    enum, case, tag = fact_case["enum"], fact_case["case"], fact_case.get("tag")
    named = _cases_named(value, enum, _declared_cases(ctx, enum))
    if case in named:
        return "recovered", None
    if named:
        return "wrong", "the source's case is .%s (tag %s); the render names .%s" % (case, tag, named[0])
    literal = parse_int(value)
    if literal is not None and tag is not None:
        bits = 8 * width if width else 64
        if (literal - tag) % (1 << bits) != 0:
            return "wrong", "the stored tag of .%s is %s; the render gives %s" % (case, tag, value)
        return "declined", "the tag is rendered as a number"
    return "declined", "the value names no case"


def check_enum_cases_only(fact, ctx):
    declared = _declared_cases(ctx, fact["enum"])
    allowed = set(fact.get("allowed", []))
    seen = False
    for view, lines in (("structured", ctx.structured or []), ("pseudo", ctx.pseudo or [])):
        for line in lines:
            if line.lstrip().startswith("//"):
                continue
            for name in _cases_named(line, fact["enum"], declared):
                if name not in allowed:
                    return "wrong", "%s: %s" % (view, line.strip()), \
                        "the function's source names only %s of %s" % (", ".join("." + a for a in sorted(allowed)), fact["enum"])
                seen = True
    return ("recovered", None, None) if seen else ("declined", None, "no case of %s is named" % fact["enum"])


def _check_enum_store(fact, ctx, cases):
    stores = _target_stores(ctx, fact["target"])
    if not stores:
        return "declined", None, "no store to %s rendered" % fact["target"]
    declared = _declared_cases(ctx, fact["enum"])
    wanted = {c["case"] for c in cases}
    notes = []
    for address, statement, value in stores:
        shown = "0x%x: %s" % (address, statement)
        named = set(_cases_named(value, fact["enum"], declared))
        if named and wanted <= named:
            return "recovered", shown, None
        if named - wanted:
            return "wrong", shown, "the source stores %s; the render names .%s" % (
                " or ".join("." + c for c in sorted(wanted)), sorted(named - wanted)[0])
        if len(cases) == 1:
            status, note = _judge_case(value, cases[0], ctx, fact.get("width"))
            if status == "wrong":
                return status, shown, note
            notes.append((shown, note))
        else:
            notes.append((shown, "the value does not name both cases"))
    return "declined", notes[0][0], notes[0][1]


def check_stores_enum_case(fact, ctx):
    return _check_enum_store(fact, ctx, [fact])


def check_stores_enum_select(fact, ctx):
    return _check_enum_store(fact, ctx, [fact["then"], fact["else"]])


def check_stores_optional_enum(fact, ctx):
    payload = fact.get("payload")
    if not payload:
        return "unchecked", None, "no payload case to look for"
    stores = _target_stores(ctx, fact["target"])
    if not stores:
        return "declined", None, "no store to %s rendered" % fact["target"]
    declared = _declared_cases(ctx, fact["enum"])
    for address, statement, value in stores:
        named = _cases_named(value, fact["enum"], declared)
        if payload["case"] in named:
            return "recovered", "0x%x: %s" % (address, statement), None
        if named:
            return "wrong", "0x%x: %s" % (address, statement), \
                "the source stores Optional(.%s); the render names .%s" % (payload["case"], named[0])
    return "declined", "0x%x: %s" % stores[0][:2], "an Optional of the enum is rendered without a case"


def check_stores_constant(fact, ctx):
    stores = _target_stores(ctx, fact["target"])
    if not stores:
        return "declined", None, "no store to %s rendered" % fact["target"]
    bits = 8 * fact["width"] if fact.get("width") else None
    for enum in (getattr(ctx, "manifest", {}).get("enums") or {}):
        for address, statement, value in stores:
            if _cases_named(value, enum, _declared_cases(ctx, enum)):
                return "wrong", "0x%x: %s" % (address, statement), "%s is a number, not a %s" % (fact["target"], enum)
    verdicts = [compare_literal(value, fact["value"], bits) for _, _, value in stores]
    for store, verdict in zip(stores, verdicts):
        if verdict == "equal":
            return "recovered", "0x%x: %s" % store[:2], None
    if all(v == "different" for v in verdicts):
        return "wrong", "; ".join("0x%x: %s" % st[:2] for st in stores), "the source stores %r" % (fact["value"],)
    return "declined", "0x%x: %s" % stores[0][:2], "the stored value is not a literal"


def check_returns_enum_case(fact, ctx):
    expr = _single_return(ctx)
    if not expr:
        return "declined", None, "not exactly one body-level return with a value"
    status, note = _judge_case(expr, fact, ctx, fact.get("width"))
    return status, "structured: return " + expr, note


def check_passes_enum_case(fact, ctx):
    sites = _call_sites(fact, ctx)
    if not sites:
        return "declined", None, "no call site names the callee"
    outcomes = []
    for address in sites:
        args = (ctx.instruction(address) or {}).get("arguments") or []
        index = fact.get("argument", 0)
        text = args[index] if index < len(args) else None
        if text is None:
            outcomes.append((address, "declined", "argument not rendered"))
            continue
        status, note = _judge_case(text, fact, ctx, fact.get("width"))
        if status == "recovered":
            return status, _site_line(ctx, address), None
        outcomes.append((address, status, note))
    if all(o[1] == "wrong" for o in outcomes):
        return "wrong", _site_line(ctx, outcomes[0][0]), outcomes[0][2]
    first = next(o for o in outcomes if o[1] != "wrong")
    return "declined", _site_line(ctx, first[0]), first[2]


def check_compares_enum_case(fact, ctx):
    declared = _declared_cases(ctx, fact["enum"])
    for line in ctx.structured or []:
        if re.search(r"\bif\b|\?|==|!=|<|>|switch|case ", line) and fact["case"] in _cases_named(line, fact["enum"], declared):
            return "recovered", "structured: " + line.strip(), None
    return "declined", None, "no condition names .%s" % fact["case"]


# The plug-in table: a generator's new kind is one function here.
CHECKERS = {
    "calls": check_calls,
    "returns-constant": check_returns_constant,
    "must-not-contain": check_must_not_contain,
    "must-contain": check_must_contain,
    "stores-field": check_stores_field,
    "call-argument": check_call_argument,
    "call-argument-address-of-local": check_call_argument_address_of_local,
    "stored-before-call": check_stored_before_call,
    "returns-expression": check_returns_expression,
    "return-depends-on-call": check_return_depends_on_call,
    "block-literal": check_block_literal,
    "suspension-count": check_suspension_count,
    "enum-cases-only": check_enum_cases_only,
    "stores-enum-case": check_stores_enum_case,
    "stores-enum-select": check_stores_enum_select,
    "stores-optional-enum": check_stores_optional_enum,
    "stores-constant": check_stores_constant,
    "returns-enum-case": check_returns_enum_case,
    "passes-enum-case": check_passes_enum_case,
    "compares-enum-case": check_compares_enum_case,
}


def load_plugins(paths):
    """A plug-in is a Python file defining CHECKERS = {kind: function}."""
    for path in paths:
        scope = {"fc": fc, "compare_literal": compare_literal, "parse_int": parse_int}
        with open(path) as f:
            exec(compile(f.read(), path, "exec"), scope)
        CHECKERS.update(scope.get("CHECKERS", {}))


# ------------------------------------------------------------- one variant

def locate(function, functions_json, nm):
    """(function json or None, why). The symbol table decides where the
    function is; the render is then asked for that address."""
    symbol = function.get("symbol", "")
    by_address = {int(f["address"], 16): f for f in functions_json}
    address = nm.get(symbol)
    if address is None and not symbol.startswith("_"):
        address = nm.get("_" + symbol)
    if address is not None:
        if address in by_address:
            return by_address[address], None
        return None, "nm: %s is at 0x%x in __TEXT,__text; the render has no function there" % (symbol, address)
    wanted = {symbol, fc.strip_underscore(symbol), function.get("display")}
    for f in functions_json:
        if f["symbol"] in wanted or f["name"] in wanted:
            return f, None
    return None, None


def check_variant(swiftdc, case_dir, manifest, variant, cache, only_function=None):
    product = os.path.join(case_dir, variant["product"])
    result = {"name": variant["name"], "product": variant["product"], "functions": []}
    functions = [f for f in manifest.get("functions", [])
                 if only_function in (None, f.get("symbol"), f.get("display"))]

    def all_crash(reason):
        result["image"] = {"failure": reason}
        for f in functions:
            result["functions"].append({"symbol": f.get("symbol"), "verdict": "crash", "reason": reason, "facts": []})
        return result

    if not os.path.isfile(product):
        result["image"] = {"failure": "product missing: " + variant["product"]}
        for f in functions:
            result["functions"].append({"symbol": f.get("symbol"), "verdict": "not-located",
                                        "reason": "product not built", "facts": []})
        return result
    renders = {}
    for view in ("json", "structured", "pseudo"):
        r = fc.render(swiftdc, product, view, cache)
        if r.failed:
            return all_crash("disasm %s: %s" % (view, r.failure()))
        renders[view] = r.out
    try:
        functions_json = json.loads(renders["json"])
        if isinstance(functions_json, dict):
            if functions_json.get("disassemblyError"):
                return all_crash("disasm --json: " + functions_json["disassemblyError"])
            functions_json = functions_json.get("functions", [])
    except ValueError as e:
        return all_crash("disasm --json: output is not JSON (%s)" % e)

    nm = fc.nm_text_symbols(product, cache)
    starts = fc.function_starts(product)
    rendered = {int(f["address"], 16) for f in functions_json}
    image = {"functionStarts": None if starts is None else len(starts), "rendered": len(rendered)}
    # A stripped variant has lost its local symbols. Stripping does not move
    # code, so when the unstripped sibling has the same function starts its
    # symbol table says where each function is.
    stub_names = {}
    if variant["name"].endswith(".stripped"):
        base = variant["name"][:-len(".stripped")]
        for other in manifest.get("variants", []):
            sibling = os.path.join(case_dir, other["product"])
            if other["name"] == base and os.path.isfile(sibling) and starts and fc.function_starts(sibling) == starts:
                borrowed = {k: v for k, v in fc.nm_text_symbols(sibling, cache).items() if k not in nm}
                nm = dict(borrowed, **nm)
                image["symbolsFromSibling"] = len(borrowed)
                stub_names = fc.nm_text_symbols(sibling, cache, ("__objc_stubs", "__stubs"))
    if starts is not None:
        missing = [a for a in starts if a not in rendered]
        image["missingStarts"] = ["0x%x" % a for a in missing]
    result["image"] = image
    if not functions_json and (nm or starts):
        return all_crash("empty render: nm shows %d text symbols and LC_FUNCTION_STARTS %s entries"
                         % (len(nm), "no" if starts is None else len(starts)))

    structured = fc.keyed(fc.split_functions("structured", renders["structured"]))
    pseudo = fc.keyed(fc.split_functions("pseudo", renders["pseudo"]))
    occurrence, seen = {}, {}
    for f in functions_json:
        n = seen.get(f["name"], 0)
        seen[f["name"]] = n + 1
        occurrence[f["address"]] = (f["name"], n)
    truth = fc.objdump_calls(product, cache)
    name_at = {address: name for name, address in list(stub_names.items()) + list(nm.items())}
    for address, target in list(truth.items()):
        if target.startswith("0x"):
            resolved = name_at.get(int(target, 16))
            if resolved is None:
                del truth[address]
            else:
                truth[address] = resolved

    for function in functions:
        entry = {"symbol": function.get("symbol"), "facts": []}
        result["functions"].append(entry)
        found, missing_reason = locate(function, functions_json, nm)
        if found is None:
            if missing_reason:
                entry["verdict"], entry["reason"] = "crash", missing_reason
            else:
                entry["verdict"] = "not-located"
                entry["reason"] = "neither nm nor the render has this symbol"
            continue
        entry["name"], entry["address"] = found["name"], found["address"]
        if not found["instructions"]:
            entry["verdict"], entry["reason"] = "crash", "the render has the function with no instructions"
            continue
        key = occurrence[found["address"]]
        if key not in structured:
            entry["verdict"] = "crash"
            entry["reason"] = "--json has %s at %s; --structured has no block for it" % (found["name"], found["address"])
            continue
        members = [found]
        chain = (found.get("async") or {}).get("chain") or []
        if chain and chain[0] == found["address"]:
            by_address = {f["address"]: f for f in functions_json}
            members += [by_address[a] for a in chain[1:] if a in by_address and by_address[a]["instructions"]]
        body, pseudo_body = [], []
        for member in members:
            k = occurrence[member["address"]]
            if member is not found:
                body.append("// " + member["name"])
            body += structured.get(k, [])
            pseudo_body += pseudo.get(k, [])
        ranges = []
        base_name = variant["name"].replace(".stripped", "")
        # A Swift async function's resume funclets are the symbols
        # <entry>TQ<n>_ (await resume) and <entry>TY<n>_ (suspend resume).
        # The symbol table of this image (or of its unstripped sibling) is
        # the oracle; the manifest's list is used only when it has none.
        entry_symbol = function.get("symbol", "")
        from_nm = []
        for name, address in nm.items():
            m = re.fullmatch(re.escape(entry_symbol) + r"T([QY])\d+_", name) if entry_symbol.startswith("_$s") else None
            if m:
                from_nm.append({"symbol": name, "address": "0x%x" % address, "kind": "await" if m.group(1) == "Q" else "suspend"})
        funclets = sorted(from_nm, key=lambda f: int(f["address"], 16)) or (function.get("funclets") or {}).get(base_name)
        for funclet in funclets or []:
            lo = int(funclet["address"], 16)
            later = [a for a in (starts or []) if a > lo]
            ranges.append((lo, min(later) if later else lo + 0x10000))
        ctx = Context(swiftdc, product, cache, members, body, pseudo_body, truth, variant["name"], function, ranges)
        ctx.manifest = manifest
        ctx.funclets = funclets
        ctx.funclet_source = "nm" if from_nm else "manifest" if funclets else None
        entry["render"] = body
        entry["members"] = len(members)
        statuses = []
        for fact in function.get("facts", []):
            if fact.get("variants") and variant["name"] not in fact["variants"]:
                continue
            checker = CHECKERS.get(fact.get("kind"))
            if checker is None:
                status, evidence, note = "unchecked", None, "no checker for kind %r" % fact.get("kind")
            else:
                try:
                    status, evidence, note = checker(fact, ctx)
                except (KeyError, TypeError, ValueError) as e:
                    status, evidence, note = "unchecked", None, "malformed fact: %r" % e
            record = {"fact": fact, "status": status}
            if evidence:
                record["evidence"] = evidence
            if note:
                record["note"] = note
            entry["facts"].append(record)
            statuses.append(status)
        judged = [s for s in statuses if s in ("wrong", "declined", "recovered")]
        if judged:
            entry["verdict"] = min(judged, key=ORDER.index)
        elif "unjustified" in statuses:
            entry["verdict"] = "unjustified"
        else:
            entry["verdict"] = "unchecked"
        if ctx.callee_source:
            entry["calleeSource"] = ctx.callee_source
    return result


# -------------------------------------------------------- the run oracle

RUNNER = r"""
import ctypes, json, sys
path, symbol, arguments = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
f = getattr(ctypes.CDLL(path), symbol)
f.restype = ctypes.c_int64
f.argtypes = [ctypes.c_int64] * len(arguments)
print(json.dumps(f(*arguments)))
"""


def run_oracle(case_dir, variant, function):
    """Call a C-ABI function natively and compare with the manifest's `run`.
    A check of the manifest, not of swiftdc. Integer arguments only."""
    run = function.get("run")
    symbol = function.get("symbol", "")
    if not run or not re.fullmatch(r"_[A-Za-z_][A-Za-z0-9_]*", symbol) or symbol.startswith("_$s"):
        return None
    if not all(isinstance(a, int) and not isinstance(a, bool) for a in run.get("arguments", [])):
        return None
    product = os.path.join(case_dir, variant["product"])
    try:
        p = subprocess.run([sys.executable, "-I", "-c", RUNNER, product, symbol[1:], json.dumps(run["arguments"])],
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20)
    except subprocess.TimeoutExpired:
        return {"status": "run-failed", "note": "timeout"}
    if p.returncode != 0:
        return {"status": "run-failed", "note": p.stderr.decode("utf-8", "replace").strip().splitlines()[-1:]}
    got = json.loads(p.stdout)
    want = run.get("result")
    same = isinstance(want, int) and (got - want) % (1 << 32) == 0
    return {"status": "run-ok" if same else "run-mismatch", "got": got, "want": want}


# ------------------------------------------------------------ plain images

def check_plain_image(swiftdc, path, cache):
    """A Mach-O with no manifest: only the empty-result rule applies."""
    r = fc.render(swiftdc, path, "json", cache)
    entry = {"image": os.path.basename(path)}
    if r.failed:
        # With no manifest nothing says the image is one swiftdc reads: an
        # exit of 1 with an `Error:` line is a refusal that states its cause.
        refused = r.rc == 1 and not r.timed_out and (r.err or "").lstrip().startswith("Error:")
        entry["verdict"], entry["reason"] = "refused" if refused else "crash", "disasm --json: %s" % r.failure()
        return entry
    try:
        functions = json.loads(r.out)
        if isinstance(functions, dict):
            functions = functions.get("functions", [])
    except ValueError as e:
        entry["verdict"], entry["reason"] = "crash", "output is not JSON (%s)" % e
        return entry
    starts = fc.function_starts(path)
    nm = fc.nm_text_symbols(path, cache)
    rendered = {int(f["address"], 16) for f in functions}
    entry["rendered"], entry["functionStarts"] = len(rendered), None if starts is None else len(starts)
    missing = [a for a in (starts or []) if a not in rendered]
    entry["missingStarts"] = ["0x%x" % a for a in missing]
    empty = [f["name"] for f in functions if not f["instructions"]]
    if not functions and (starts or nm):
        entry["verdict"], entry["reason"] = "crash", "empty render; %d starts, %d text symbols" % (len(starts or []), len(nm))
    elif empty:
        # Not a crash by itself: swiftdc prints "no instruction decodes here"
        # for a marked function whose bytes are data. Listed to be looked at.
        entry["verdict"], entry["reason"] = "empty-function", "functions with no instructions: %s" % ", ".join(empty[:5])
    elif missing:
        entry["verdict"] = "missing-starts"
    else:
        entry["verdict"] = "ok"
    return entry


# ------------------------------------------------------------------ report

def summarise(cases):
    def bump(table, key, verdict):
        table.setdefault(key, {}).setdefault(verdict, 0)
        table[key][verdict] += 1

    summary = {"total": {}, "family": {}, "variant": {}, "familyVariant": {}, "parameter": {}, "parameterVariant": {}}
    for case in cases:
        for variant in case.get("variants", []):
            for function in variant["functions"]:
                v = function["verdict"]
                bump(summary, "total", v)
                bump(summary["family"], case["family"], v)
                bump(summary["variant"], variant["name"], v)
                bump(summary["familyVariant"], "%s @ %s" % (case["family"], variant["name"]), v)
                for name, value in sorted((case.get("parameters") or {}).items()):
                    cell = "%s: %s=%s" % (case["family"], name, json.dumps(value) if not isinstance(value, str) else value)
                    bump(summary["parameter"], cell, v)
                    bump(summary["parameterVariant"], cell + " @ " + variant["name"], v)
    return summary


def table(title, rows, only_findings=False):
    lines = []
    for key in sorted(rows):
        counts = rows[key]
        if only_findings and not any(counts.get(f) for f in FINDINGS):
            continue
        total = sum(counts.values())
        cells = "  ".join("%s %d" % (v, counts[v]) for v in ORDER if counts.get(v))
        lines.append("  %-58s %4d  %s" % (key, total, cells))
    return ["", title] + (lines or ["  (none)"])


def text_summary(report):
    s = report["summary"]
    out = ["swiftdc %s (sha256 %s)" % (report["swiftdc"], report["swiftdcSha256"][:12]),
           "%d cases, %d function verdicts" % (len(report["cases"]), sum(s["total"].values())),
           "total: " + "  ".join("%s %d" % (v, s["total"][v]) for v in ORDER if s["total"].get(v))]
    out += table("per family", s["family"])
    out += table("per variant", s["variant"])
    out += table("per family and variant", s["familyVariant"])
    out += table("per parameter value", s["parameter"])
    out += table("clusters: parameter value and variant with a wrong or crash", s["parameterVariant"], only_findings=True)
    findings = []
    for case in report["cases"]:
        for variant in case.get("variants", []):
            for function in variant["functions"]:
                if function["verdict"] not in FINDINGS:
                    continue
                findings.append("  %s %s %s %s" % (function["verdict"].upper(), case["id"], variant["name"],
                                                   function.get("name") or function.get("symbol")))
                if function.get("reason"):
                    findings.append("      " + function["reason"])
                for fact in function["facts"]:
                    if fact["status"] == "wrong":
                        findings.append("      fact %s" % json.dumps(fact["fact"], sort_keys=True))
                        findings.append("      render %s" % fact.get("evidence"))
                        findings.append("      %s" % fact.get("note"))
    out += ["", "findings (%d)" % sum(1 for line in findings if line.startswith(("  WRONG", "  CRASH")))] + (findings or ["  (none)"])
    unjustified = []
    for case in report["cases"]:
        for variant in case.get("variants", []):
            for function in variant["functions"]:
                for fact in function["facts"]:
                    if fact["status"] in ("unjustified", "unchecked"):
                        unjustified.append("  %s %s %s %s: %s" % (fact["status"], case["id"], variant["name"],
                                                                 function.get("symbol"), fact.get("note")))
                oracle = function.get("run")
                if oracle and oracle["status"] != "run-ok":
                    unjustified.append("  %s %s %s %s: %s" % (oracle["status"], case["id"], variant["name"],
                                                             function.get("symbol"), json.dumps(oracle)))
    if unjustified:
        out += ["", "manifest problems (not findings about swiftdc): %d" % len(unjustified)] + unjustified[:60]
        if len(unjustified) > 60:
            out.append("  … %d more in the JSON report" % (len(unjustified) - 60))
    if report.get("plainImages"):
        bad = [p for p in report["plainImages"] if p["verdict"] != "ok"]
        out += ["", "plain images: %d, not ok: %d" % (len(report["plainImages"]), len(bad))]
        out += ["  %s %s %s" % (p["verdict"], p["image"], p.get("reason") or " ".join(p.get("missingStarts", [])[:6]))
                for p in bad[:40]]
    return "\n".join(out) + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("swiftdc")
    ap.add_argument("cases", help="a cases directory, one case directory, or a plain directory of Mach-O files")
    ap.add_argument("--report", help="write the JSON report here (default: <check>/reports/check-<sha>.json)")
    ap.add_argument("--cache", default=fc.DEFAULT_CACHE)
    ap.add_argument("--plugin", action="append", default=[], help="Python file defining CHECKERS = {kind: function}")
    ap.add_argument("--run", action="store_true", help="also call each function with its manifest `run` natively")
    ap.add_argument("--function", help="only this symbol or display name")
    ap.add_argument("--variant", help="only this variant")
    ap.add_argument("--expect", help="exit 0 only if some checked function has this verdict (a predicate for foundry_min)")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    load_plugins(args.plugin)
    swiftdc = os.path.abspath(args.swiftdc)
    if not os.path.isfile(swiftdc):
        sys.exit("no such swiftdc binary: " + swiftdc)
    root = os.path.abspath(args.cases)
    report = {"swiftdc": swiftdc, "swiftdcSha256": fc.sha256(swiftdc), "casesDirectory": root, "cases": []}
    found = fc.load_cases(root)
    for case_dir, manifest in found:
        if "_error" in manifest:
            report["cases"].append({"id": os.path.basename(case_dir), "family": "?", "error": manifest["_error"], "variants": []})
            continue
        case = {"id": fc.case_id(manifest, case_dir), "family": manifest.get("family", "?"),
                "parameters": manifest.get("parameters", {}), "directory": case_dir,
                "sourceBytes": fc.source_size(case_dir, manifest), "variants": []}
        for variant in manifest.get("variants", []):
            if args.variant and variant["name"] != args.variant:
                continue
            result = check_variant(swiftdc, case_dir, manifest, variant, args.cache, args.function)
            if args.run:
                by_symbol = {f.get("symbol"): f for f in manifest.get("functions", [])}
                for entry in result["functions"]:
                    oracle = run_oracle(case_dir, variant, by_symbol.get(entry["symbol"], {}))
                    if oracle:
                        entry["run"] = oracle
            case["variants"].append(result)
        report["cases"].append(case)
        if not args.quiet:
            verdicts = [f["verdict"] for v in case["variants"] for f in v["functions"]]
            marks = " ".join("%s=%d" % (v, verdicts.count(v)) for v in ORDER if v in verdicts)
            print("%s: %s" % (case["id"], marks), file=sys.stderr)
    if not found:
        report["plainImages"] = [check_plain_image(swiftdc, p, args.cache) for p in fc.macho_files(root)]
    report["summary"] = summarise(report["cases"])
    path = args.report or os.path.join(fc.HERE, "reports", "check-%s.json" % report["swiftdcSha256"][:12])
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "w") as f:
        json.dump(report, f, indent=1, sort_keys=True)
    if not args.quiet:
        sys.stdout.write(text_summary(report))
        print("\nJSON report: " + path)
    if args.expect:
        verdicts = [f["verdict"] for c in report["cases"] for v in c["variants"] for f in v["functions"]]
        sys.exit(0 if args.expect in verdicts else 1)
    total = report["summary"]["total"]
    plain_bad = any(p["verdict"] == "crash" for p in report.get("plainImages", []))
    sys.exit(2 if plain_bad or any(total.get(f) for f in FINDINGS) else 0)


if __name__ == "__main__":
    main()
