# Foundry consumers

Four tools that read case directories in the layout of [README.md](README.md). Python 3
standard library only. Run them from this directory. They read a swiftdc
binary and the cases; they write only under this directory (`cache/`,
`reports/`, `minwork/`), unless you pass `--report`, `--cache` or `--work`.

    SWIFTDC=.build-release/release/swiftdc

## foundry_check.py

    python3 foundry_check.py $SWIFTDC <cases-dir> [--run] [--report out.json]
    python3 foundry_check.py $SWIFTDC <one-case-dir> --function _f0 --variant O2 --expect wrong   # a predicate
    python3 foundry_check.py $SWIFTDC <plain-dir-of-Mach-O>      # no manifest: the empty-result rule only

It prints a text summary and writes a JSON report (default
`reports/check-<swiftdc sha>.json`). Exit status: 2 when there is a `wrong`
or `crash`, else 0; with `--expect V`, 0 only when some function got verdict V.

Each function at each variant gets the worst status of its facts:

| verdict | meaning |
|---|---|
| `recovered` | every checked fact is in the render |
| `declined` | a fact is missing, `?`, or not a form the checker can judge, and nothing contradicts it |
| `wrong` | the render contradicts a fact |
| `crash` | the render exited non-zero, was killed by a signal, ran past 60 s, printed no functions while `nm` or `LC_FUNCTION_STARTS` list some, or left out a function that `nm` places in `__TEXT,__text` |

Three more statuses are bookkeeping about the manifest, not about swiftdc,
and are never findings: `unjustified` (llvm-objdump shows the binary does not
hold the fact, for example no call to the named callee), `unchecked` (no
checker for the kind, or a malformed fact) and `not-located` (neither `nm`
nor the render has the symbol, so "nothing there" is agreed by the oracle).

The summary counts verdicts per family, per variant, per family and variant,
per parameter value, and lists every parameter value and variant cell that
holds a `wrong` or `crash`, so a cluster shows as one line.

### What is checked against what

swiftdc's `disasm --json` exposes, per instruction, `controlFlow`,
`branchTarget`, `arguments` (the typed `Instruction.callArguments`) and
`statement` (the rendered statement of that one instruction). It does not
expose `Instruction.callee` or `Instruction.facts`. `lab` prints the typed
callee (`DisassembledFunction.calleeName(of:)`) per call. So:

| read from | typed? | used for |
|---|---|---|
| `lab --function=<name>`, the `→ callee` of each call | typed (`Instruction.callee`) | which callee swiftdc fixed at each call site |
| `--json` `arguments` | typed | argument values at a call site |
| `--json` `statement` | text, but one instruction's own statement at a known address | returns, field stores, the store before a call, selectors of a plain `objc_msgSend` |
| `--json` `annotation`, leading `→ name` | text | callee only when `lab` prints nothing for the function (recorded as `calleeSource: json-annotation`) |
| `--structured` body | text | `must-not-contain`, `must-contain`, `block-literal`, the single return of `returns-expression` |
| `--pseudo` body | text | `must-not-contain` |

Independent evidence, never from swiftdc: `nm -m` (where a function is),
`LC_FUNCTION_STARTS` parsed from the load commands in Python (how many
functions an image has), and `llvm-objdump --macho -d` (which symbol each
`bl`/`b` targets).

### Fact kinds

Every fact may carry `"variants": [...]`; it is skipped elsewhere.

| kind | fields | recovered | wrong | otherwise |
|---|---|---|---|---|
| `calls` | `callee`, optional `selector`, `symbol` (linker symbol when `callee` is a demangled name), `arguments` (list, `null` = any), `match: "contains"` | a call site where the typed callee is `callee` (or `objc_msgSend$selector`; or plain `objc_msgSend` whose statement shows the selector) | a site objdump resolves to exactly that symbol, where swiftdc fixed another callee; the function's only send rendered with another selector; a listed argument rendered as a different literal | `unjustified` when objdump shows no such call; else declined |
| `returns-constant` | `value`, optional `bits` | every rendered return is that literal | any rendered return is another literal (modulo `bits`; with no `bits`, a value equal in the low 32 bits is declined, since `mov w0, #-1` reads `0xffffffff`) | declined |
| `must-not-contain` | `text`, optional `view` | the text is in neither `--structured` nor `--pseudo` | it is in one | |
| `must-contain` | `text`, optional `view` | in `--structured` | never | declined |
| `stores-field` | `field`, optional `value`, `object`, `bits` | a statement `x.field = value` / `x->_field = value` | every store to the field holds another literal | declined |
| `call-argument` | `callee`, `selector`, `register` (`x3`) or `index`, `expression` | the rendered argument evaluates to the sample values | it evaluates and differs at every site | declined |
| `call-argument-address-of-local` | as above | the argument renders as `local_N` | it renders as a literal or `argN` | declined |
| `stored-before-call` | as above plus `offset`, `size`, `expression` or `call_result` | the last `local_N = E` before the call evaluates to the samples (or is a call result) | E evaluates and differs | declined; offset ≠ 0 is always declined |
| `returns-expression` | `expression` | the function's one body-level return evaluates to the samples | it evaluates and differs | declined (also when there are several returns: each holds only on its path) |
| `return-depends-on-call` | `callee`, optional `not_expression` | the return shows `rN` or the callee | the return evaluates equal to `not_expression`, or is a literal | declined |
| `block-literal` | `invoke` | the invoke symbol is named in the body | never | declined |
| `suspension-count` | function-level `funclets` per variant | `--json` `async.chain` holds exactly the function's resume funclets | the chain holds an address that is not one of them; a funclet's `kind` disagrees with its `TQ`/`TY` symbol; or the chain is short while the entry's header states a count (`// async function: 3 resume funclet(s)`) that is not the function's | declined (chain short, no count stated) |
| `enum-cases-only` | `enum`, `allowed`, manifest `enums` | a case of the enum is named and all named are allowed | a declared case outside `allowed` is named in `--structured` or `--pseudo` | declined (no case named) |
| `stores-enum-case`, `stores-enum-select`, `stores-optional-enum` | `target`, `case`/`then`+`else`/`payload`, `tag`, `width` | a statement `target = …` names the case(s) | it names another declared case, or is a literal that is not the tag at `width` | declined (the tag as a number, no store) |
| `stores-constant` | `target`, `value`, `width` | `target = value` | another literal, or an enum case name | declined |
| `returns-enum-case`, `passes-enum-case` | `case`, `tag`, `width`, `callee`, `argument` | the one return, or the typed argument at the call, names the case | another case, or a literal that is not the tag | declined |
| `compares-enum-case` | `case` | a condition line names the case | never (`enum-cases-only` catches a wrong name) | declined |
| `source-awaits` | | | | always `unchecked`: the generator documents it as informational |

For an async function the checker reads the entry and every funclet of
swiftdc's `async.chain` as one body. The call oracle also covers the
funclets the manifest lists (`funclets`), so a call in a funclet swiftdc
did not chain is declined, not `unjustified`.

A `.stripped` variant has lost local symbols. When its `LC_FUNCTION_STARTS`
equal the unstripped sibling's, the sibling's `nm` says where each function
and stub is.

Two places where this checker is stricter about `wrong` than a generator's
README: a call the render does not show at all is declined here (the brief:
"omits the fact without contradicting it"), and a call named only by its
address (`sub_fd0`) is declined.

An `expression` is `{"text": …, "samples": [{"inputs": {name: value}, "value": v}]}`.
`foundry_expr.py` evaluates the *rendered* expression at each sample's
inputs with 64-bit arithmetic. A render is `different` only when a sample
differs in the low 32 bits (or in the fact's `size`); a render it cannot
parse (`?`, `…`, `r0`, a call) is declined. A sample-based `wrong` assumes
the samples reach the call site; confirm it against the disassembly.

`--run` calls each C-symbol function that has a manifest `run` (integer
arguments) through `ctypes` in a child process and reports `run-mismatch` or
`run-failed` as a manifest problem. It checks the manifest, not swiftdc.

### Adding a kind

A checker is `def check(fact, ctx) -> (status, evidence, note)`. Add it to
`CHECKERS` in `foundry_check.py`, or keep it in its own file and pass
`--plugin file.py`, where the file defines `CHECKERS = {"kind": function}`.
`ctx` gives `statements()`, `callees()`, `instruction(address)`,
`structured`, `pseudo`, `truth_calls` (objdump) and `json`.

## foundry_diff.py

    python3 foundry_diff.py <swiftdc-A> <swiftdc-B> <cases-dir>
    python3 foundry_diff.py <swiftdc-A> <swiftdc-B> Fixtures/Sample   # plain Mach-O files
    python3 foundry_diff.py A B <one-case-dir> --expect-diff f0     # a predicate: exit 0 if f0 differs

Renders every image with both binaries in `disasm` plain, `--pseudo`,
`--structured` and `--cfg`, one render at a time, 60 s each. It reports the
images and functions that differ, smallest source first (image size for a
plain directory), with the differing lines. For a case it adds the manifest
facts of each differing function and the checker's verdict under A and under
B: the binary whose verdict is worse is the wrong one. Exit status 1 when
anything differs.

Renders are cached in `cache/` by (swiftdc sha256, image sha256, view), so a
real build is rendered once however many mutants are compared with it. Only a
clean exit is cached. Delete `cache/` to reclaim the space.

## foundry_min.py

    python3 foundry_min.py <case-dir> --predicate '<shell command>' [--variant O2] [--max-tests 400]

Copies the case to `minwork/<case-id>/case`, then removes whole top-level
units, then statements and blocks, then single lines, recompiling with the
case's recorded command after each removal and keeping it only when the
predicate exits 0. The predicate runs in the work copy with `FOUNDRY_CASE`
and `FOUNDRY_WORK` set. Typical predicates:

    --predicate "python3 $PWD/foundry_check.py $SWIFTDC \$FOUNDRY_CASE --quiet --function _f0 --expect wrong --report \$FOUNDRY_WORK/c.json"
    --predicate "python3 $PWD/foundry_diff.py $REAL $MUTANT \$FOUNDRY_CASE --quiet --expect-diff f0 --report \$FOUNDRY_WORK/d.json"

It refuses a recorded command whose `-o` (or other output option) lands
outside the work directory, and refuses to empty a work directory it did not
make. The manifest is copied unchanged; a function the shrink removed is
then `not-located`.

## foundry_promote.py

    python3 foundry_promote.py <case-dir> --swiftdc $SWIFTDC [--name CamelName] [--behaviour "a sentence"]

Prints, and installs nothing: the fixture source with a header comment (each
function's instructions from llvm-objdump and its TRUE behaviour from the
manifest), the `build.sh` stanza with its `echo "==> …"` line, and a Swift
Testing file whose test is named `…IfPresent`, returns early when the
fixture is missing, and disassembles inside `withStableDependencies`. It
warns when the fixture name is already used in `Fixtures/Sample`. The
expectations come from today's render: review them, and prove each red by
mutation, before adopting.

## Sample and self-tests

    python3 make_handcases.py .        # rebuilds sample/ and selftest/selftest-false
    python3 make_tampered.py ../objc/sample ../swift/out   # copies three generator cases with manifests made false

`sample/` is four hand-made cases (C, Objective-C, Swift) with true
manifests. `selftest/selftest-false` has a manifest that is false on purpose;
`selftest/fake/*.sh` are stand-ins for swiftdc that fail, trap, hang, print
nothing, drop one function, or rename a callee. They prove each verdict can
fire:

    python3 foundry_check.py $SWIFTDC selftest                 # every tampered or false fact comes back wrong, unjustified or unchecked
    for f in exit1 segv hang empty dropfn wrongcallee; do
      python3 foundry_check.py selftest/fake/$f.sh sample/hand-objc/hand-objc-1-0 --variant Os --report reports/fake-$f.json
    done
