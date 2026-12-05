#!/usr/bin/env python3
"""foundry_gen.py: seeded generator and build pipeline for Objective-C / C
fixture families (objc-blocks, objc-local-escape).

Standard library only. See README.md for the commands and the fact kinds.
"""

import argparse
import hashlib
import itertools
import json
import os
import random
import re
import shutil
import struct
import subprocess
import sys

GENERATOR_VERSION = 1
SCHEMA = 1

OPT_LEVELS = ["O0", "O1", "O2", "Os"]
ALL_VARIANTS = OPT_LEVELS + [o + ".stripped" for o in OPT_LEVELS]

# ---------------------------------------------------------------------------
# Expressions: a tiny IR that prints as C, prints in the manifest grammar and
# evaluates in Python with 64-bit two's-complement wrap.
# ---------------------------------------------------------------------------

MASK64 = (1 << 64) - 1


def wrap64(v):
    v &= MASK64
    return v - (1 << 64) if v >> 63 else v


def wrap32(v):
    v &= 0xFFFFFFFF
    return v - (1 << 32) if v >> 31 else v


def leaf(name):
    return ("leaf", name)


def const(k):
    return ("const", k)


def binop(op, a, b):
    return ("bin", op, a, b)


def e_eval(e, env):
    if e[0] == "leaf":
        return wrap64(env[e[1]])
    if e[0] == "const":
        return wrap64(e[1])
    _, op, a, b = e
    x, y = e_eval(a, env), e_eval(b, env)
    if op == "+":
        return wrap64(x + y)
    if op == "-":
        return wrap64(x - y)
    if op == "*":
        return wrap64(x * y)
    if op == "^":
        return wrap64(x ^ y)
    if op == "|":
        return wrap64(x | y)
    if op == "&":
        return wrap64(x & y)
    if op == "<<":
        return wrap64(x << y)
    if op == ">>":
        return wrap64(x >> y)
    raise ValueError(op)


def e_text(e, names):
    """Fully parenthesised text. `names` maps a leaf to its spelling."""
    if e[0] == "leaf":
        return names[e[1]]
    if e[0] == "const":
        return str(e[1])
    _, op, a, b = e
    return "(%s %s %s)" % (e_text(a, names), op, e_text(b, names))


def e_leaves(e, acc=None):
    acc = set() if acc is None else acc
    if e[0] == "leaf":
        acc.add(e[1])
    elif e[0] == "bin":
        e_leaves(e[2], acc)
        e_leaves(e[3], acc)
    return acc


def manifest_expr(e, manifest_names, sample_envs, size=8):
    """The manifest form of an expression: text in the documented grammar
    plus samples a checker can evaluate a rendered expression against."""
    used = sorted(e_leaves(e))
    samples = []
    for env in sample_envs:
        v = e_eval(e, env)
        if size == 4:
            v = wrap32(v)
        samples.append({"inputs": {manifest_names[n]: wrap64(env[n]) for n in used},
                        "value": v})
    return {"text": e_text(e, manifest_names), "samples": samples}


# ---------------------------------------------------------------------------
# The opaque support translation unit. It is compiled in the same command
# as the case but is a separate TU (no LTO), so the case's compiler cannot
# see into any callee: a call to one cannot be removed, its arguments must
# be materialised and memory it is handed must be stored before the call.
# Every callee appends a record to foundry_trace so a native run observes
# the arguments and pointees the binary really produced.
# ---------------------------------------------------------------------------

# id -> (callee, selector, value field names)
TRACE = {
    1: ("foundry_sink", None, ["v", "ret"]),
    2: ("foundry_drain", None, ["v", "ret"]),
    3: ("foundry_take_ptr", None, ["on_stack", "before"]),
    4: ("foundry_take_int", None, ["on_stack", "before"]),
    5: ("foundry_take_pair", None, ["on_stack", "a", "b"]),
    6: ("foundry_tagged_ptr", None, ["k", "on_stack", "before"]),
    7: ("foundry_tagged_int", None, ["k", "on_stack", "before"]),
    8: ("foundry_tagged_pair", None, ["k", "on_stack", "a", "b"]),
    9: ("foundry_again_ptr", None, ["on_stack", "before"]),
    10: ("foundry_again_int", None, ["on_stack", "before"]),
    11: ("foundry_again_pair", None, ["on_stack", "a", "b"]),
    12: ("foundry_note", None, ["on_stack", "before"]),
    13: ("foundry_fill", None, ["on_stack", "n"]),
    14: ("foundry_make_pair", None, ["v", "a", "b"]),
    15: ("foundry_recv", None, []),
    16: ("foundry_barrier", None, ["block_kind", "invoke_offset"]),
    17: ("objc_msgSend", "consume:", ["on_stack", "before"]),
    18: ("objc_msgSend", "consumeInt:", ["on_stack", "before"]),
    19: ("objc_msgSend", "absorb:", ["on_stack", "a", "b"]),
    20: ("objc_msgSend", "tag:store:", ["k", "on_stack", "before"]),
    21: ("objc_msgSend", "tag:storeInt:", ["k", "on_stack", "before"]),
    22: ("objc_msgSend", "tag:keep:", ["k", "on_stack", "a", "b"]),
    23: ("objc_msgSend", "weigh:", ["v", "ret"]),
    24: ("objc_msgSend", "run:with:", ["block_kind", "invoke_offset", "x", "result"]),
    25: ("objc_msgSend", "boxWith:", ["v"]),
}
TRACE_WIDTH = 6
BLOCK_KINDS = {1: "stack", 2: "global", 3: "heap"}

# Names a must-not-contain fact may use. No name is a substring of another,
# so a text search for one cannot hit a different callee.
DISTINCT_NAMES = [
    "foundry_sink", "foundry_drain", "foundry_take_ptr", "foundry_take_int",
    "foundry_take_pair", "foundry_tagged_ptr", "foundry_tagged_int",
    "foundry_tagged_pair", "foundry_again_ptr", "foundry_again_int",
    "foundry_again_pair", "foundry_note", "foundry_fill", "foundry_make_pair",
    "foundry_barrier", "consume:", "consumeInt:", "absorb:", "weigh:",
]
for _a in DISTINCT_NAMES:
    for _b in DISTINCT_NAMES:
        assert _a == _b or _a not in _b, (_a, _b)

SUPPORT_H = r'''// Generated by foundry_gen.py. The opaque side of a foundry case.
#import <objc/NSObject.h>

typedef struct { long a; long b; } FPair;

@interface FBox : NSObject {
    long _value;
}
+ (FBox *)boxWith:(long)v;
- (long)value;
@end

typedef %(BLOCK_RET)s (^FBlock)(%(BLOCK_ARGS)s);

@interface FRecv : NSObject
- (void)consume:(long *)p;
- (void)consumeInt:(int *)p;
- (void)absorb:(FPair *)p;
- (void)tag:(long)k store:(long *)p;
- (void)tag:(long)k storeInt:(int *)p;
- (void)tag:(long)k keep:(FPair *)p;
- (long)weigh:(long)v;
- (long)run:(FBlock)blk with:(long)x;
@end

long foundry_sink(long v);
long foundry_drain(long v);
void foundry_take_ptr(long *p);
void foundry_take_int(int *p);
void foundry_take_pair(FPair *p);
void foundry_tagged_ptr(long k, long *p);
void foundry_tagged_int(long k, int *p);
void foundry_tagged_pair(long k, FPair *p);
void foundry_again_ptr(long *p);
void foundry_again_int(int *p);
void foundry_again_pair(FPair *p);
void foundry_note(long *p);
void foundry_fill(char *p, long n);
FPair foundry_make_pair(long v);
FRecv *foundry_recv(void);
void foundry_barrier(void);

// Never owns what it holds: a case clears it before the block dies.
extern __unsafe_unretained FBlock foundry_slot;
'''

SUPPORT_M = r'''// Generated by foundry_gen.py. Opaque callees with a call trace.
// All arithmetic is unsigned so no input can reach signed overflow.
#import "support.h"

#define FT_WIDTH 6
#define FT_MAX 64
long foundry_trace[FT_MAX * FT_WIDTH];
long foundry_trace_len;
__unsafe_unretained FBlock foundry_slot;

void foundry_trace_reset(void) { foundry_trace_len = 0; }

static void ft(long id, long a, long b, long c, long d) {
    if (foundry_trace_len >= FT_MAX) return;
    long *e = &foundry_trace[foundry_trace_len++ * FT_WIDTH];
    e[0] = id; e[1] = a; e[2] = b; e[3] = c; e[4] = d; e[5] = 0;
}

// 1 when p lies in a caller's frame: above this frame, within 64 KB.
__attribute__((noinline)) static long on_stack(const void *p) {
    volatile char probe = 0;
    long d = (const char *)p - (const char *)&probe;
    return d > 0 && d < 65536;
}

extern void *_NSConcreteStackBlock[32];
extern void *_NSConcreteGlobalBlock[32];
extern void *_NSConcreteMallocBlock[32];
struct FBlockLayout { void *isa; int flags; int reserved; void *invoke; void *descriptor; };

static long block_kind(void *b) {
    void *isa = ((struct FBlockLayout *)b)->isa;
    if (isa == (void *)_NSConcreteStackBlock) return 1;
    if (isa == (void *)_NSConcreteGlobalBlock) return 2;
    if (isa == (void *)_NSConcreteMallocBlock) return 3;
    return 0;
}
// The invoke pointer relative to an exported anchor, so a run can name it.
static long invoke_offset(void *b) {
    return (long)((char *)((struct FBlockLayout *)b)->invoke - (char *)&foundry_barrier);
}

#define U(x) ((unsigned long)(x))

long foundry_sink(long v) { long r = (long)(U(v) * 3u + 1u); ft(1, v, r, 0, 0); return r; }
long foundry_drain(long v) { long r = (long)(U(v) * 5u - 2u); ft(2, v, r, 0, 0); return r; }
void foundry_take_ptr(long *p) { ft(3, on_stack(p), *p, 0, 0); *p = (long)(U(*p) * 3u + 5u); }
void foundry_take_int(int *p) { ft(4, on_stack(p), *p, 0, 0); *p = (int)((unsigned)*p * 3u + 5u); }
void foundry_take_pair(FPair *p) { ft(5, on_stack(p), p->a, p->b, 0); p->a = (long)(U(p->a) + 7u); p->b = (long)(U(p->b) * 2u + 1u); }
void foundry_tagged_ptr(long k, long *p) { ft(6, k, on_stack(p), *p, 0); *p = (long)(U(*p) * 3u + 5u); }
void foundry_tagged_int(long k, int *p) { ft(7, k, on_stack(p), *p, 0); *p = (int)((unsigned)*p * 3u + 5u); }
void foundry_tagged_pair(long k, FPair *p) { ft(8, k, on_stack(p), p->a, p->b); p->a = (long)(U(p->a) + 7u); p->b = (long)(U(p->b) * 2u + 1u); }
void foundry_again_ptr(long *p) { ft(9, on_stack(p), *p, 0, 0); *p = (long)(U(*p) + 11u); }
void foundry_again_int(int *p) { ft(10, on_stack(p), *p, 0, 0); *p = (int)((unsigned)*p + 11u); }
void foundry_again_pair(FPair *p) { ft(11, on_stack(p), p->a, p->b, 0); p->a = (long)(U(p->a) ^ 5u); p->b = (long)(U(p->b) + 13u); }
void foundry_note(long *p) { ft(12, on_stack(p), *p, 0, 0); *p = (long)(U(*p) * 2u + 1u); }
void foundry_fill(char *p, long n) { ft(13, on_stack(p), n, 0, 0); for (long i = 0; i < n; i++) p[i] = (char)(i * 3 + 1); }
FPair foundry_make_pair(long v) { FPair r = { (long)(U(v) + 1u), (long)(U(v) * 2u) }; ft(14, v, r.a, r.b, 0); return r; }

FRecv *foundry_recv(void) {
    static FRecv *shared;
    if (!shared) shared = [FRecv new];
    ft(15, 0, 0, 0, 0);
    return shared;
}

void foundry_barrier(void) {
    void *b = (__bridge void *)foundry_slot;
    ft(16, b ? block_kind(b) : 0, b ? invoke_offset(b) : 0, 0, 0);
}

@implementation FBox
+ (FBox *)boxWith:(long)v {
    FBox *b = [FBox new];
    b->_value = v;
    ft(25, v, 0, 0, 0);
#if __has_feature(objc_arc)
    return b;
#else
    return [b autorelease];
#endif
}
- (long)value { return _value; }
@end

@implementation FRecv
- (void)consume:(long *)p { ft(17, on_stack(p), *p, 0, 0); *p = (long)(U(*p) * 3u + 5u); }
- (void)consumeInt:(int *)p { ft(18, on_stack(p), *p, 0, 0); *p = (int)((unsigned)*p * 3u + 5u); }
- (void)absorb:(FPair *)p { ft(19, on_stack(p), p->a, p->b, 0); p->a = (long)(U(p->a) + 7u); p->b = (long)(U(p->b) * 2u + 1u); }
- (void)tag:(long)k store:(long *)p { ft(20, k, on_stack(p), *p, 0); *p = (long)(U(*p) * 3u + 5u); }
- (void)tag:(long)k storeInt:(int *)p { ft(21, k, on_stack(p), *p, 0); *p = (int)((unsigned)*p * 3u + 5u); }
- (void)tag:(long)k keep:(FPair *)p { ft(22, k, on_stack(p), p->a, p->b); p->a = (long)(U(p->a) + 7u); p->b = (long)(U(p->b) * 2u + 1u); }
- (long)weigh:(long)v { long r = (long)(U(v) * 2u + 3u); ft(23, v, r, 0, 0); return r; }
- (long)run:(FBlock)blk with:(long)x {
    void *b = (__bridge void *)blk;
    long kind = block_kind(b), off = invoke_offset(b);
    long result = 0;
    (void)x;
%(RUN_BODY)s
    ft(24, kind, off, x, result);
    return result;
}
@end
'''

# How a block's arguments are built from one long, and how its result is
# reduced to one long. `-[FRecv run:with:]` and a direct call in the case use
# the same text, so one Python model covers both.
ARG_DECL = {"none": "void", "integer": "long y", "object": "FBox *yo", "struct": "FPair yp"}
RET_TYPE = {"void": "void", "scalar": "long", "object": "FBox *", "struct16": "FPair"}


def block_call_text(callee, args, ret, x, out):
    actual = {"none": "", "integer": x,
              "object": "[FBox boxWith:%s]" % x,
              "struct": "(FPair){ %s, %s + 1 }" % (x, x)}[args]
    call = "%s(%s)" % (callee, actual)
    if ret == "void":
        return ["%s;" % call]
    if ret == "scalar":
        return ["%s = %s;" % (out, call)]
    if ret == "object":
        return ["%s = [%s value];" % (out, call)]
    return ["FPair res = %s;" % call, "%s = res.a + res.b * 2;" % out]


# ---------------------------------------------------------------------------
# Parameter spaces
# ---------------------------------------------------------------------------

FAMILIES = {}


def family(name):
    def reg(cls):
        FAMILIES[name] = cls()
        cls.name = name
        return cls
    return reg


class Rand:
    """Deterministic across Python versions: integers drawn from SHA-256."""

    def __init__(self, key):
        self.key = key
        self.n = 0

    def below(self, n):
        self.n += 1
        h = hashlib.sha256(("%s|%d" % (self.key, self.n)).encode()).digest()
        return int.from_bytes(h[:8], "big") % n

    def between(self, lo, hi):
        return lo + self.below(hi - lo + 1)

    def pick(self, seq):
        return seq[self.below(len(seq))]

    def shuffled(self, seq):
        seq = list(seq)
        for i in range(len(seq) - 1, 0, -1):
            j = self.below(i + 1)
            seq[i], seq[j] = seq[j], seq[i]
        return seq


def simple_expr(r, var="x"):
    """A one-input arithmetic expression that cannot overflow on the small
    non-negative sample inputs."""
    form = r.below(5)
    x = leaf(var)
    if form == 0:
        return binop("+", binop("*", x, const(r.between(3, 13))), const(r.between(1, 99)))
    if form == 1:
        return binop("^", binop("<<", x, const(r.between(1, 5))), const(r.between(1, 255)))
    if form == 2:
        return binop("|", binop("-", x, const(r.between(1, 50))), const(1 << r.between(8, 12)))
    if form == 3:
        return binop("+", binop("^", x, const(r.between(0x10000000, 0x7FFFFFFF))), const(r.between(1, 99)))
    return binop("-", const(r.between(100, 999)), binop("*", x, const(r.between(2, 9))))


@family("objc-blocks")
class Blocks:
    params = [
        ("storage", ["global", "stack", "heap"]),
        ("captures", ["none", "scalar", "object", "struct", "byref"]),
        ("arguments", ["none", "integer", "object", "struct"]),
        ("returns", ["void", "scalar", "object", "struct16"]),
        ("invocation", ["direct", "method", "stored"]),
        ("arc", ["on", "off"]),
    ]
    nargs = lambda self, p: 1

    def invalid(self, p):
        # A block literal that captures nothing is always emitted as a
        # global block (isa _NSConcreteGlobalBlock in __DATA), whatever the
        # source does with it, and copying one is a no-op. So "stack" or
        # "heap" storage with no capture would mislabel a global block.
        if p["captures"] == "none" and p["storage"] != "global":
            return "a block with no captures is always a global block"
        # A block that captures anything needs per-invocation storage for
        # the captured values, so the compiler never emits it as a global.
        if p["captures"] != "none" and p["storage"] == "global":
            return "a capturing block cannot be a global block"
        return None

    def build(self, p, r, samples):
        arc = p["arc"] == "on"
        cap, args, ret, inv, storage = (p["captures"], p["arguments"], p["returns"],
                                        p["invocation"], p["storage"])
        e_cap = simple_expr(r)
        e_cap2 = simple_expr(r)
        e_ax = simple_expr(r)
        k_body, k_w, k_ret, k_out, k_pair = (r.between(1, 60), r.between(1, 60), r.between(1, 99),
                                             r.between(1, 99), r.between(2, 7))

        # The value handed to foundry_sink inside the block, as an IR over
        # the block's own inputs: its integer arguments and captured words.
        parts = []
        if args == "integer":
            parts.append(leaf("y"))
        elif args == "struct":
            parts.append(binop("+", leaf("yp.a"), binop("*", leaf("yp.b"), const(k_pair))))
        if cap == "scalar":
            parts.append(leaf("cap"))
        elif cap == "struct":
            parts.append(binop("^", leaf("cap.a"), leaf("cap.b")))
        t = const(k_body)
        for part in parts:
            t = binop("+", part, t)
        c_names = {n: n for n in ("y", "yp.a", "yp.b", "cap", "cap.a", "cap.b")}
        t_c = e_text(t, c_names)
        if args == "object":
            t_c = "([yo value] + %s)" % t_c

        # With a void result and no __block variable nothing reads the
        # callee's result, so it is not bound (an unused local is an error
        # under -Wall -Werror).
        keep = ret != "void" or cap == "byref"
        body = ["long t = %s;" % t_c, "long s = foundry_sink(t);" if keep else "foundry_sink(t);"]
        if cap == "object":
            body.append(("s += [obj weigh:t ^ %d];" if keep else "[obj weigh:t ^ %d];") % k_w)
        if cap == "byref":
            body.append("acc = acc * 3 + s;")
        if ret == "scalar":
            body.append("return s ^ %d;" % k_ret)
        elif ret == "object":
            body.append("return [FBox boxWith:s + %d];" % k_ret)
        elif ret == "struct16":
            body.append("return (FPair){ s, t + %d };" % k_ret)
        literal = ["^%s(%s) {" % (RET_TYPE[ret], ARG_DECL[args])] + ["    " + b for b in body] + ["}"]

        def with_literal(prefix, suffix):
            return [prefix + literal[0]] + literal[1:-1] + ["}" + suffix]

        need_recv = inv == "method" or cap == "object"
        lines = ["long f0(long x) {"]
        out = []
        if need_recv:
            out.append("FRecv *r = foundry_recv();")
        xn = {"x": "x"}
        if cap == "scalar":
            out.append("long cap = %s;" % e_text(e_cap, xn))
        elif cap == "struct":
            out.append("FPair cap = { %s, %s };" % (e_text(e_cap, xn), e_text(e_cap2, xn)))
        elif cap == "object":
            out.append("FRecv *obj = r;")
        elif cap == "byref":
            out.append("__block long acc = %s;" % e_text(e_cap, xn))
        out.append("long out = 0;")
        ax = e_text(e_ax, xn)

        if storage == "heap":
            # objc_precise_lifetime: under ARC the copy must outlive its
            # last use through foundry_slot, which does not retain it.
            attr = "__attribute__((objc_precise_lifetime)) " if (arc and inv == "stored") else ""
            out += with_literal("%sFBlock blk = [" % attr, " copy];")
            block_expr = "blk"
        elif inv == "direct":
            # Under ARC a strong local would copy a stack block to the heap
            # (objc_retainBlock); __unsafe_unretained keeps it on the stack.
            attr = "__unsafe_unretained " if (arc and storage == "stack") else ""
            out += with_literal("%sFBlock blk = " % attr, ";")
            block_expr = "blk"
        else:
            block_expr = None  # the literal is written at its one use

        if inv == "direct":
            out += block_call_text("blk", args, ret, ax, "out")
        elif inv == "method":
            if block_expr:
                out.append("out = [r run:blk with:%s];" % ax)
            else:
                out += with_literal("out = [r run:", " with:%s];" % ax)
        else:
            if block_expr:
                out.append("foundry_slot = blk;")
            else:
                out += with_literal("foundry_slot = ", ";")
            out.append("foundry_barrier();")
            out += block_call_text("foundry_slot", args, ret, ax, "out")
            out.append("foundry_slot = nil;")
        if storage == "heap" and not arc:
            out.append("[blk release];")
        if cap == "byref":
            out.append("return (out ^ acc) + %d;" % k_out)
        else:
            out.append("return out + %d;" % k_out)
        lines += ["    " + l for l in out] + ["}"]

        # ---- facts ----
        argn = {"x": "arg0"}
        envs = [{"x": s[0]} for s in samples]
        outer, invoke = [], []
        used = {"foundry_sink"}
        if need_recv:
            outer.append({"kind": "calls", "callee": "foundry_recv"})
        if inv == "method":
            outer.append({"kind": "calls", "callee": "objc_msgSend", "selector": "run:with:"})
            outer.append({"kind": "call-argument", "callee": "objc_msgSend", "selector": "run:with:",
                          "index": 1, "register": "x3",
                          "expression": manifest_expr(e_ax, argn, envs),
                          "_trace": (24, "x")})
        if inv == "stored":
            outer.append({"kind": "calls", "callee": "foundry_barrier"})
            used.add("foundry_barrier")
        if inv in ("method", "stored"):
            outer.append({"kind": "block-literal", "storage": storage,
                          "invoke": "___f0_block_invoke",
                          "_trace": (24 if inv == "method" else 16,)})
        if storage == "heap":
            outer.append({"kind": "calls", "callee": "objc_msgSend", "selector": "copy"})
        if inv != "method" and args == "object":
            outer.append({"kind": "calls", "callee": "objc_msgSend", "selector": "boxWith:"})
        if inv != "method" and ret == "object":
            outer.append({"kind": "calls", "callee": "objc_msgSend", "selector": "value"})

        invoke.append({"kind": "calls", "callee": "foundry_sink"})
        if args != "object":
            # Block ABI: x0 is the block, the arguments follow from x1, and
            # captured values start 32 bytes into the block literal.
            names = {"y": "arg1", "yp.a": "arg1", "yp.b": "arg2",
                     "cap": "capture32", "cap.a": "capture32", "cap.b": "capture40"}
            benvs = []
            for env in envs:
                axv = e_eval(e_ax, env)
                benvs.append({"y": axv, "yp.a": axv, "yp.b": wrap64(axv + 1),
                              "cap": e_eval(e_cap, env), "cap.a": e_eval(e_cap, env),
                              "cap.b": e_eval(e_cap2, env)})
            invoke.append({"kind": "call-argument", "callee": "foundry_sink", "index": 0,
                           "register": "x0", "expression": manifest_expr(t, names, benvs),
                           "_trace": (1, "v")})
        if cap == "object":
            invoke.append({"kind": "calls", "callee": "objc_msgSend", "selector": "weigh:"})
            used.add("weigh:")
        if args == "object":
            invoke.append({"kind": "calls", "callee": "objc_msgSend", "selector": "value"})
        if ret == "object":
            invoke.append({"kind": "calls", "callee": "objc_msgSend", "selector": "boxWith:"})
        if ret == "scalar":
            invoke.append({"kind": "return-depends-on-call", "callee": "foundry_sink"})

        # The block may be inlined into f0, so a name the block uses is
        # legitimate in either function: one unused list serves both.
        unused = [n for n in DISTINCT_NAMES if n not in used]
        for n in r.shuffled(unused)[:3]:
            outer.append({"kind": "must-not-contain", "text": n})
            invoke.append({"kind": "must-not-contain", "text": n})

        return {
            "block_ret": RET_TYPE[ret], "block_args": ARG_DECL[args],
            "source": lines,
            "functions": [
                {"symbol": "_f0", "display": "f0", "facts": outer, "callable": True},
                {"symbol": "___f0_block_invoke", "display": "__f0_block_invoke",
                 "facts": invoke, "callable": False},
            ],
        }


LOCAL_CALLEES = {
    # (type, callee, position) -> (trace id, call text template)
    ("long", "c-function", "first"): (3, "foundry_take_ptr(&v);"),
    ("int", "c-function", "first"): (4, "foundry_take_int(&v);"),
    ("pair", "c-function", "first"): (5, "foundry_take_pair(&v);"),
    ("long", "c-function", "second"): (6, "foundry_tagged_ptr(%s, &v);"),
    ("int", "c-function", "second"): (7, "foundry_tagged_int(%s, &v);"),
    ("pair", "c-function", "second"): (8, "foundry_tagged_pair(%s, &v);"),
    ("long", "method", "first"): (17, "[r consume:&v];"),
    ("int", "method", "first"): (18, "[r consumeInt:&v];"),
    ("pair", "method", "first"): (19, "[r absorb:&v];"),
    ("long", "method", "second"): (20, "[r tag:%s store:&v];"),
    ("int", "method", "second"): (21, "[r tag:%s storeInt:&v];"),
    ("pair", "method", "second"): (22, "[r tag:%s keep:&v];"),
}
AGAIN = {"long": 9, "int": 10, "pair": 11}


def callee_ref(tid):
    name, sel, _ = TRACE[tid]
    d = {"callee": name}
    if sel:
        d["selector"] = sel
    return d


def callee_key(tid):
    name, sel, _ = TRACE[tid]
    return sel or name


@family("objc-local-escape")
class LocalEscape:
    params = [
        ("value", ["long-arith", "int-arith", "long-call", "pair-arith", "pair-call"]),
        ("callee", ["c-function", "method"]),
        ("position", ["first", "second"]),
        ("arith", ["addmul", "shiftxor", "subor", "wide", "twoarg"]),
        ("after", ["reload", "discard-expr", "discard-const", "second-call"]),
        ("neighbors", ["none", "local", "buffer"]),
        ("nargs", ["1", "2"]),
        ("arc", ["on", "off"]),
    ]
    nargs = lambda self, p: int(p["nargs"])

    def invalid(self, p):
        # The "twoarg" arithmetic reads the function's second parameter,
        # which a one-parameter function does not have.
        if p["arith"] == "twoarg" and p["nargs"] == "1":
            return "two-argument arithmetic needs a second parameter"
        return None

    def arith(self, p, r):
        x, y = leaf("x"), leaf("y")
        a = p["arith"]
        if a == "addmul":
            return binop("+", binop("*", x, const(r.between(3, 13))), const(r.between(1, 99)))
        if a == "shiftxor":
            return binop("^", binop("<<", x, const(r.between(1, 5))), const(r.between(1, 255)))
        if a == "subor":
            return binop("|", binop("-", x, const(r.between(1, 50))), const(1 << r.between(8, 12)))
        if a == "wide":
            # A constant that needs movz/movk, and that overflows a 32-bit
            # local so an int case exercises truncation and sign extension.
            return binop("+", binop("^", x, const(r.between(0x90000000, 0xEFFFFFFF))), const(r.between(1, 99)))
        return binop("+", binop("*", x, const(r.between(3, 13))), binop("<<", y, const(r.between(1, 4))))

    def build(self, p, r, samples):
        n = int(p["nargs"])
        value, after, nb = p["value"], p["after"], p["neighbors"]
        typ = {"long-arith": "long", "int-arith": "int", "long-call": "long",
               "pair-arith": "pair", "pair-call": "pair"}[value]
        e = self.arith(p, r)
        e2 = simple_expr(r)
        e_tag = binop("+", leaf("x"), const(r.between(1, 90)))
        e_w = simple_expr(r)
        e_ret = simple_expr(r)
        k_ret, k_mid, k_red = r.between(1, 99), r.between(1, 60), r.between(2, 7)
        xn = {"x": "x", "y": "y"}
        argn = {"x": "arg0", "y": "arg1"}
        envs = [dict(zip(("x", "y"), s)) for s in samples]

        tid, call_t = LOCAL_CALLEES[(typ, p["callee"], p["position"])]
        second = p["position"] == "second"
        call = call_t % e_text(e_tag, xn) if second else call_t
        cref = callee_ref(tid)
        method = p["callee"] == "method"
        ptr_index = 1 if second else 0
        ptr_reg = "x%d" % (ptr_index + (2 if method else 0))

        facts, out = [], []
        used = {callee_key(tid)}
        if method:
            out.append("FRecv *r = foundry_recv();")
            facts.append({"kind": "calls", "callee": "foundry_recv"})
        if nb == "local":
            out += ["long w = %s;" % e_text(e_w, xn), "foundry_note(&w);"]
            used.add("foundry_note")
            facts += [{"kind": "calls", "callee": "foundry_note"},
                      {"kind": "call-argument-address-of-local", "callee": "foundry_note",
                       "index": 0, "register": "x0", "_trace": (12, "on_stack")},
                      {"kind": "stored-before-call", "callee": "foundry_note", "index": 0,
                       "register": "x0", "offset": 0, "size": 8,
                       "expression": manifest_expr(e_w, argn, envs), "_trace": (12, "before")}]
        elif nb == "buffer":
            out += ["char buf[24];", "foundry_fill(buf, 24);"]
            used.add("foundry_fill")
            facts += [{"kind": "calls", "callee": "foundry_fill"},
                      {"kind": "call-argument-address-of-local", "callee": "foundry_fill",
                       "index": 0, "register": "x0", "_trace": (13, "on_stack")},
                      {"kind": "call-argument", "callee": "foundry_fill", "index": 1,
                       "register": "x1", "expression": manifest_expr(const(24), argn, envs),
                       "_trace": (13, "n")}]

        def stored(offset, size, field, expression=None, call_result=None):
            f = dict(kind="stored-before-call", **cref)
            f.update({"index": ptr_index, "register": ptr_reg, "offset": offset, "size": size})
            if expression is not None:
                f["expression"] = manifest_expr(expression, argn, envs, size)
            else:
                f["call_result"] = call_result
            f["_trace"] = (tid, field)
            return f

        if value == "long-arith":
            out.append("long v = %s;" % e_text(e, xn))
            st = [stored(0, 8, "before", expression=e)]
        elif value == "int-arith":
            out.append("int v = (int)%s;" % e_text(e, xn))
            st = [stored(0, 4, "before", expression=e)]
        elif value == "long-call":
            out.append("long v = foundry_sink(%s);" % e_text(e, xn))
            used.add("foundry_sink")
            facts += [{"kind": "calls", "callee": "foundry_sink"},
                      {"kind": "call-argument", "callee": "foundry_sink", "index": 0, "register": "x0",
                       "expression": manifest_expr(e, argn, envs), "_trace": (1, "v")}]
            st = [stored(0, 8, "before", call_result={"callee": "foundry_sink", "register": "x0",
                                                      "_trace": (1, "ret")})]
        elif value == "pair-arith":
            out.append("FPair v = { %s, %s };" % (e_text(e, xn), e_text(e2, xn)))
            st = [stored(0, 8, "a", expression=e), stored(8, 8, "b", expression=e2)]
        else:
            out.append("FPair v = foundry_make_pair(%s);" % e_text(e, xn))
            used.add("foundry_make_pair")
            facts += [{"kind": "calls", "callee": "foundry_make_pair"},
                      {"kind": "call-argument", "callee": "foundry_make_pair", "index": 0,
                       "register": "x0", "expression": manifest_expr(e, argn, envs),
                       "_trace": (14, "v")}]
            st = [stored(0, 8, "a", call_result={"callee": "foundry_make_pair", "register": "x0",
                                                 "_trace": (14, "a")}),
                  stored(8, 8, "b", call_result={"callee": "foundry_make_pair", "register": "x1",
                                                 "_trace": (14, "b")})]

        out.append(call)
        facts.append(dict(kind="calls", **cref))
        f = dict(kind="call-argument-address-of-local", **cref)
        f.update({"index": ptr_index, "register": ptr_reg,
                  "_trace": (tid, "on_stack")})
        facts.append(f)
        if second:
            f = dict(kind="call-argument", **cref)
            f.update({"index": 0, "register": "x2" if method else "x0",
                      "expression": manifest_expr(e_tag, argn, envs), "_trace": (tid, "k")})
            facts.append(f)
        facts += st

        def reduced(names):
            # The local reduced to one long, as C text or as an IR.
            if typ == "pair":
                return binop("+", leaf("v.a"), binop("*", leaf("v.b"), const(k_red)))
            return leaf("v")

        red_c = e_text(reduced(None), {"v": "v", "v.a": "v.a", "v.b": "v.b"})
        tail = ""
        if nb == "local":
            tail = " + w"
        elif nb == "buffer":
            tail = " + buf[3]"
        if after == "second-call":
            if typ == "pair":
                out.append("v.b = v.b + %d;" % k_mid)
            else:
                out.append("v = v ^ %d;" % k_mid)
            atid = AGAIN[typ]
            out.append("%s(&v);" % TRACE[atid][0])
            used.add(TRACE[atid][0])
            facts += [{"kind": "calls", "callee": TRACE[atid][0]},
                      {"kind": "call-argument-address-of-local", "callee": TRACE[atid][0],
                       "index": 0, "register": "x0", "_trace": (atid, "on_stack")}]
        if after in ("reload", "second-call"):
            out.append("return %s%s + %d;" % (red_c, tail, k_ret))
            dep = dict(kind="return-depends-on-call", **cref)
            if value in ("long-arith", "int-arith", "pair-arith") and after == "reload" and nb == "none":
                # What a render would claim if it forwarded the stored
                # value across the call. The run shows it is not returned.
                if typ == "pair":
                    fwd = binop("+", binop("+", e, binop("*", e2, const(k_red))), const(k_ret))
                    dep["not_expression"] = manifest_expr(fwd, argn, envs)
                elif typ == "long":
                    dep["not_expression"] = manifest_expr(binop("+", e, const(k_ret)), argn, envs)
                else:
                    samples_ = [{"inputs": {argn[k]: env[k] for k in sorted(e_leaves(e))},
                                 "value": wrap64(wrap32(e_eval(e, env)) + k_ret)} for env in envs]
                    dep["not_expression"] = {"text": "(sext32(%s) + %d)" % (e_text(e, argn), k_ret),
                                             "samples": samples_}
            facts.append(dep)
        elif after == "discard-expr":
            out.append("return %s;" % e_text(e_ret, xn))
            facts.append({"kind": "returns-expression",
                          "expression": manifest_expr(e_ret, argn, envs)})
        else:
            out.append("return %d;" % k_ret)
            facts.append({"kind": "returns-constant", "value": k_ret})

        unused = [nm for nm in DISTINCT_NAMES if nm not in used]
        for nm in r.shuffled(unused)[:3]:
            facts.append({"kind": "must-not-contain", "text": nm})

        sig = "long f0(long x)" if n == 1 else "long f0(long x, long y)"
        return {
            "block_ret": "long", "block_args": "long y",
            "source": [sig + " {"] + ["    " + l for l in out] + ["}"],
            "functions": [{"symbol": "_f0", "display": "f0", "facts": facts, "callable": True}],
        }


# ---------------------------------------------------------------------------
# Selection: all valid combinations, then greedy all-pairs.
# ---------------------------------------------------------------------------

def enumerate_space(fam, filters):
    names = [n for n, _ in fam.params]
    total, excluded, valid = 0, {}, []
    for combo in itertools.product(*[vals for _, vals in fam.params]):
        p = dict(zip(names, combo))
        if any(p[k] not in vs for k, vs in filters.items()):
            continue
        total += 1
        why = fam.invalid(p)
        if why:
            excluded[why] = excluded.get(why, 0) + 1
        else:
            valid.append(p)
    return total, excluded, valid


def pairs_of(p, names):
    return {((a, p[a]), (b, p[b])) for a, b in itertools.combinations(names, 2)}


def select_pairwise(fam, valid, seed):
    """Greedy all-pairs over the valid combinations only: a pair counts as
    required when some valid combination contains it, so the constraints
    never leave an unreachable pair."""
    names = [n for n, _ in fam.params]
    r = Rand("select|%s|%d" % (fam.name, seed))
    order = r.shuffled(range(len(valid)))
    sets = [pairs_of(valid[i], names) for i in order]
    need = set().union(*sets) if sets else set()
    total_pairs = len(need)
    chosen = []
    while need:
        best, gain = None, 0
        for i, s in enumerate(sets):
            g = len(s & need)
            if g > gain:
                best, gain = i, g
        chosen.append(order[best])
        need -= sets[best]
    return [valid[i] for i in chosen], total_pairs


def top_up(fam, valid, chosen, count, seed):
    r = Rand("topup|%s|%d" % (fam.name, seed))
    have = {json.dumps(p, sort_keys=True) for p in chosen}
    for i in r.shuffled(range(len(valid))):
        if len(chosen) >= count:
            break
        key = json.dumps(valid[i], sort_keys=True)
        if key not in have:
            have.add(key)
            chosen.append(valid[i])
    return chosen


# ---------------------------------------------------------------------------
# Building, content-addressed
# ---------------------------------------------------------------------------

class GeneratorBug(Exception):
    pass


def run_cmd(cmd, cwd=None, timeout=120):
    return subprocess.run(["nice", "-n", "15"] + cmd, cwd=cwd, capture_output=True,
                          text=True, timeout=timeout)


_toolchain = None


def toolchain():
    global _toolchain
    if _toolchain is None:
        _toolchain = run_cmd(["xcrun", "clang", "--version"]).stdout.splitlines()[0]
    return _toolchain


def variant_command(variant, arc):
    opt = variant.split(".")[0]
    cmd = ["xcrun", "clang", "-arch", "arm64", "-" + opt]
    cmd.append("-fobjc-arc" if arc else "-fno-objc-arc")
    # One install name for every variant: the default is the output path,
    # whose length changes the load commands and so the address of __text.
    # -reproducible: at -O0 the linker otherwise writes a random LC_UUID,
    # so two builds of one source differed in 48 bytes.
    cmd += ["-Wall", "-Werror", "-dynamiclib", "-install_name", "@rpath/case.dylib",
            "-Wl,-reproducible", "-lobjc"]
    if variant.endswith(".stripped"):
        # -x drops local symbols at link time: the block invoke functions,
        # the block helpers and the objc_msgSend$ selector stubs lose their
        # names while __text stays byte-identical to the unstripped twin.
        cmd.append("-Wl,-x")
    cmd += ["src/case.m", "src/support.m", "-o", "bin/%s.dylib" % variant]
    return cmd


def build_variant(case_dir, cache_dir, variant, cmd, stats):
    h = hashlib.sha256()
    h.update(toolchain().encode())
    h.update(json.dumps(cmd).encode())
    for name in sorted(os.listdir(os.path.join(case_dir, "src"))):
        h.update(name.encode())
        with open(os.path.join(case_dir, "src", name), "rb") as f:
            h.update(f.read())
    cached = os.path.join(cache_dir, h.hexdigest() + ".dylib")
    product = os.path.join(case_dir, "bin", variant + ".dylib")
    os.makedirs(os.path.dirname(product), exist_ok=True)
    if os.path.exists(cached):
        stats["cached"] += 1
    else:
        res = run_cmd(cmd, cwd=case_dir)
        if res.returncode != 0 or not os.path.exists(product):
            raise GeneratorBug("compile failed: %s\n%s\n%s" % (" ".join(cmd), res.stdout, res.stderr))
        stats["compiled"] += 1
        os.makedirs(cache_dir, exist_ok=True)
        tmp = cached + ".tmp%d" % os.getpid()
        shutil.copyfile(product, tmp)
        os.replace(tmp, cached)
        return
    shutil.copyfile(cached, product)


# ---------------------------------------------------------------------------
# Reading the binary: symbols, __text bytes, call targets
# ---------------------------------------------------------------------------

def text_section(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, _, _, _, ncmds = struct.unpack_from("<IiiII", data, 0)
    if magic != 0xFEEDFACF:
        raise GeneratorBug("not a thin 64-bit Mach-O: " + path)
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == 0x19:
            nsects = struct.unpack_from("<I", data, off + 64)[0]
            for i in range(nsects):
                s = off + 72 + i * 80
                sect = data[s:s + 16].rstrip(b"\0")
                seg = data[s + 16:s + 32].rstrip(b"\0")
                addr, sz, foff = struct.unpack_from("<QQI", data, s + 32)
                if seg == b"__TEXT" and sect == b"__text":
                    return addr, data[foff:foff + sz]
        off += size
    raise GeneratorBug("no __TEXT,__text in " + path)


def symbols(path):
    res = run_cmd(["xcrun", "nm", "-n", path])
    if res.returncode != 0:
        raise GeneratorBug("nm failed on %s: %s" % (path, res.stderr))
    out = []
    for line in res.stdout.splitlines():
        m = re.match(r"^([0-9a-f]{16}) (\S) (.+)$", line)
        if m:
            out.append((int(m.group(1), 16), m.group(2), m.group(3)))
    return out


def call_targets(path, syms):
    """symbol -> set of symbols it branches to with bl, or with b when the
    target is outside the function (a tail call). From llvm-objdump."""
    res = run_cmd(["xcrun", "llvm-objdump", "-d", "--no-show-raw-insn", path])
    if res.returncode != 0:
        raise GeneratorBug("objdump failed on %s: %s" % (path, res.stderr))
    by_addr = {}
    for a, t, n in syms:
        by_addr.setdefault(a, n)
    starts = sorted(a for a, t, n in syms if t in "tTsS")
    calls, cur = {}, None
    for line in res.stdout.splitlines():
        m = re.match(r"^([0-9a-f]+) <(.+)>:$", line)
        if m:
            cur = m.group(2)
            calls.setdefault(cur, set())
            continue
        m = re.match(r"^\s*([0-9a-f]+):\s+(bl|b)\s+0x([0-9a-f]+)", line)
        if m and cur:
            target = int(m.group(3), 16)
            if target in by_addr and by_addr[target] != cur:
                if m.group(2) == "bl" or target in starts:
                    calls[cur].add(by_addr[target])
    return calls


# ---------------------------------------------------------------------------
# Running the binary: one child process per dylib, because every dylib
# defines the same Objective-C classes.
# ---------------------------------------------------------------------------

RUNNER = r'''
import ctypes, json, sys
path, nargs, width = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
samples = json.loads(sys.argv[4])
lib = ctypes.CDLL(path)
f = lib.f0
f.restype = ctypes.c_long
f.argtypes = [ctypes.c_long] * nargs
out = []
for s in samples:
    lib.foundry_trace_reset()
    result = f(*s)
    n = ctypes.c_long.in_dll(lib, "foundry_trace_len").value
    arr = (ctypes.c_long * (n * width)).in_dll(lib, "foundry_trace")
    out.append({"arguments": s, "result": result,
                "trace": [list(arr[i * width:(i + 1) * width]) for i in range(n)]})
print(json.dumps(out))
'''


def run_native(path, nargs, samples):
    res = subprocess.run(["nice", "-n", "15", sys.executable, "-c", RUNNER, path, str(nargs),
                          str(TRACE_WIDTH), json.dumps(samples)],
                         capture_output=True, text=True, timeout=60)
    if res.returncode != 0:
        raise GeneratorBug("native run failed (exit %d) for %s:\n%s" % (res.returncode, path, res.stderr))
    return json.loads(res.stdout)


def decode_trace(raw, keep_offsets=False):
    out = []
    for e in raw:
        name, sel, fields = TRACE[e[0]]
        d = {"callee": name}
        if sel:
            d["selector"] = sel
        vals = {}
        for i, fname in enumerate(fields):
            if fname == "invoke_offset" and not keep_offsets:
                continue  # an address difference: it changes with the variant
            vals[fname] = BLOCK_KINDS.get(e[1 + i], "other") if fname == "block_kind" else e[1 + i]
        d["values"] = vals
        out.append(d)
    return out


# ---------------------------------------------------------------------------
# One case: write sources, build, confirm, write the manifest
# ---------------------------------------------------------------------------

def sample_inputs(nargs):
    # Small and non-negative: the generated arithmetic is signed C, and
    # these inputs cannot reach signed overflow or shift a negative value.
    xs = [3, 10, 41]
    ys = [5, 2, 9]
    return [[x] if nargs == 1 else [x, y] for x, y in zip(xs, ys)]


def write_if_changed(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        with open(path) as f:
            if f.read() == text:
                return
    with open(path, "w") as f:
        f.write(text)


def strip_private(obj):
    if isinstance(obj, dict):
        return {k: strip_private(v) for k, v in obj.items() if not k.startswith("_")}
    if isinstance(obj, list):
        return [strip_private(v) for v in obj]
    return obj


def make_case(fam, seed, index, params, out_dir, variants, stats, log, build=True):
    case_id = "%s-%d-%d" % (fam.name, seed, index)
    case_dir = os.path.join(out_dir, fam.name, case_id)
    nargs = fam.nargs(params)
    samples = sample_inputs(nargs)
    r = Rand("case|%d|%s|%d|%d|%s" % (GENERATOR_VERSION, fam.name, seed, index,
                                      json.dumps(params, sort_keys=True)))
    built = fam.build(params, r, samples)
    arc = params["arc"] == "on"

    header = SUPPORT_H % {"BLOCK_RET": built["block_ret"], "BLOCK_ARGS": built["block_args"]}
    args_kind = [k for k, v in ARG_DECL.items() if v == built["block_args"]][0]
    ret_kind = [k for k, v in RET_TYPE.items() if v == built["block_ret"]][0]
    run_body = "\n".join("    " + l for l in block_call_text("blk", args_kind, ret_kind, "x", "result"))
    support = SUPPORT_M % {"RUN_BODY": run_body}
    case_src = ("// Generated by foundry_gen.py version %d. Case %s.\n// Parameters: %s\n"
                "#import \"support.h\"\n\n%s\n"
                % (GENERATOR_VERSION, case_id, json.dumps(params, sort_keys=True),
                   "\n".join(built["source"])))
    write_if_changed(os.path.join(case_dir, "src", "support.h"), header)
    write_if_changed(os.path.join(case_dir, "src", "support.m"), support)
    write_if_changed(os.path.join(case_dir, "src", "case.m"), case_src)

    manifest = {
        "schema": SCHEMA, "generator_version": GENERATOR_VERSION,
        "family": fam.name, "seed": seed, "index": index, "parameters": params,
        "sources": ["src/case.m", "src/support.m", "src/support.h"],
        "variants": [{"name": v, "language": "objc", "command": variant_command(v, arc),
                      "product": "bin/%s.dylib" % v} for v in variants],
    }
    if not build:
        manifest["functions"] = strip_private(
            [{k: v for k, v in f.items() if k != "callable"} for f in built["functions"]])
        write_if_changed(os.path.join(case_dir, "case.json"), json.dumps(manifest, indent=1) + "\n")
        return case_id

    for v in manifest["variants"]:
        build_variant(case_dir, os.path.join(out_dir, ".cache"), v["name"], v["command"], stats)
    manifest["toolchain"] = toolchain()

    # ---- static evidence per variant ----
    info = {}
    for v in variants:
        path = os.path.join(case_dir, "bin", v + ".dylib")
        base_addr, text = text_section(path)
        info[v] = {"path": path, "text": text, "base": base_addr, "syms": symbols(path)}
    for v in variants:
        if v.endswith(".stripped"):
            twin = v.split(".")[0]
            if twin not in info:
                raise GeneratorBug("%s: variant %s needs its unstripped twin %s" % (case_id, v, twin))
            # A stripped variant has no local names, so its facts are
            # carried over from the twin. That is sound only when the code
            # is the same bytes at the same addresses.
            if info[v]["text"] != info[twin]["text"] or info[v]["base"] != info[twin]["base"]:
                raise GeneratorBug("%s: __text of %s differs from %s" % (case_id, v, twin))
            info[v]["named"] = info[twin]
        else:
            info[v]["named"] = info[v]
            info[v]["calls"] = call_targets(info[v]["path"], info[v]["syms"])

    # ---- native runs: every variant, every sample ----
    runs = {v: run_native(info[v]["path"], nargs, samples) for v in variants}
    ref = variants[0]
    for v in variants:
        for a, b in zip(runs[ref], runs[v]):
            if a["result"] != b["result"] or decode_trace(a["trace"]) != decode_trace(b["trace"]):
                raise GeneratorBug("%s: %s and %s disagree natively on %s: %s vs %s"
                                   % (case_id, ref, v, a["arguments"], a, b))

    functions = []
    helper = re.compile(r"^(___f0_block_invoke.*|___copy_helper_block_.*|___destroy_helper_block_.*|"
                        r"___Block_byref_object_(copy|dispose)_.*)$")
    listed = [f["symbol"] for f in built["functions"]]
    extra = sorted({n for v in variants for a, t, n in info[v]["named"]["syms"]
                    if t in "tT" and helper.match(n) and n not in listed})
    for f in built["functions"] + [{"symbol": s, "display": s[1:], "facts": [], "callable": False}
                                   for s in extra]:
        sym = f["symbol"]
        addresses = {}
        for v in variants:
            hit = [a for a, t, n in info[v]["named"]["syms"] if n == sym and t in "tT"]
            if hit:
                addresses[v] = "0x%x" % hit[0]
        if not addresses:
            # The function exists at no variant (a block inlined at every
            # level). Nothing can be claimed about it.
            log.append("%s: %s is emitted at no variant; dropped" % (case_id, sym))
            continue
        present = [v for v in variants if v in addresses]
        entry = {"symbol": sym, "display": f["display"]}
        if len(present) != len(variants):
            entry["variants"] = present
            log.append("%s: %s exists only at %s" % (case_id, sym, ",".join(present)))
        entry["addresses"] = addresses
        facts = []
        for fact in f["facts"]:
            ok = confirm_fact(case_id, fact, sym, present, info, runs, samples, addresses, log)
            if not ok:
                log.append("%s: %s fact %s dropped: confirmed at no variant"
                           % (case_id, sym, json.dumps(strip_private(fact), sort_keys=True)[:120]))
                continue
            fact = dict(fact)
            if ok != variants:
                fact["variants"] = ok
            facts.append(fact)
        entry["facts"] = facts
        if f["callable"]:
            decoded = [{"arguments": rr["arguments"], "result": rr["result"],
                        "trace": decode_trace(rr["trace"])} for rr in runs[ref]]
            entry["run"] = decoded[0]
            entry["runs"] = decoded
        functions.append(entry)
    manifest["functions"] = strip_private(functions)
    write_if_changed(os.path.join(case_dir, "case.json"), json.dumps(manifest, indent=1) + "\n")
    return case_id


def trace_values(run, tid, field):
    fields = TRACE[tid][2]
    return [e[1 + fields.index(field)] for e in run["trace"] if e[0] == tid]


def confirm_fact(case_id, fact, sym, present, info, runs, samples, addresses, log):
    """The variants (a subset of `present`) at which the binary was seen to
    satisfy the fact. A dynamic disagreement is a generator bug: the fact
    was derived from the source, so the binary contradicting it means the
    generator's model of its own source is wrong."""
    kind = fact["kind"]

    def bug(msg):
        raise GeneratorBug("%s: %s: fact %s: %s" % (case_id, sym, kind, msg))

    def each_run(check):
        for v in present:
            for i, rr in enumerate(runs[v]):
                check(v, i, rr)

    if kind == "calls":
        target = ("_objc_msgSend$" + fact["selector"]) if "selector" in fact else "_" + fact["callee"]
        ok = []
        for v in present:
            calls = info[v]["named"]["calls"].get(sym, set())
            if target in calls:
                ok.append(v)
        if ok != present:
            log.append("%s: %s calls %s only at %s" % (case_id, sym, target, ",".join(ok) or "no variant"))
        return ok
    if kind == "must-not-contain":
        # Justified by the source: the name is used neither by the function
        # nor by a block it creates. Confirmed against the call targets.
        text = fact["text"]
        for v in present:
            for t in info[v]["named"]["calls"].get(sym, set()):
                if text in t:
                    bug("%s does call %s at %s" % (sym, t, v))
        return present
    if kind == "call-argument":
        tid, field = fact["_trace"]

        def check(v, i, rr):
            got = trace_values(rr, tid, field)
            want = fact["expression"]["samples"][i]["value"]
            if not got or any(g != want for g in got):
                bug("at %s sample %d: observed %s, expression gives %s" % (v, i, got, want))
        each_run(check)
        return present
    if kind == "call-argument-address-of-local":
        tid, field = fact["_trace"]

        def check(v, i, rr):
            got = trace_values(rr, tid, field)
            if got != [1]:
                bug("at %s sample %d: on_stack observed %s" % (v, i, got))
        each_run(check)
        return present
    if kind == "stored-before-call":
        tid, field = fact["_trace"]

        def check(v, i, rr):
            got = trace_values(rr, tid, field)
            if "expression" in fact:
                want = [fact["expression"]["samples"][i]["value"]]
            else:
                stid, sfield = fact["call_result"]["_trace"]
                want = trace_values(rr, stid, sfield)
            if len(got) != 1 or got != want:
                bug("at %s sample %d: pointee observed %s, expected %s" % (v, i, got, want))
        each_run(check)
        return present
    if kind == "returns-constant":
        each_run(lambda v, i, rr: rr["result"] == fact["value"] or bug(
            "at %s: returned %s" % (v, rr["result"])))
        return present
    if kind == "returns-expression":
        each_run(lambda v, i, rr: rr["result"] == fact["expression"]["samples"][i]["value"] or bug(
            "at %s sample %d: returned %s" % (v, i, rr["result"])))
        return present
    if kind == "return-depends-on-call":
        if "not_expression" in fact:
            each_run(lambda v, i, rr: rr["result"] != fact["not_expression"]["samples"][i]["value"] or bug(
                "at %s sample %d the forwarded value IS returned" % (v, i)))
            for i, s in enumerate(fact["not_expression"]["samples"]):
                s["observed"] = runs[present[0]][i]["result"]
        return present
    if kind == "block-literal":
        tid = fact["_trace"][0]
        ok = []
        for v in present:
            good = True
            for rr in runs[v]:
                kinds = trace_values(rr, tid, "block_kind")
                offs = trace_values(rr, tid, "invoke_offset")
                if len(kinds) != 1 or BLOCK_KINDS.get(kinds[0]) != fact["storage"]:
                    bug("at %s the block observed was %s, source says %s"
                        % (v, [BLOCK_KINDS.get(k, k) for k in kinds], fact["storage"]))
                named = {n: a for a, t, n in info[v]["named"]["syms"]}
                inv = named.get(fact["invoke"])
                if inv is None or offs[0] != inv - named["_foundry_barrier"]:
                    good = False
            if good:
                ok.append(v)
        return ok
    bug("no confirmation is implemented for this kind")


# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

def parse_filters(fam, items):
    known = dict(fam.params)
    filters = {}
    for item in items or []:
        if "=" not in item:
            sys.exit("--params wants key=value, got %r" % item)
        k, v = item.split("=", 1)
        if k not in known:
            sys.exit("unknown parameter %r for %s (have: %s)" % (k, fam.name, ", ".join(known)))
        for one in v.split(","):
            if one not in known[k]:
                sys.exit("unknown value %r for %s (have: %s)" % (one, k, ", ".join(known[k])))
            filters.setdefault(k, set()).add(one)
    return filters


def cmd_generate(a):
    fams = sorted(FAMILIES) if a.family == "all" else [a.family]
    variants = a.variants.split(",")
    for v in variants:
        if v not in ALL_VARIANTS:
            sys.exit("unknown variant %r (have: %s)" % (v, ", ".join(ALL_VARIANTS)))
    failures = 0
    for name in fams:
        fam = FAMILIES[name]
        filters = parse_filters(fam, a.params) if a.family != "all" else {}
        total, excluded, valid = enumerate_space(fam, filters)
        if a.exhaustive:
            chosen, how = list(valid), "exhaustive"
        else:
            chosen, npairs = select_pairwise(fam, valid, a.seed)
            how = "pairwise, covering all %d reachable value pairs" % npairs
            base = len(chosen)
            if a.count and a.count > base:
                chosen = top_up(fam, valid, chosen, a.count, a.seed)
                how += ", topped up from %d with %d seeded extra" % (base, len(chosen) - base)
        print("%s: %d combinations%s, %d excluded as invalid, %d valid, %d selected (%s)"
              % (name, total, " after --params" if filters else "", sum(excluded.values()),
                 len(valid), len(chosen), how))
        for why, n in sorted(excluded.items()):
            print("    excluded %d: %s" % (n, why))
        stats = {"compiled": 0, "cached": 0}
        log, ids, bugs = [], [], 0
        for index, p in enumerate(chosen):
            try:
                ids.append(make_case(fam, a.seed, index, p, a.out, variants, stats, log,
                                     build=not a.no_build))
            except GeneratorBug as e:
                failures += 1
                bugs += 1
                print("GENERATOR BUG in %s-%d-%d %s:\n%s" % (name, a.seed, index, json.dumps(p), e),
                      file=sys.stderr)
        print("    %d cases written, %d variants compiled, %d taken from the cache, %d generator bugs"
              % (len(ids), stats["compiled"], stats["cached"], bugs))
        if log:
            print("    %d notes on restricted facts and functions:" % len(log))
            for line in log:
                print("      " + line)
    return 1 if failures else 0


def iter_cases(out, family_name):
    for fam in sorted(os.listdir(out)):
        if fam.startswith((".", "_")) or (family_name not in ("all", fam)):
            continue
        d = os.path.join(out, fam)
        if not os.path.isdir(d):
            continue
        for case in sorted(os.listdir(d), key=lambda s: (len(s), s)):
            path = os.path.join(d, case, "case.json")
            if os.path.exists(path):
                with open(path) as f:
                    yield os.path.join(d, case), json.load(f)


def cmd_render(a):
    """Render every variant and report every non-zero exit, empty output
    and function the symbol table has but the render does not."""
    problems, rendered = [], 0
    for case_dir, m in iter_cases(a.out, a.family):
        case_id = os.path.basename(case_dir)
        dest = os.path.join(a.out, "_renders", m["family"], case_id)
        os.makedirs(dest, exist_ok=True)
        for v in m["variants"]:
            product = os.path.join(case_dir, v["product"])
            try:
                res = subprocess.run(["nice", "-n", "15", a.swiftdc, "disasm", product, "--" + a.view],
                                     capture_output=True, text=True, timeout=a.timeout)
                rc, out, err = res.returncode, res.stdout, res.stderr
            except subprocess.TimeoutExpired:
                rc, out, err = "timeout", "", ""
            rendered += 1
            with open(os.path.join(dest, "%s.%s.txt" % (v["name"], a.view)), "w") as f:
                f.write(out)
            if rc != 0:
                problems.append("%s %s: exit %s: %s" % (case_id, v["name"], rc, err.strip()[:200]))
            if not out.strip():
                problems.append("%s %s: empty output" % (case_id, v["name"]))
                continue
            for fn in m["functions"]:
                if v["name"] not in fn.get("variants", [x["name"] for x in m["variants"]]):
                    continue
                # The empty-result rule: the symbol table (or the twin's)
                # shows the function, so the render must have a body for it.
                names = [fn["symbol"], "sub_" + fn["addresses"][v["name"]][2:]]
                if not any(re.search(r"^%s \{" % re.escape(n), out, re.M) for n in names):
                    problems.append("%s %s: no render of %s (%s)"
                                    % (case_id, v["name"], fn["symbol"], fn["addresses"][v["name"]]))
    print("rendered %d variants into %s" % (rendered, os.path.join(a.out, "_renders")))
    print("%d problems" % len(problems))
    for p in problems:
        print("  " + p)
    return 1 if problems else 0


def cmd_params(a):
    for name in sorted(FAMILIES):
        print(name)
        for k, vals in FAMILIES[name].params:
            print("    %s: %s" % (k, ", ".join(vals)))
    print("variants: " + ", ".join(ALL_VARIANTS))
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("generate", help="generate, compile, confirm and write manifests")
    g.add_argument("--family", default="all", choices=sorted(FAMILIES) + ["all"])
    g.add_argument("--seed", type=int, default=1)
    g.add_argument("--out", required=True)
    g.add_argument("--exhaustive", action="store_true", help="every valid combination")
    g.add_argument("--params", action="append", metavar="key=value[,value]",
                   help="keep only combinations with these values (needs --family)")
    g.add_argument("--count", type=int, default=0,
                   help="top the pairwise set up to this many cases with seeded extras")
    g.add_argument("--variants", default=",".join(ALL_VARIANTS))
    g.add_argument("--no-build", action="store_true",
                   help="write sources and an unconfirmed manifest only")
    g.set_defaults(fn=cmd_generate)
    r = sub.add_parser("render", help="render every variant with swiftdc")
    r.add_argument("--out", required=True)
    r.add_argument("--swiftdc", required=True)
    r.add_argument("--family", default="all")
    r.add_argument("--view", default="structured", choices=["structured", "pseudo"])
    r.add_argument("--timeout", type=int, default=120)
    r.set_defaults(fn=cmd_render)
    p = sub.add_parser("params", help="list the parameter spaces")
    p.set_defaults(fn=cmd_params)
    a = ap.parse_args()
    sys.exit(a.fn(a))


if __name__ == "__main__":
    main()
