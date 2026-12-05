"""Shared pieces of the foundry consumers: rendering with a cache, splitting a
render into functions, and the independent evidence (nm, LC_FUNCTION_STARTS,
llvm-objdump) the verdicts are checked against.

Standard library only. Nothing here writes outside the cache directory.
"""
import hashlib
import json
import os
import re
import struct
import subprocess
import time

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_CACHE = os.path.join(HERE, "cache")
RENDER_TIMEOUT = 60

# view name -> extra arguments after `disasm <dylib>`
VIEWS = {
    "plain": [],
    "pseudo": ["--pseudo"],
    "structured": ["--structured"],
    "cfg": ["--cfg"],
    "json": ["--json"],
}
TEXT_VIEWS = ["plain", "pseudo", "structured", "cfg"]

_sha_memo = {}


def sha256(path):
    """sha256 of a file, memoised on (path, size, mtime)."""
    st = os.stat(path)
    key = (os.path.abspath(path), st.st_size, st.st_mtime_ns)
    if key not in _sha_memo:
        h = hashlib.sha256()
        with open(path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        _sha_memo[key] = h.hexdigest()
    return _sha_memo[key]


class Render:
    """One run of a tool: exit code, output, and whether it timed out."""

    def __init__(self, rc, out, err, timed_out, seconds, cached=False):
        self.rc, self.out, self.err = rc, out, err
        self.timed_out, self.seconds, self.cached = timed_out, seconds, cached

    @property
    def failed(self):
        return self.timed_out or self.rc != 0

    def failure(self):
        if self.timed_out:
            return "timeout after %d s" % RENDER_TIMEOUT
        if self.rc < 0:
            return "killed by signal %d" % -self.rc
        if self.rc != 0:
            last = (self.err or "").strip().splitlines()[-1:]
            return "exit %d%s" % (self.rc, ": " + last[0] if last else "")
        return None


def _run(argv, timeout):
    start = time.time()
    try:
        p = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
        return Render(p.returncode, p.stdout.decode("utf-8", "replace"),
                      p.stderr.decode("utf-8", "replace"), False, time.time() - start)
    except subprocess.TimeoutExpired as e:
        return Render(-9, (e.stdout or b"").decode("utf-8", "replace"),
                      (e.stderr or b"").decode("utf-8", "replace"), True, time.time() - start)
    except OSError as e:
        return Render(127, "", str(e), False, time.time() - start)


def cached_run(key_parts, argv, cache_dir=None, timeout=RENDER_TIMEOUT):
    """Run argv once per key. Only a clean exit is cached: a failure is run
    again next time, so a crash verdict is always from a run of this session."""
    cache_dir = cache_dir or DEFAULT_CACHE
    key = hashlib.sha256("\0".join(key_parts).encode()).hexdigest()
    base = os.path.join(cache_dir, key[:2], key)
    if os.path.exists(base + ".out"):
        with open(base + ".out", encoding="utf-8", errors="replace") as f:
            return Render(0, f.read(), "", False, 0.0, cached=True)
    r = _run(argv, timeout)
    if not r.failed:
        os.makedirs(os.path.dirname(base), exist_ok=True)
        tmp = base + ".tmp%d" % os.getpid()
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(r.out)
        os.replace(tmp, base + ".out")
    return r


def render(swiftdc, dylib, view, cache_dir=None, function=None):
    """Render one view of one image. The cache key is (binary sha256, dylib
    sha256, view): neither path is part of it."""
    if view == "lab":
        argv = [swiftdc, "lab", dylib, "--function=" + function]
        parts = [sha256(swiftdc), sha256(dylib), "lab", function]
    else:
        argv = [swiftdc, "disasm", dylib] + VIEWS[view]
        parts = [sha256(swiftdc), sha256(dylib), view]
        if function:
            argv.append("--function=" + function)
            parts.append(function)
    return cached_run(parts, argv, cache_dir)


# ---------------------------------------------------------------- Mach-O

MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGICS = (0xCAFEBABE, 0xCAFEBABF)
LC_SEGMENT_64 = 0x19
LC_FUNCTION_STARTS = 0x26


def is_macho(path):
    try:
        with open(path, "rb") as f:
            head = f.read(4)
    except OSError:
        return False
    if len(head) < 4:
        return False
    return struct.unpack("<I", head)[0] == MH_MAGIC_64 or struct.unpack(">I", head)[0] in FAT_MAGICS


def function_starts(path):
    """Addresses from LC_FUNCTION_STARTS of a thin arm64 image, read from the
    load commands here (no tool involved). None when the file is not a thin
    64-bit Mach-O or has no such command."""
    with open(path, "rb") as f:
        data = f.read()
    if len(data) < 32 or struct.unpack_from("<I", data, 0)[0] != MH_MAGIC_64:
        return None
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    text_vm = None
    starts = None
    for _ in range(ncmds):
        if off + 8 > len(data):
            return None
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == LC_SEGMENT_64:
            name = data[off + 8:off + 24].rstrip(b"\0")
            if name == b"__TEXT":
                text_vm = struct.unpack_from("<Q", data, off + 24)[0]
        elif cmd == LC_FUNCTION_STARTS:
            starts = struct.unpack_from("<II", data, off + 8)
        if size == 0:
            return None
        off += size
    if starts is None or text_vm is None:
        return None
    pos, end = starts[0], starts[0] + starts[1]
    address, out = text_vm, []
    while pos < end:
        delta, shift = 0, 0
        while pos < end:
            byte = data[pos]
            pos += 1
            delta |= (byte & 0x7F) << shift
            shift += 7
            if not byte & 0x80:
                break
        if delta == 0:
            break
        address += delta
        out.append(address)
    return out


def nm_text_symbols(path, cache_dir=None, sections=("__text",)):
    """{symbol: address} for symbols defined in a __TEXT section (by default
    only __text, where functions are), from `nm -m`."""
    r = cached_run([sha256(path), "nm-m"], ["xcrun", "nm", "-m", path], cache_dir)
    out = {}
    if r.failed:
        return out
    for line in r.out.splitlines():
        m = re.match(r"^([0-9a-f]{16}) \(__TEXT,(\w+)\) (?:weak )?(?:private )?(?:non-)?external (?:\([^)]*\) )?(?:\[[^\]]*\] )?(.*)$", line)
        if m and m.group(2) in sections:
            out[m.group(3)] = int(m.group(1), 16)
    return out


_CALL_RE = re.compile(r"^\s*([0-9a-f]+):\t(?:[0-9a-f]{2} ){3}[0-9a-f]{2}\s+(bl|b)\t(.*)$")


def objdump_calls(path, cache_dir=None):
    """{address: target symbol} for every `bl`/`b` whose target llvm-objdump
    names: a direct symbol, a quoted symbol, or `symbol stub for: _name`.
    This is the checker's evidence for where a call site is; it does not come
    from swiftdc."""
    r = cached_run([sha256(path), "objdump-macho-d"],
                   ["xcrun", "llvm-objdump", "--macho", "-d", path], cache_dir)
    calls = {}
    if r.failed:
        return calls
    for line in r.out.splitlines():
        m = _CALL_RE.match(line)
        if not m:
            continue
        operand = m.group(3).strip()
        stub = re.search(r"; symbol stub for: (.+)$", operand)
        if stub:
            target = stub.group(1).strip()
        elif operand.startswith('"') and operand.endswith('"'):
            target = operand[1:-1]
        elif re.match(r"^[_$A-Za-z.\-+\[]", operand) and not operand.startswith("0x"):
            target = operand.split(" ; ")[0].strip()
        elif re.fullmatch(r"0x[0-9a-f]+", operand):
            target = operand      # no symbol at the target (a stripped image): resolved by the caller
        else:
            continue
        calls[int(m.group(1), 16)] = target
    return calls


def objdump_function(path, name, cache_dir=None):
    """The llvm-objdump lines of one function, for a report's proof."""
    r = cached_run([sha256(path), "objdump-macho-d"],
                   ["xcrun", "llvm-objdump", "--macho", "-d", path], cache_dir)
    lines, on = [], False
    for line in r.out.splitlines():
        if not line.startswith((" ", "\t")):
            on = line.rstrip(":") == name and line.endswith(":")
            continue
        if on:
            lines.append(line)
    return lines


# ---------------------------------------------------------- splitting views

def split_functions(view, text):
    """[(name, [lines])] in output order. Lines that belong to no function
    are returned under the name '' so a difference there is still seen."""
    out, current, stray = [], None, []
    lines = text.splitlines()
    if view in ("structured", "pseudo"):
        for line in lines:
            if current is None:
                if line.endswith(" {") and not line.startswith((" ", "\t", "//")):
                    current = (line[:-2], [])
                elif line.strip():
                    stray.append(line)
            elif line == "}":
                out.append(current)
                current = None
            else:
                current[1].append(line)
        if current is not None:
            out.append(current)
    else:
        for line in lines:
            if line and not line.startswith((" ", "\t")):
                m = re.match(r"^(.*?):(?:  // .*)?$", line)
                if m:
                    current = (m.group(1), [])
                    out.append(current)
                    continue
                stray.append(line)
            elif current is not None:
                if line.strip():
                    current[1].append(line)
            elif line.strip():
                stray.append(line)
    if stray:
        out.append(("", stray))
    return out


def keyed(functions):
    """{(name, occurrence): lines}, so two functions of one name stay apart."""
    seen, out = {}, {}
    for name, lines in functions:
        n = seen.get(name, 0)
        seen[name] = n + 1
        out[(name, n)] = lines
    return out


# ------------------------------------------------------------------- cases

def load_cases(root):
    """Every case under root: a directory holding case.json, at any depth.
    root itself may be one case. Returns [(case_dir, manifest)] sorted."""
    found = []
    if os.path.isfile(os.path.join(root, "case.json")):
        dirs = [root]
    else:
        dirs = []
        for base, subdirs, files in os.walk(root):
            subdirs.sort()
            if "case.json" in files:
                dirs.append(base)
                subdirs[:] = []
    for d in sorted(dirs):
        try:
            with open(os.path.join(d, "case.json")) as f:
                found.append((d, json.load(f)))
        except (OSError, ValueError) as e:
            found.append((d, {"_error": "unreadable case.json: %s" % e}))
    return found


def case_id(manifest, case_dir):
    if "seed" in manifest and "index" in manifest and "family" in manifest:
        return "%s-%s-%s" % (manifest["family"], manifest["seed"], manifest["index"])
    return os.path.basename(os.path.normpath(case_dir))


def source_size(case_dir, manifest):
    total = 0
    for s in manifest.get("sources", []):
        try:
            total += os.path.getsize(os.path.join(case_dir, s))
        except OSError:
            pass
    return total


def macho_files(root):
    """Mach-O files directly in a plain directory (no manifest), sorted."""
    out = []
    for name in sorted(os.listdir(root)):
        p = os.path.join(root, name)
        if os.path.isfile(p) and not os.path.islink(p) and is_macho(p):
            out.append(p)
    return out


def strip_underscore(symbol):
    return symbol[1:] if symbol.startswith("_") else symbol
