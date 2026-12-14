# foundry_gen_swift.py

Generates families of Swift sources from a seed, compiles every variant with
the real toolchain, and writes a `case.json` per case that says what the
source does. Python 3 standard library only. Compiles run one at a time under
`nice -n 15`.

## Commands

    # generate, compile and write manifests (all-pairs selection)
    python3 foundry_gen_swift.py gen --family swift-enum  --seed 7 --out out
    python3 foundry_gen_swift.py gen --family swift-async --seed 7 --out out --count 30

    # see the selection without building
    python3 foundry_gen_swift.py gen --family swift-enum --seed 7 --out out --list

    # every valid combination of a slice
    python3 foundry_gen_swift.py gen --family swift-enum --seed 7 --out out \
        --exhaustive --params cases=257,300 --params op=store --params storage=global

    # render every variant, report non-zero exits, empty output and functions
    # the symbol table has but the render does not
    python3 foundry_gen_swift.py render --out out --swiftdc /path/to/swiftdc [--views structured,pseudo]

    # triage the renders against the manifests (a reading aid, not the checker)
    python3 foundry_gen_swift.py scan --out out [--show 'WRONG?,missing,declined,recovered']

`gen` prints, per family: the size of the parameter space, how many
combinations were excluded as invalid (with the reason for each group), how
many survive `--params`, and how many were selected. It then prints the
compiles run and reused, every fact it restricted or dropped, and every
generator failure. It exits 1 on a generator failure.

`--params key=value[,value]` filters the valid combinations; repeat it for
several keys. `--exhaustive` takes all of them instead of an all-pairs cover.
`--count N` tops an all-pairs selection up to N cases with seeded random
valid combinations (the async space covers its pairs in 15).

## Layout

    out/<family>/<family>-<seed>-<index>/
        case.json
        src/case.swift          (+ src/oc.h, src/oc.m when an ObjC callee is used)
        bin/O0.dylib  O2.dylib  Os.dylib          -Onone, -O, -Osize
        bin/O0.stripped.dylib  ...                `strip -x` of each
        render/<variant>.<view>.txt               written by `render`
    out/.cache/<sha256>/                          build cache

`index` is the rank of the combination among the valid combinations of the
whole space, so a case id names the same case under pairwise, `--exhaustive`
and `--params`. Sources and manifest are a pure function of the generator
version, family, seed and index (and, for the facts read from the binary, the
toolchain, which the manifest records).

The cache key is the toolchain version, the command lines and the bytes of
every file under `src/`. An unchanged case costs a file copy.

## Families

`swift-enum`: a no-payload enum `Kind` and one operation on it.

| parameter | values |
|---|---|
| cases | 2, 3, 7, 256, 257, 300 (a 1-byte tag up to 256, 2 bytes above) |
| raw | none, int-offset (raw = tag + 1), int-scrambled (a derangement: each raw value is another case's tag), string |
| storage | class-field, struct-field, arg-class-field, global |
| op | store, select-store (`c ? .X : .Y`), eq (`==`), match (`if case`), order (`<`), pass (argument of a noinline function), return (result of one) |
| pick | first, mid, last: which case X is |
| control | none, optional (`Kind?` field), payload (single-payload enum field), byte (integer field holding X's tag) |
| layout | enum-first, after-int, after-byte |

Excluded: `order` with a raw type (no synthesized Comparable), `order` with
the first case (constant false), `mid` of a 2-case enum, a field layout for a
global.

Every case has `pick(_:)`, `code(_:)` and three or four `@_cdecl` functions
(`run_bits`, `run_roundtrip`, `run_primary`, `run_nilbits`). `gen` calls them
through ctypes in a child process at -Onone, -O and -Osize and compares the
results with its own model of the source. `run_bits` returns the stored bits
of a case, so the claim "tag = declaration index" is observed, not assumed.

`swift-async`: one async function `f0`.

| parameter | values |
|---|---|
| awaits | 0, 1, 2, 3 await sites in the source |
| shape | straight, branch, loop (where the last await sits) |
| throws | no, yes |
| isolation | nonisolated, actor |
| live | none, int, object: a local read after the last await |
| callee | swift (a noinline async function), objc (an imported completion-handler method), mixed |

Excluded: any variation of shape, live or callee with no await; mixed with
fewer than two awaits; a loop with nothing live (the counter always is).

`run_f0` runs `f0` to completion from a synchronous `@_cdecl` function
(detached task, semaphore), so async cases have an executable oracle too, and
the generator's model is checked against it at all three levels.

## Manifest: additions to the shared schema

Top level: `generator`, `generator-version`, `toolchain`, `module`, and for
`swift-enum` an `enums` table:

    "enums": {"Kind": {"size": 1, "raw-type": "Int",
                       "cases": [["name", tag, raw], ...],
                       "optional-none-bits": 7}}        (observed, control=optional)

Variant: `command` is the swiftc invocation; `commands` is the full ordered
list to run with the case directory as cwd (clang for `oc.m`, swiftc, and
`strip` for a stripped variant); `stripped-from` names the base variant.

Function:

- `addresses`: `{variant: "0x…"}` of the entry, from `nm` of the unstripped
  variant. A stripped variant has its base's addresses (the generator checks
  the `__text` bytes are identical before a stripped variant inherits anything).
- `async`: true, and `funclets`: per variant, each resume funclet's symbol,
  address and kind (`await` for `TQ`, `suspend` for `TY`). A fact on an async
  function is about the entry and its funclets together.
- `cdecl`: true for a C-ABI entry; `implementation` names the Swift function
  behind it. `run` is the first observed call and `runs` is all of them;
  `run-variants` lists where they were observed (identical in each).
- `display` is the full demangled name, which is the header swiftdc prints.
  For a `cdecl` entry swiftdc prints the symbol (`_run_bits`).

Fact: `variants` lists where it holds. `evidence` gives, per base variant, the
instruction that was matched.

## Fact kinds

How a fact is justified, in general: every subject function is `public` and
`@inline(never)` and its operation writes to memory that escapes, returns a
value or calls an opaque function. The generator then confirms the operation
in the disassembly of each variant and lists only the variants where it found
it. The match is a linear scan over the function's instructions, good enough
to say "this operation is here"; it is not a dataflow proof. The executable
oracle is the second leg: `run_primary` shows the function has the effect the
source says at every level.

| kind | fields | meaning | how it is justified | how to check a render |
|---|---|---|---|---|
| `stores-enum-case` | enum, case, tag, raw, target, field, width | the function stores case X to the enum-typed location | a `strb`/`strh` whose source register holds the tag; `run_primary` | the case name: recovered. The tag as a number, `?` or raw memory: declined. Another case's name, or a different number (the raw value, say): wrong |
| `stores-enum-select` | enum, target, condition, then, else | stores `c ? .X : .Y` | a byte or half store exists (the tags may be computed, not loaded); `run_primary` | both names in the right arms: recovered. Swapped arms or other names: wrong |
| `compares-enum-case` | enum, case, tag, op (`==`, `<`), subject, form | the function tests the location against case X | `cmp reg, #tag` (`cbz` for tag 0; `#tag-1` for `<`). Missing at -Onone for `==`, which calls the derived `==` | as for a store |
| `passes-enum-case` | enum, case, tag, callee, argument | case X is argument N of the call | at the `bl`/`b` to the callee, w0 holds the tag | as for a store, on the call's argument |
| `returns-enum-case` | enum, case, tag | the function returns case X | at `ret`, w0 holds the tag | as for a store, on the return |
| `calls` | callee, callee-display, selector, awaited | the function calls it | a branch to the callee's symbol, or the selector's `objc_msgSend$` stub | brief's meaning |
| `enum-cases-only` | enum, allowed | the source of this function names only these cases, and nothing it inlines names another | from the source text: the body has constants and noinline calls only. Not emitted for `==` on a raw-valued enum (the inlined `rawValue` covers every case) or for a `switch` over the enum (range tests name boundary cases truthfully) | a render that names any other case of the enum (`.name`) is wrong. An empty list means no case may be named: the controls |
| `stores-optional-enum` | enum, target, payload | stores `Optional<Kind>`: `.some(X)` or nil (`payload` null) | from the source | with `enum-cases-only`: nil must not read as a case |
| `stores-constant` | target, value, width | an integer field is set to a number equal to X's tag | a store of that constant | the number must stay a number |
| `suspension-count` | count, await-resumes, sil | the function has `count` resume funclets | the funclet symbols `…TQn_`/`…TYn_` in the unstripped binary, and the same total from final SIL (`hop_to_executor` + applies of `@async` callees + `await_async_continuation`). Dropped for a variant where the two disagree. One fact per distinct count; the count changes with the level | a render that states a different count is wrong; one that states none is declined |
| `source-awaits` | count, shape | await sites in the source | from the source. Informational: not a count of anything in the binary | none |
| `must-not-contain` | text | brief's meaning. `throw` on a function that is not `throws` and calls nothing that throws | from the source | brief's meaning |

## What `gen` treats as a generator bug

A compile failure, a missing or ambiguous symbol, a run that fails, a run
result that differs from the generator's model or between levels, and a
stripped variant whose `__text` differs from its base. Each is printed and
makes the exit code 1.
