#!/usr/bin/env python3
"""Does LIEF read each Mach-O the way swiftdc's parser does?

    SWIFTDC_PARSER_DUMP=<dir> SWIFTDC_PARSER_INPUTS=<list of paths> \
        swift test --filter dumpWhatTheParserReadsForAnIndependentCheck
    python3 -I Tools/lief-check.py <dir>          # needs `pip install lief`

The opt-in test writes what the Mach-O stack under swiftdc reads of each
listed image: segments, the symbol table, every bind and rebase by the
file offset of its slot, and where sampled addresses lie in the file.
This reads the same images with LIEF, an independent parser, and prints
every disagreement. Run it when the Mach-O dependencies change.

List the `Fixtures/Sample/slidsegments*` executables among the inputs:
they are the images where a fixup slot's file offset and memory offset
differ. Keying a slot by its memory offset passes on every fixture dylib
and fails on three of those (seen 2026-12-29).

Two differences are expected and are not counted: a symbol value LIEF
prints unsigned and swiftdc signed, and an address in a segment's zero
fill, where LIEF computes an offset and swiftdc answers that no file
bytes hold it.

Exits 1 on a disagreement.
"""
import collections, json, os, sys, lief
lief.logging.disable()
ours_dir = sys.argv[1]
tot = collections.Counter(); bad = []
def note(kind, path, detail):
    tot["DIFF " + kind] += 1
    if len(bad) < 60: bad.append((kind, os.path.basename(path), detail))
for name in sorted(os.listdir(ours_dir), key=lambda n: int(n.split(".")[0])):
    d = json.load(open(os.path.join(ours_dir, name))); path = d["path"]
    fat = lief.MachO.parse(path)
    if fat is None: tot["lief cannot parse"] += 1; continue
    b = fat.at(0); base = b.imagebase; tot["images"] += 1
    # segments
    theirs = [[s.name, s.virtual_address, s.virtual_size, s.file_offset, s.file_size] for s in b.segments]
    tot["segments"] += len(theirs)
    if theirs != d["segments"]: note("segments", path, (d["segments"], theirs))
    segs = theirs
    def off(va):
        for n, a, vs, fo, fs in segs:
            if a <= va < a + vs: return fo + (va - a) if va - a < fs else -1
        return -1
    # symbols (the symbol table)
    mine = collections.Counter((n, v % (1 << 64)) for n, v in d["symbols"])
    their = collections.Counter((s.name, s.value) for s in b.symbols if s.origin == lief.MachO.Symbol.ORIGIN.SYMTAB)
    tot["symbols"] += sum(mine.values())
    if mine != their:
        note("symbols", path, (list((mine - their).items())[:3], list((their - mine).items())[:3], sum(mine.values()), sum(their.values())))
    # binds
    mb = {int(k): v for k, v in d["binds"]}
    tb = {}
    for x in b.bindings:
        if x.has_symbol: tb[off(x.address)] = x.symbol.name
    tot["binds"] += len(mb); tot["binds lief"] += len(tb)
    if mb != tb:
        only_m = sorted(set(mb) - set(tb))[:3]; only_t = sorted(set(tb) - set(mb))[:3]
        diff = [(k, mb[k], tb[k]) for k in mb if k in tb and mb[k] != tb[k]][:3]
        note("binds", path, (len(mb), len(tb), [(k, mb[k]) for k in only_m], [(k, tb[k]) for k in only_t], diff))
    # rebases (chained images carry the target; opcode ones only the slot)
    mr = {int(k): v for k, v in d["rebases"]}
    tr = {}
    for r in b.relocations:
        if isinstance(r, lief.MachO.RelocationFixup): tr[off(r.address)] = r.target - base
        elif isinstance(r, lief.MachO.RelocationDyld): tr[off(r.address)] = None
    tot["rebases"] += len(mr); tot["rebases lief"] += len(tr)
    if set(mr) != set(tr) or any(tr[k] is not None and tr[k] != mr[k] for k in mr if k in tr):
        only_m = sorted(set(mr) - set(tr))[:3]; only_t = sorted(set(tr) - set(mr))[:3]
        diff = [(k, mr[k], tr[k]) for k in mr if k in tr and tr[k] is not None and mr[k] != tr[k]][:3]
        note("rebases", path, (len(mr), len(tr), only_m, only_t, diff))
    # address to file offset, by LIEF's own conversion where it answers
    for va, mo in d["places"]:
        tot["places"] += 1
        expect = off(va)
        if mo != expect: note("places", path, (va, mo, expect)); continue
        got = b.virtual_address_to_offset(va)
        if isinstance(got, int):
            if mo == -1: tot["places in zero fill, lief gives an offset"] += 1
            elif got != mo: note("places vs lief conversion", path, (va, mo, got))
            else: tot["places agree with lief conversion"] += 1
        else: tot["places lief declines"] += (1); 
for k in sorted(tot): print("%-45s %d" % (k, tot[k]))
for row in bad: print(row)
sys.exit(1 if bad else 0)
