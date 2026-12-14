# Fixture foundry

Generates families of valid C, Objective-C and Swift sources from a seed,
compiles them with the real toolchain, and checks swiftdc's render against a
manifest the generator wrote beside the source. It looks for wrong renders
nobody has gone looking for, and for fixtures that kill a surviving mutant.

It adds to the hand-written fixtures in `Fixtures/Sample`. It does not
replace them: a finding here is reduced, promoted to a named fixture and
guarded by an ordinary test.

Python 3 standard library only. Nothing here runs in `swift test`.

| Tool | Does | Details |
|---|---|---|
| `foundry_gen.py` | Objective-C and C families (`objc-blocks`, `objc-local-escape`) | [README-objc.md](README-objc.md) |
| `foundry_gen_swift.py` | Swift families (`swift-enum`, `swift-async`) | [README-swift.md](README-swift.md) |
| `foundry_check.py` | verdict for every function at every variant | [README-check.md](README-check.md) |
| `foundry_diff.py` | compares two swiftdc binaries over the same cases | [README-check.md](README-check.md) |
| `foundry_min.py` | shrinks a case while a predicate still holds | [README-check.md](README-check.md) |
| `foundry_promote.py` | writes a fixture source, `build.sh` stanza and test from a case | [README-check.md](README-check.md) |

## A run

    SWIFTDC=.build-release/release/swiftdc
    python3 Tools/foundry/foundry_gen.py generate --family objc-blocks --seed 7 --out /tmp/f/objc
    python3 Tools/foundry/foundry_gen_swift.py gen --family swift-enum --seed 7 --out /tmp/f/swift
    python3 Tools/foundry/foundry_check.py $SWIFTDC /tmp/f/objc --report /tmp/f/objc.json
    python3 Tools/foundry/foundry_check.py $SWIFTDC /tmp/f/swift --report /tmp/f/swift.json

Compiles run one at a time under `nice -n 15`. Use a release swiftdc copied
out of `.build-release`, so a later build cannot change it mid-run. The
checker exits 2 when any function is `wrong` or `crash`.

`--params key=value[,value]` keeps only the combinations with those values.
A value the family does not have selects nothing, and the generator then
writes no output directory: list the valid values first (`params` in
`foundry_gen.py`, `gen --list` in `foundry_gen_swift.py`).

## Layout of a case

Under `<out>/<family>/<case-id>/`:

    case.json             the manifest
    src/…                 the source files
    bin/<variant>.dylib   one per variant: O0, O1, O2, Os, O2.stripped, …

`case-id` is `<family>-<seed>-<index>`. The same seed and generator version
produce byte-identical sources and manifest.

    {
      "schema": 1,
      "family": "objc-blocks",
      "seed": 7, "index": 12,
      "parameters": {"storage": "stack", "captures": "scalar"},
      "sources": ["src/case.m"],
      "variants": [{"name": "O2", "language": "objc",
                    "command": ["xcrun", "clang", "…"], "product": "bin/O2.dylib"}],
      "functions": [
        {"symbol": "_f0", "display": "f0",
         "facts": [
           {"kind": "calls", "callee": "objc_msgSend", "selector": "consume:"},
           {"kind": "returns-constant", "value": 42},
           {"kind": "must-not-contain", "text": "self.count = 2"}
         ],
         "run": {"arguments": [3], "result": 8}}
      ]
    }

A fact is a statement about the source that must hold in the binary at every
variant listed for it. The generator emits a fact only where it can justify
it: the function is shaped so the operation cannot be removed (noinline, an
opaque callee, a value that escapes), or the fact was confirmed in the
compiled binary before it went into the manifest. Anything else is left out.
`run` is a native call whose result was observed. Each generator's README
lists its fact kinds, how it justifies each and how the checker tests it.

## Verdicts

| Verdict | Meaning |
|---|---|
| `recovered` | every checked fact is in the render |
| `declined` | the render says `?`, stays raw, or omits the fact without contradicting it |
| `wrong` | the render contradicts a fact |
| `crash` | non-zero exit, a signal, a timeout, or empty output where the symbol table shows functions |

`wrong` and `crash` are the findings. `declined` is allowed by the project's
rule and is only counted.

## What it has found

The async header's resume funclet count, fixed in efecd5db: a chain that
stopped short at -Onone still printed a total.

## Limits

- `foundry_diff.py` has compared two real builds, never a build with a
  mutant applied. Using it to pick the case that kills a surviving mutant is
  untried.
- `foundry_promote.py` writes a test file nobody has compiled. Read and
  build what it writes before trusting it.
- Nine of the checker's `wrong` branches have never fired on a real render.
  `make_tampered.py` and `make_handcases.py` exercise them on hand-made
  input only.
- The checker matches render text, because `disasm --json` carries no typed
  callee or facts (`json-typed-facts` in [docs/issues.md](../../docs/issues.md)).
  A change to render wording can move a verdict.
- A verdict of `recovered` says the listed facts are present. It says
  nothing about the rest of the body.
