"""Evaluate an expression swiftdc rendered at the sample inputs a manifest
carries, so a render is compared with the source by value and not by
spelling. Anything outside the small grammar below is "cannot evaluate",
which a checker reads as declined, never as wrong.

    expr := ternary
    ternary := or ('?' ternary ':' ternary)?
    binary operators, loosest first: || && | ^ & (== !=) (< <= > >=) (<< >>) (+ - &+ &-) (* / % &*)
    unary: - ~ !
    atom: integer (decimal or 0x hex), a name the samples give a value, ( expr )

Arithmetic is 64-bit two's complement; comparisons are signed (the unsigned
spellings `<ᵁ` and friends are read as unsigned).
"""
import re

MASK = (1 << 64) - 1
TOKEN = re.compile(r"\s*(0x[0-9a-fA-F]+|\d+|[A-Za-z_][A-Za-z_0-9.]*|<<|>>|<=ᵁ|>=ᵁ|<ᵁ|>ᵁ|<=|>=|==|!=|&&|\|\||&\+|&-|&\*|[-+*/%&|^~!<>?:()])")


class CannotEvaluate(Exception):
    pass


def signed(v):
    v &= MASK
    return v - (1 << 64) if v >> 63 else v


def tokenize(text):
    out, pos = [], 0
    text = text.strip()
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise CannotEvaluate("unreadable at %r" % text[pos:pos + 12])
        out.append(m.group(1))
        pos = m.end()
    return out


LEVELS = [["||"], ["&&"], ["|"], ["^"], ["&"], ["==", "!="], ["<", "<=", ">", ">=", "<ᵁ", "<=ᵁ", ">ᵁ", ">=ᵁ"],
          ["<<", ">>"], ["+", "-", "&+", "&-"], ["*", "/", "%", "&*"]]


class Parser:
    def __init__(self, tokens, env):
        self.t, self.i, self.env = tokens, 0, env

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def take(self):
        tok = self.peek()
        self.i += 1
        return tok

    def ternary(self):
        cond = self.binary(0)
        if self.peek() == "?":
            self.take()
            a = self.ternary()
            if self.take() != ":":
                raise CannotEvaluate("expected ':'")
            b = self.ternary()
            return a if cond else b
        return cond

    def binary(self, level):
        if level == len(LEVELS):
            return self.unary()
        left = self.binary(level + 1)
        while self.peek() in LEVELS[level]:
            op = self.take()
            left = self.apply(op, left, self.binary(level + 1))
        return left

    def apply(self, op, a, b):
        sa, sb = signed(a), signed(b)
        if op in ("+", "&+"): return (a + b) & MASK
        if op in ("-", "&-"): return (a - b) & MASK
        if op in ("*", "&*"): return (a * b) & MASK
        if op in ("/", "%"):
            if sb == 0:
                raise CannotEvaluate("division by zero")
            q = abs(sa) // abs(sb) * (1 if (sa < 0) == (sb < 0) else -1)
            return (q if op == "/" else sa - q * sb) & MASK
        if op == "&": return a & b
        if op == "|": return a | b
        if op == "^": return a ^ b
        if op == "<<": return (a << (b & 63)) & MASK
        if op == ">>": return (sa >> (b & 63)) & MASK
        if op == "==": return int(a == b)
        if op == "!=": return int(a != b)
        if op == "<": return int(sa < sb)
        if op == "<=": return int(sa <= sb)
        if op == ">": return int(sa > sb)
        if op == ">=": return int(sa >= sb)
        if op == "<ᵁ": return int(a < b)
        if op == "<=ᵁ": return int(a <= b)
        if op == ">ᵁ": return int(a > b)
        if op == ">=ᵁ": return int(a >= b)
        if op == "&&": return int(bool(a) and bool(b))
        if op == "||": return int(bool(a) or bool(b))
        raise CannotEvaluate(op)

    def unary(self):
        tok = self.peek()
        if tok == "-":
            self.take()
            return (-self.unary()) & MASK
        if tok == "~":
            self.take()
            return (~self.unary()) & MASK
        if tok == "!":
            self.take()
            return int(not self.unary())
        return self.atom()

    def atom(self):
        tok = self.take()
        if tok is None:
            raise CannotEvaluate("ended early")
        if tok == "(":
            v = self.ternary()
            if self.take() != ")":
                raise CannotEvaluate("expected ')'")
            return v
        if re.fullmatch(r"0x[0-9a-fA-F]+", tok):
            return int(tok, 16) & MASK
        if tok.isdigit():
            return int(tok) & MASK
        if tok in self.env:
            return self.env[tok] & MASK
        raise CannotEvaluate("unknown name %s" % tok)


def evaluate(text, env):
    """The 64-bit value of a rendered expression, or CannotEvaluate."""
    parser = Parser(tokenize(text), env)
    value = parser.ternary()
    if parser.peek() is not None:
        raise CannotEvaluate("trailing %s" % parser.peek())
    return value & MASK


def compare_samples(text, expression, size=8):
    """('equal' | 'different' | 'unknown', detail) for a rendered expression
    against a manifest expression {"text":…, "samples":[{"inputs":…, "value":…}]}.
    'different' needs a sample where the low `size` bytes differ (and, for a
    64-bit fact, the low 32 bits too: a render that models a w-register
    computation is not called wrong for the upper half)."""
    samples = expression.get("samples") or []
    if not samples:
        return "unknown", "the manifest gives no samples"
    bits = 8 * size
    high_only = False
    for sample in samples:
        try:
            got = evaluate(text, sample.get("inputs", {}))
        except CannotEvaluate as e:
            return "unknown", str(e)
        want = sample["value"] & MASK
        if (got - want) % (1 << bits) == 0:
            continue
        if (got - want) % (1 << min(bits, 32)) != 0:
            return "different", "at %s the render gives %d, the source %d" % (
                sample.get("inputs"), signed(got), signed(want))
        high_only = True
    if high_only:
        return "unknown", "equal in the low 32 bits only"
    return "equal", None
