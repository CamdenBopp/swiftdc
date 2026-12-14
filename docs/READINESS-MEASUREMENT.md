# Measuring readiness

The readiness reports give each capability a percentage. Until
2026-12-09 those percentages were engineering judgments. This page
describes the command that replaces them with measurements, what each
number is checked against, and which capabilities nothing measures yet.

```bash
swift build -c release --scratch-path .build-release
cp .build-release/release/swiftdc /tmp/swiftdc-measured
Tools/readiness/measure.py /tmp/swiftdc-measured --out <dir>
```

It writes `readiness.txt` (the tables) and `readiness.json` (every count,
interval and a sample of each disagreement). The mapping from capability
to metric and the group weights are in
[Tools/readiness/capabilities.json](../Tools/readiness/capabilities.json);
change them there, in a commit of their own, never in a report.

## The rule

A capability gets a number only from a metric that ran. A capability
with none is printed as unmeasured, and the overall leaves it out and
says how many capabilities it covers. No number is estimated, carried
forward or adjusted by hand.

Each metric sorts what it checked into four outcomes:

- **correct**: swiftdc agrees with the oracle;
- **partial**: right as far as it goes, with `?` or a raw register where
  something is unresolved (graded tables only so far);
- **wrong**: swiftdc claims something the oracle contradicts;
- **declined**: swiftdc claims nothing.

Its score is `(correct + 0.5 × partial) / total`, printed with a Wilson
95% interval. The interval is sampling uncertainty over this corpus. It
says nothing about apps unlike the fixtures. A capability's score is the
mean of its metrics' scores and intervals. A group's score is the mean
of its measured capabilities, and the overall is the weighted mean of
the groups (30% binary analysis, 35% practical utility, 35% broad Swift
decompilation, as in the reports).

The wrong count matters more than the score. A decline costs the score
as much as a wrong claim does, but only a wrong claim breaks the
project's core rule. Read the wrong column and its examples first.

## Metrics

| Metric | Oracle | Checks |
|---|---|---|
| `load` | the linker's `LC_FUNCTION_STARTS` | every image loads and yields functions; a crash is wrong, a clean error a decline |
| `robustness` | process exit status | truncated, header-zeroed and bit-flipped copies of a sample of images, run through `disasm`, `dump`, `interface`, `objc` and `xrefs`; a signal or a hang is wrong |
| `boundaries` | `xcrun dyld_info -function_starts`, `__text` symbols from `nm`, ObjC IMPs from `otool -ov`, and every direct `bl` target in `__text` | each function start; a missed start is a decline, an extra one wrong. In an image with no starts table nothing proves where an uncalled function begins, so there an extra start is not checked |
| `symbols` | `xcrun swift-demangle --compact --no-sugar` | each symbolized Swift function's name. An `@objc` thunk named by its selector (`-[T sel]`) counts as correct |
| `stripped` | the unstripped build's names | `strip -x -T` removes local and Swift symbols; each function that lost its symbol is named again from metadata, or declined (`sub_…`). An owner with the member declined (`T.getter`, `resume #1 of sub_…`, `(unknown context at …)`) is partial; a witness-table role for the same address is correct (`stripped_outcome` in the script). Only Swift-mangled symbols and Swift runtime helpers are graded. Known false positive: an identical-code fold keeps one symbol, so a true second name for the body reads as wrong (libReconstruction.osize.stripped 0x1520, `mov w0, #1; ret`, both `Holder.first`'s initializer and `ReconError`'s `==` witness) |
| `xrefs` | `llvm-objdump -d` | each direct `bl`: the calling function and the target. An outlined helper swiftdc splices in counts by its `inlined bl <helper>` note. An indirect `blr` that swiftdc resolves is not checked: objdump has no target for it. A right target whose true owner is a start swiftdc missed is partial |
| `emulator` | native execution | raw x0 facts on the 1,174 width-flag fixtures (`swiftdc score --width-flags`) |
| `graded:<area>` | a reader, against source and disassembly | the swiftdc body column of the committed table `Tools/ghidra-compare/scores/<date>/<area>.md` (RUBRIC.md) |

The graded metrics are reproducible, because the tables are committed,
but they are not programmatic: a reader graded each row. The report
marks them `graded` beside the `oracle` metrics so the two are never
mixed up.

## Not measured yet

These capabilities print as unmeasured until a metric exists. Each one
names the oracle that would measure it.

- **Objective-C metadata**: the class, method and property lists from
  `otool -ov`, or from the runtime after `dlopen` (`class_copyMethodList`).
- **Swift metadata**: `interface` against the `.swiftinterface` the
  compiler writes for a `-enable-library-evolution` build of each
  fixture source.
- **ARM64 instruction decoding**: Capstone's operands against
  `llvm-objdump` for every instruction (the probe's `decode.unmatched`
  claim counts only instructions with no match at all).
- **Witness dispatch**: each resolved witness or vtable call against the
  conformance and vtable tables read by an independent parser, or against
  the callee observed under the emulator.

The entry-convention oracle (`Tools/ghidra-compare/interface_oracle.py`,
the compiler's LLVM IR) is listed for aggregate ABI but needs the built
scoring corpus; it is not wired in yet.

## Results

[2026-12-11](readiness/2026-12-11/readiness.txt), swiftdc at a3e63abf
(the report is labelled 58cd0dac, a docs commit over the same sources),
1,203 fixture images: 17 of 21 capabilities measured, overall 72.0%;
stripped names 20.0% (5,828 correct, 2,135 partial, 1 wrong, 26,435
declined of 34,399). What follows describes the first report.

[2026-12-09](readiness/2026-12-09/readiness.txt), swiftdc at a4ab45d7,
1,197 fixture images: 17 of 21 capabilities measured, overall 71.9%.
The oracle metrics agree almost everywhere (boundaries 65,501 of
65,502, symbols 35,247 of 35,247, direct call edges 46,350 of 46,352
with 2 partial, every image loads, 300 corrupted copies end cleanly,
emulator 1,174 of 1,174). Stripped identification is the weak one: of
35,608 functions that lost their symbol, 5,803 are named again, 1,373 in
part, 27,670 declined and 762 wrong, nearly all a class's
`__allocating_init` named `T.init` (issues.md,
stripped-allocating-init-named-init). Every graded capability sits
between 36% and 78%, against the 60% to 85% the 2026-12-08 report
estimated.

Before trusting a run, check that the oracles still catch errors: a
wrapper that renames one symbolized function, drops one start and moves
one call target lowered `symbols`, `boundaries` and `xrefs` by exactly
one each on libAccessTwin (2026-12-09).

## What a number means

Every figure describes the fixture corpus at one commit, and every
fixture was written to exercise something swiftdc already handles. The
scores are an upper bound on what an unfamiliar app would see. A
held-out corpus, sources nobody tuned against, is the next step for an
honest number on apps.
