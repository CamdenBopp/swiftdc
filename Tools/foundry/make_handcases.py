#!/usr/bin/env python3
"""Write and build a handful of hand-made cases in the brief's layout, so the
consumers can be run before the generators exist.

    python3 make_handcases.py <out-dir>

`sample/` holds true manifests. `selftest/` holds one case whose manifest is
false on purpose and one that names a function that does not exist: they
prove the `wrong`, `unjustified` and `not-located` paths fire.
"""
import json
import os
import subprocess
import sys

OBJC = r'''#import <Foundation/Foundation.h>
// hand-objc: one message send, one ivar store, one branch between a send and a constant.
__attribute__((weak)) long opaque_sink(long v) { return v * 3; }
@interface HBox : NSObject { @public long _count; }
- (long)consume:(long)v;
- (void)setTwo;
- (long)pick:(long)x;
@end
@implementation HBox
// TRUE: return opaque_sink(v + 1)
- (long)consume:(long)v { return opaque_sink(v + 1); }
// `mov w8,#2; str x8,[x0,#8]`. TRUE: self->_count = 2
- (void)setTwo { _count = 2; }
// TRUE: x > 5 ? [self consume:x] : 42
- (long)pick:(long)x { if (x > 5) return [self consume:x]; return 42; }
@end
// TRUE: return 42
__attribute__((noinline)) long h_const(void) { return 42; }
// TRUE: return opaque_sink(x) + 3
__attribute__((noinline)) long h_call(long x) { return opaque_sink(x) + 3; }
// TRUE: return [b consume:7]
__attribute__((noinline)) long h_send(HBox *b, long x) { return [b consume:7]; }
'''

C = r'''// hand-c: constants at three widths, a call with constant arguments, a loop.
__attribute__((weak)) long opaque2(long a, long b) { return a - b; }
// `mov w0,#-1`: x0 reads 0xffffffff. TRUE: return -1 (int)
__attribute__((noinline)) int c_minus_one(void) { return -1; }
// TRUE: return 0x123456789a
__attribute__((noinline)) long c_wide(void) { return 0x123456789aL; }
// TRUE: return 0 on both paths
__attribute__((noinline)) long c_zero(long x) { if (opaque2(x, 1) > 4) return 0; opaque2(x, 2); return 0; }
// TRUE: return opaque2(9, 4)
__attribute__((noinline)) long c_args(void) { return opaque2(9, 4); }
// TRUE: opaque2(i, 1) for i in 0..<n; return n > 0 ? n : 0 ... the count of calls
__attribute__((noinline)) long c_loop(long n) { long s = 0; for (long i = 0; i < n; i++) s += opaque2(i, 1); return s; }
'''

SWIFT = r'''// hand-swift: a field store, an opaque call, a constant return.
public final class Tank {
    public var level: Int = 0
    public var limit: Int = 0
    public init() {}
    // TRUE: self.level = 7
    @inline(never) public func fill() { level = 7 }
    // TRUE: self.limit = 9; self.level = 3
    @inline(never) public func reset() { limit = 9; level = 3 }
}
@inline(never) @_optimize(none) public func swOpaque(_ v: Int) -> Int { v &* 5 }
// TRUE: return 77
@inline(never) public func swConst() -> Int { 77 }
// TRUE: return swOpaque(11) &+ 1
@inline(never) public func swCall() -> Int { swOpaque(11) &+ 1 }
'''


def write_case(out, family, seed, index, parameters, source_name, source, variants, functions):
    cid = "%s-%d-%d" % (family, seed, index)
    d = os.path.join(out, family, cid)
    os.makedirs(os.path.join(d, "src"), exist_ok=True)
    os.makedirs(os.path.join(d, "bin"), exist_ok=True)
    with open(os.path.join(d, "src", source_name), "w") as f:
        f.write(source)
    for v in variants:
        subprocess.run(["nice", "-n", "15"] + v["command"], cwd=d, check=True)
    manifest = {"schema": 1, "family": family, "seed": seed, "index": index, "parameters": parameters,
                "sources": ["src/" + source_name], "variants": variants, "functions": functions}
    with open(os.path.join(d, "case.json"), "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    return d


def clang(level, src, objc):
    cmd = ["xcrun", "clang", "-arch", "arm64", "-" + level]
    if objc:
        cmd += ["-fobjc-arc", "-framework", "Foundation"]
    return {"name": level, "language": "objc" if objc else "c",
            "command": cmd + ["-dynamiclib", "src/" + src, "-o", "bin/%s.dylib" % level],
            "product": "bin/%s.dylib" % level}


def swiftc(level, src, module):
    return {"name": level, "language": "swift",
            "command": ["xcrun", "swiftc", "-parse-as-library", "-" + level, "-emit-library",
                        "-module-name", module, "src/" + src, "-o", "bin/%s.dylib" % level],
            "product": "bin/%s.dylib" % level}


def swift_symbols(case_dir, product, wanted):
    """Mangled symbol for each demangled name, read from the built image."""
    names = subprocess.run(["xcrun", "nm", "-j", os.path.join(case_dir, product)], stdout=subprocess.PIPE, check=True).stdout.decode().split("\n")
    names = [n for n in names if n.startswith("_$s")]
    demangled = subprocess.run(["xcrun", "swift-demangle"], input="\n".join(names).encode(), stdout=subprocess.PIPE, check=True).stdout.decode().split("\n")
    table = dict(zip(demangled, names))
    return {w: table[w] for w in wanted}


def main():
    out = os.path.abspath(sys.argv[1])
    sample, selftest = os.path.join(out, "sample"), os.path.join(out, "selftest")
    objc_functions = [
        {"symbol": "-[HBox consume:]", "display": "-[HBox consume:]",
         "facts": [{"kind": "calls", "callee": "opaque_sink"}]},
        {"symbol": "-[HBox setTwo]", "display": "-[HBox setTwo]",
         "facts": [{"kind": "stores-field", "field": "_count", "value": 2},
                   {"kind": "must-not-contain", "text": "_count = 3"}]},
        {"symbol": "-[HBox pick:]", "display": "-[HBox pick:]",
         "facts": [{"kind": "calls", "callee": "objc_msgSend", "selector": "consume:"}]},
        {"symbol": "_h_const", "display": "h_const",
         "facts": [{"kind": "returns-constant", "value": 42}], "run": {"arguments": [], "result": 42}},
        {"symbol": "_h_call", "display": "h_call",
         "facts": [{"kind": "calls", "callee": "opaque_sink"}], "run": {"arguments": [4], "result": 15}},
        {"symbol": "_h_send", "display": "h_send",
         "facts": [{"kind": "calls", "callee": "objc_msgSend", "selector": "consume:", "arguments": [7]}]},
    ]
    for level in (["O0", "Os"], ["O1", "O2"]):
        write_case(sample, "hand-objc", 1, 0 if level[0] == "O0" else 1, {"levels": "+".join(level), "send": "stub"},
                   "case.m", OBJC, [clang(l, "case.m", True) for l in level], objc_functions)
    write_case(sample, "hand-c", 1, 0, {"shape": "constants"}, "case.c", C,
               [clang(l, "case.c", False) for l in ("O0", "O2", "Os")], [
        {"symbol": "_c_minus_one", "display": "c_minus_one",
         "facts": [{"kind": "returns-constant", "value": -1, "bits": 32}], "run": {"arguments": [], "result": -1}},
        {"symbol": "_c_wide", "display": "c_wide",
         "facts": [{"kind": "returns-constant", "value": 0x123456789a}]},
        {"symbol": "_c_zero", "display": "c_zero",
         "facts": [{"kind": "returns-constant", "value": 0}, {"kind": "calls", "callee": "opaque2"}],
         "run": {"arguments": [9], "result": 0}},
        {"symbol": "_c_args", "display": "c_args",
         "facts": [{"kind": "calls", "callee": "opaque2", "arguments": [9, 4]}], "run": {"arguments": [], "result": 5}},
        {"symbol": "_c_loop", "display": "c_loop",
         "facts": [{"kind": "calls", "callee": "opaque2"}, {"kind": "must-not-contain", "text": "opaque2(9, 4)"}],
         "run": {"arguments": [4], "result": 2}},
    ])
    swift_variants = [swiftc(l, "case.swift", "HandSwift") for l in ("Onone", "O", "Osize")]
    d = write_case(sample, "hand-swift", 1, 0, {"shape": "class-store"}, "case.swift", SWIFT, swift_variants, [])
    names = swift_symbols(d, "bin/O.dylib", ["HandSwift.Tank.fill() -> ()", "HandSwift.Tank.reset() -> ()",
                                             "HandSwift.swConst() -> Swift.Int", "HandSwift.swCall() -> Swift.Int",
                                             "HandSwift.swOpaque(Swift.Int) -> Swift.Int"])
    opaque = names["HandSwift.swOpaque(Swift.Int) -> Swift.Int"]
    write_case(sample, "hand-swift", 1, 0, {"shape": "class-store"}, "case.swift", SWIFT, swift_variants, [
        {"symbol": names["HandSwift.Tank.fill() -> ()"], "display": "HandSwift.Tank.fill() -> ()",
         "facts": [{"kind": "stores-field", "field": "level", "value": 7}]},
        {"symbol": names["HandSwift.Tank.reset() -> ()"], "display": "HandSwift.Tank.reset() -> ()",
         "facts": [{"kind": "stores-field", "field": "limit", "value": 9},
                   {"kind": "stores-field", "field": "level", "value": 3},
                   {"kind": "must-not-contain", "text": "self.level = 9"}]},
        {"symbol": names["HandSwift.swConst() -> Swift.Int"], "display": "HandSwift.swConst() -> Swift.Int",
         "facts": [{"kind": "returns-constant", "value": 77}]},
        {"symbol": names["HandSwift.swCall() -> Swift.Int"], "display": "HandSwift.swCall() -> Swift.Int",
         "facts": [{"kind": "calls", "callee": "HandSwift.swOpaque(Swift.Int) -> Swift.Int", "symbol": opaque,
                    "arguments": [11]}]},
    ])
    # The self-test: every fact below is FALSE about the source, or names
    # something absent, so each must come back wrong / unjustified / not-located.
    write_case(selftest, "selftest-false", 1, 0, {"purpose": "false-manifest"}, "case.m", OBJC,
               [clang("Os", "case.m", True)], [
        {"symbol": "_h_const", "display": "h_const", "facts": [{"kind": "returns-constant", "value": 41}]},
        {"symbol": "-[HBox setTwo]", "display": "-[HBox setTwo]",
         "facts": [{"kind": "stores-field", "field": "_count", "value": 5}]},
        {"symbol": "-[HBox pick:]", "display": "-[HBox pick:]",
         "facts": [{"kind": "must-not-contain", "text": "return 42"}]},
        {"symbol": "_h_send", "display": "h_send",
         "facts": [{"kind": "calls", "callee": "objc_msgSend", "selector": "consume:", "arguments": [8]}]},
        {"symbol": "_h_call", "display": "h_call",
         "facts": [{"kind": "calls", "callee": "never_called"}, {"kind": "made-up-kind"}]},
        {"symbol": "_h_absent", "display": "h_absent", "facts": [{"kind": "returns-constant", "value": 1}]},
    ])
    print("wrote", sample, "and", selftest)


if __name__ == "__main__":
    main()
