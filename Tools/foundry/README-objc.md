# foundry_gen.py: Objective-C and C case generator

Generates families of valid Objective-C sources from a seed, compiles each
at four optimization levels with and without local symbols, runs every
build natively, and writes a `case.json` whose facts were each checked
against the binary. Python 3 standard library only.

Files here:

- `foundry_gen.py`: the tool (`generate`, `render`, `params`).
- `digest.py`: prints each case's source beside swiftdc's render of its
  functions, one block per distinct render. For reading.
- `selftest.py`: 12 mutations proving the confirmations fail when a fact
  is false.
- `sample/`: 30 `objc-blocks` and 30 `objc-local-escape` cases, seed 7,
  with renders under `sample/_renders/`.

## Commands

    # both families, pairwise, topped up to 30 cases each, all 8 variants
    python3 foundry_gen.py generate --seed 7 --out sample --count 30

    # one family; pairwise only (24 and 30 cases at seed 7)
    python3 foundry_gen.py generate --family objc-blocks --seed 7 --out out

    # every valid combination of a filtered space
    python3 foundry_gen.py generate --family objc-blocks --seed 3 --out out \
        --exhaustive --params storage=global --params invocation=direct,method

    # fewer variants; sources and an unconfirmed manifest only
    python3 foundry_gen.py generate --seed 7 --out out --variants O0,O2,O2.stripped
    python3 foundry_gen.py generate --seed 7 --out out --no-build

    # render every variant, report non-zero exits, empty output and any
    # manifest function the render has no body for
    python3 foundry_gen.py render --out sample --swiftdc /path/to/swiftdc

    python3 foundry_gen.py params            # the parameter spaces
    python3 digest.py sample objc-blocks 3 7 # read cases 3 and 7
    python3 selftest.py /some/scratch/dir    # 12 mutations, about 30 s

`generate` prints, per family, how many combinations exist, how many were
excluded as invalid and why, how many were selected, how many variants
were compiled or taken from the cache, and a note for every function or
fact restricted to some variants. It exits 1 if any case hit a generator
bug: a compile failure, a native crash, variants that disagree natively,
or a fact the binary contradicts. Nothing is skipped silently.

Compiles run one at a time under `nice -n 15`. A full 60-case run is 480
links (about 2 minutes); a rerun with a warm cache takes about 1 minute,
nearly all of it native runs and `nm`/`objdump`.

## Layout

    <out>/<family>/<family>-<seed>-<index>/
        case.json
        src/case.m  src/support.m  src/support.h
        bin/O0.dylib … bin/Os.dylib  bin/O0.stripped.dylib … bin/Os.stripped.dylib
    <out>/.cache/<sha256>.dylib          content-addressed products
    <out>/_renders/<family>/<case>/<variant>.structured.txt   (render only)

The cache key is the SHA-256 of the clang version line, the command and
every file under `src/`. Each variant's command is relative to the case
directory, so it can be re-run with `cd <case> && <command>`.

The same seed and generator version give byte-identical sources,
manifests and dylibs. Checked: a second run over the cache and a fresh
build in another directory both reproduced all 720 files of the sample.
Random draws come from SHA-256, not Python's `random`, so the result does
not depend on the Python version. The manifest records addresses and so
also depends on the toolchain, which it names in `toolchain`.

## Optimization and stripping are variants, not parameters

The task listed optimization level and stripping among the things to
vary. Every case is built at all of them (`O0`, `O1`, `O2`, `Os`, and each
again as `<level>.stripped`), so those two axes are covered exhaustively
and the pairwise selection runs over the source-shaping parameters only.
`--variants` narrows the set. A stripped variant needs its unstripped
twin in the same run.

A stripped variant is linked with `-Wl,-x`, which removes local symbols:
the block invoke functions, the block copy and dispose helpers and the
`objc_msgSend$selector` stubs lose their names. The generator checks that
`__text` is byte-identical and at the same address as the twin's, and
only then carries the twin's names and facts over. Every variant uses the
install name `@rpath/case.dylib` for this reason: the default install
name is the output path, and a longer path moved `__text` by 8 bytes.

## The opaque support file

`src/support.m` is a second translation unit in the same link (no LTO),
so the compiler of `case.m` cannot see into any callee. That is the
justification for most facts: a call to an external function cannot be
deleted, its arguments must be in their ABI registers at the call, and
memory whose address it receives must hold the source's value at the
call. Every support callee also appends a record to `foundry_trace`
(arguments, pointees, whether a pointer is in a caller's frame, a block's
class and invoke pointer), which is how a native run observes what the
binary did.

All support arithmetic is unsigned. The generated arithmetic in `case.m`
is ordinary signed C, and the three sample inputs are small and
non-negative so no sample reaches signed overflow or shifts a negative
value.

## Families

`objc-blocks` (1,440 combinations, 864 valid): `storage` (global, stack,
heap), `captures` (none, scalar, object, struct, byref), `arguments`
(none, integer, object, struct), `returns` (void, scalar, object,
struct16), `invocation` (direct, method, stored), `arc` (on, off).

- direct: `blk(args)` in the function. Under ARC a stack block is held in
  an `__unsafe_unretained` local, because a strong local would copy it to
  the heap.
- method: the block goes to `-[FRecv run:with:]` in the support file,
  which builds the arguments, calls it and reduces the result.
- stored: the block is written to the external global `foundry_slot`,
  `foundry_barrier()` is called, and the block is called through the
  global, which the compiler must reload.

Excluded: no captures with stack or heap storage (192), because a block
literal that captures nothing is always a global block; captures with
global storage (384), because a capturing block cannot be global.

`objc-local-escape` (4,800 combinations, 4,320 valid): `value`
(long-arith, int-arith, long-call, pair-arith, pair-call: what is stored
in the local), `callee` (c-function, method), `position` (the pointer is
the first or second argument), `arith` (addmul, shiftxor, subor, wide,
twoarg), `after` (reload, discard-expr, discard-const, second-call),
`neighbors` (none, a second escaping local, a 24-byte buffer), `nargs`
(1, 2), `arc`.

Excluded: `arith=twoarg` with `nargs=1` (480), because the arithmetic
reads a second parameter.

Selection is greedy all-pairs over the valid combinations: a pair of
values is required when some valid combination contains it, so a
constraint never leaves an unreachable pair. Seed 7 covers the 175 pairs
of `objc-blocks` in 24 cases and the 266 of `objc-local-escape` in 30.
`--count N` adds seeded distinct valid combinations up to N.

## Manifest additions

Beyond the brief's schema:

- `generator_version`, `toolchain` at the top level.
- per function, `addresses`: variant name to the function's address
  (hex). Use it to find a function in a stripped variant, where swiftdc
  names it `sub_<hex>`.
- per function, `variants`: present only when the function is not
  emitted at every variant (a block invoke function inlined away at -O1
  and above). A function emitted at no variant is left out.
- per function, `runs`: every native run (three inputs). `run` is the
  first. Each has `trace`, the ordered support calls with the observed
  values, e.g. `{"callee": "foundry_take_ptr", "values": {"on_stack": 1,
  "before": 29}}`. Results and traces were identical at all 8 variants,
  or the case would have been rejected.
- Functions with no facts (`___copy_helper_block_*`,
  `___destroy_helper_block_*`, `___Block_byref_object_*`) are listed so a
  checker covers them for crashes and empty renders.

`index` on a fact counts source-level arguments from 0; `register` is the
AArch64 register that holds it (`x0`… for a C call, `x2`… for a message
send, after self and `_cmd`).

### Expressions

`expression` (and `not_expression`) is

    {"text": "((arg0 * 5) + 9)",
     "samples": [{"inputs": {"arg0": 3}, "value": 24}, …]}

`text` is fully parenthesised over decimal integers, the leaves below and
`+ - * ^ | & << >>`, evaluated in 64-bit two's complement (`>>`
arithmetic). `sext32(e)` appears in one place, for a 32-bit local. The
leaves:

- `argN`: the function's Nth integer argument register on entry. In a
  block invoke function `arg0` is the block and the block's own
  arguments start at `arg1`; a 16-byte struct argument takes two.
- `capture32`, `capture40`: the 64-bit words at offsets 32 and 40 of the
  block literal `arg0` points to (the first captured values, after the
  32-byte block header).

A checker should not compare text. It should evaluate what the render
shows at the sample inputs and compare with `value`: the compiler
rewrites `x * 5` as `x + (x << 2)` and `(x << 5) ^ 31` as an OR, and
swiftdc prints what the binary does.

## Fact kinds

For each: what it means, how the generator justifies it, how it was
confirmed on every case of the sample, and how a checker can test it.

`calls` `{callee, selector?}` (from the brief). The function calls this
C function, or sends this selector. Justified: the callee is external to
the TU and the call is unconditional. Confirmed per variant from
`llvm-objdump`: a `bl` (or a tail `b`) to `_callee` or to the
`_objc_msgSend$selector` stub inside the function; a variant where that
is not seen is removed from the fact's `variants`, and a fact seen
nowhere is dropped with a note. Checker: the render names the callee or
selector (`recovered`); the call is shown with an unknown callee
(`declined`); the function renders with no trace of the call, or names a
different callee at that site (`wrong`).

`must-not-contain` `{text}` (from the brief). The text names a support
function or selector that neither the function nor a block it creates
uses. No candidate name is a substring of another. Justified from the
source; confirmed against the objdump call targets of the function at
every variant. Checker: the text appearing in the function's render is a
misattributed callee (`wrong`).

`returns-constant` `{value}` (from the brief). Justified from the source
(`return K;`), confirmed by the native result at every variant and input.

`returns-expression` `{expression}`. The function's integer result is
this function of its arguments. Confirmed by the native result. Checker:
evaluate the rendered return value at the samples; a different value is
`wrong`, `?` is `declined`.

`call-argument` `{callee, selector?, index, register, expression}`. At
the call, that argument has this value. Justified by the ABI: the callee
is opaque, so the value must be in the register. Confirmed natively: the
callee logged the argument it received, at every variant and input. In a
block invoke function the inputs are the block's own arguments and
captured words; when the block was inlined into its creator the
observation came from the inlined copy, and the fact about the
out-of-line function rests on the source and the block ABI (capture
offsets 32 and 40 were read in the disassembly of `objc-blocks-7-10` at
-O0 and -O2). Checker: evaluate the rendered argument at the samples.

`call-argument-address-of-local` `{callee, selector?, index, register}`.
The argument is the address of a local in the calling frame. Confirmed
natively: the callee saw a pointer above its own frame and within 64 KB.
Checker: the render shows a frame address there (swiftdc prints
`local_<offset>`), not a constant, an argument or a heap value.

`stored-before-call` `{callee, selector?, index, register, offset, size,
expression | call_result}`. When the call is made, the `size` bytes at
`offset` from the pointer argument hold either `expression` or the value
an earlier call returned: `call_result` is `{callee, register}`, with
`x0` and `x1` for the two words of a 16-byte struct return. For
`size` 4 the sample values are sign-extended 32-bit. Justified: the
address escapes to an opaque callee, so the store cannot be removed or
moved after the call. Confirmed natively: the callee logged the pointee
before modifying it. Checker: a render that shows a store to that local
before the call must store an equivalent value; no rendered store is
`declined`; a different value, or a store placed after the call, is
`wrong`.

`return-depends-on-call` `{callee, selector?, not_expression?}`. The
result is computed from memory the callee wrote or from its return
value, so it is not a closed form of the arguments that the decompiler
could know. `not_expression`, when present, is the value a render would
show if it forwarded the stored value across the call; each sample
carries `value` (the forwarded value) and `observed` (the real result),
and the generator checked they differ at every variant and input.
Checker: a rendered return that is a pure function of `argN` and
evaluates to `value` rather than `observed` is `wrong`.

`block-literal` `{storage, invoke}`. Emitted for the method and stored
invocations, where the block reaches the support file. The function
hands over a block of this class (`stack`, `global`, `heap` after
`copy`) whose invoke function is the named symbol; its address per
variant is in that function's `addresses`. Confirmed natively at every
variant: the support file logged the block's `isa` and its invoke
pointer, which equals the symbol's address from `nm`. Checker: a render
that names a different function as the block's body is `wrong`.

## Limits

- Two families, one function per case, integer `long` arguments only.
- No fact covers a callee's receiver, an object argument's value or the
  `x1` half of a 16-byte struct return.
- `block-literal` is not emitted for the direct invocation: nothing
  observes the block, and at -O1 and above the compiler may delete it.
- The sample inputs are three small non-negative values. An expression
  that agrees with the truth at all three is accepted by a
  sample-evaluating checker.
- The generator is not a checker: `render` reports only exits, empty
  output and missing bodies.
