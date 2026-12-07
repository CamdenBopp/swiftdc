# swiftdc against Ghidra 12.2 (2026-11-13)

How does swiftdc compare with Ghidra on Swift and Objective-C binaries? Both
decompiled the same 173 fixture builds, and every user-written function was
scored against ground truth: 2,601 function builds in twelve ABI areas.

Re-scored several times since, most recently at f5d702d3 on 2026-12-07
([below](#re-score-at-f5d702d3-2026-12-07)).

The short answer: **swiftdc says far less, and what it says is wrong far less
often on Swift-specific code; Ghidra recovers far more, and is confidently
wrong much more often.** On plain C, Ghidra is clearly ahead, mostly because
of one swiftdc defect (C return values, below).

## Method

- **Fixtures.** The second ABI probe's fixtures
  ([abi-probe-2-2026-11-13.md](abi-probe-2-2026-11-13.md)): noncopyable
  types, property wrappers, actors, strings, collections, integer arithmetic,
  generics and parameter packs, Objective-C runtime idioms, switch lowering,
  linker transforms, globals and thread-locals, stack frames and sanitizer
  builds. Each was written for the probe, with comments stating the true
  behaviour, and built at -Onone, -O and -Osize (C at -O0, -O2, -Os, plus
  instrumented builds), pinned in `Tools/ghidra-compare/corpus/`.
- **Ghidra.** 12.2 (the newest release), headless, default analysis, with
  `GHIDRA_SWIFT_DEMANGLER` set so Swift names demangle, then every function's
  prototype and decompiled C (`Tools/ghidra-compare/DumpDecomp.java`).
- **swiftdc.** dev at 3837ea3 with the key path signatures (7602e01, before
  its x8 result input), `disasm --structured`.
- **Scoring.** Six read-only agents scored every public user-written function
  in every build against the source, its comments and `llvm-objdump`, under one
  shared rubric applied identically to both tools, on two axes:
  - *interface*: the parameters and result the tool shows. CORRECT, WRONG
    (a parameter the code does not take, one it reads missing, a value in the
    wrong register, a wrong result type or arity) or DECLINED (`?`, or a raw
    `in_x0`/`unaff_x20` register standing in for a value);
  - *body*: CORRECT (every statement, value and condition right), PARTIAL
    (right, with `?` or unresolved pieces), WRONG (anything contradicted by
    the binary, or user-visible code silently missing: a dropped call,
    argument, trap or return value) or DECLINED (nothing recovered).

  A plausible guess that is wrong is WRONG. A bare `return` in a function
  that returns a value is WRONG for both tools.

Reproduce with `Tools/ghidra-compare/compare.sh <swiftdc> <outdir>
<binaries…>`, which writes each tool's render side by side.

## Results

On the Swift-specific areas, where the two tools differ most:

| | swiftdc | Ghidra 12.2 |
|---|---|---|
| Swift areas (1,077 builds): interface wrong | 1% (11) | 12% (129) |
| Swift areas: body wrong | 14% (150) | 35% (375) |
| Swift areas: body correct | 21% | 40% |
| Swift areas: body partial or declined | 65% | 25% |
| All areas (2,601 builds): interface correct | 67% | 78% |
| All areas: interface wrong | 14% | 10% |
| All areas: body correct | 26% | 54% |
| All areas: body wrong | 23% | 30% |

Per area, as function builds, then interface (correct / wrong / declined)
and body (correct / partial / wrong / declined), Ghidra first:

| area | builds | Ghidra interface | swiftdc interface | Ghidra body | swiftdc body |
|---|---|---|---|---|---|
| noncopyable | 126 | 73 / 28 / 25 | 53 / 1 / 72 | 73 / 12 / 39 / 2 | 32 / 38 / 6 / 50 |
| property wrappers | 111 | 72 / 22 / 17 | 49 / 1 / 61 | 70 / 10 / 27 / 4 | 26 / 45 / 14 / 26 |
| actors | 191 | 72 / 21 / 98 | 133 / 6 / 52 | 77 / 71 / 43 / 0 | 30 / 114 / 18 / 29 |
| strings | 268 | 241 / 8 / 19 | 228 / 3 / 37 | 38 / 101 / 127 / 2 | 107 / 119 / 25 / 17 |
| collections | 175 | 144 / 29 / 2 | 175 / 0 / 0 | 110 / 7 / 58 / 0 | 3 / 114 / 43 / 15 |
| generics, packs | 206 | 125 / 21 / 60 | 157 / 0 / 49 | 62 / 49 / 81 / 14 | 29 / 69 / 44 / 64 |
| Objective-C runtime | 389 | 382 / 5 / 2 | 381 / 0 / 8 | 226 / 62 / 101 / 0 | 177 / 171 / 25 / 16 |
| integer arithmetic | 398 | 358 / 34 / 6 | 283 / 0 / 115 | 369 / 0 / 23 / 6 | 221 / 30 / 36 / 111 |
| switch lowering | 133 | 112 / 6 / 15 | 69 / 61 / 3 | 60 / 18 / 54 / 1 | 12 / 29 / 66 / 26 |
| linker transforms | 102 | 58 / 37 / 6 | 22 / 7 / 73 | 49 / 0 / 47 / 6 | 9 / 41 / 12 / 40 |
| globals | 153 | 141 / 8 / 4 | 101 / 20 / 32 | 103 / 34 / 15 / 1 | 23 / 76 / 24 / 30 |
| frames, sanitizers | 349 | 253 / 41 / 55 | 83 / 257 / 9 | 177 / 18 / 154 / 0 | 2 / 66 / 281 / 0 |
| **total** | **2,601** | **2031 / 260 / 309** | **1734 / 356 / 511** | **1414 / 382 / 769 / 36** | **671 / 912 / 594 / 424** |

These are recomputed from the committed per-function tables by
`Tools/ghidra-compare/tally.py Tools/ghidra-compare/scores/2026-11-13`.
The first version of this document quoted each scorer's own totals
(2,593 builds; 349 and 7 where the tables give 356 and 11 for swiftdc's
wrong interfaces overall and on Swift): the tables are the record, and a
function Ghidra did not emit counts as declined.

### Reading it

- **Swift**: swiftdc's interface is wrong on 1% of builds and Ghidra's on
  12%; its body is wrong on 14% and Ghidra's on 35%. The price is that 65%
  of swiftdc's Swift bodies are partial or declined against Ghidra's 25%,
  and Ghidra gets twice as many bodies fully right. For output an analyst
  checks, wrong is the expensive outcome; for a first read, Ghidra shows
  more.
- **Objective-C**: both get almost every interface right. Ghidra's body is
  correct more often (226 against 177) and wrong four times as often (101
  against 25).
- **C-heavy areas** (switch, globals, frames, and the C half of integer
  arithmetic): Ghidra is plainly better. One swiftdc defect, a
  value-returning C function rendered with a bare `return`, is 317 of its
  356 wrong interfaces and 277 of its 594 wrong bodies (first addressed
  in 36ba8db; not re-scored yet).
- **Overall**, swiftdc's body is fully correct on 26% of builds and
  Ghidra's on 54%. No single percentage describes swiftdc better than
  that one, and it is the number to move.

## Reproducing it

The corpus is pinned: `Tools/ghidra-compare/corpus/` holds the 70 sources,
`build.sh` builds the 173 dylibs, and `MANIFEST.tsv` records each one's
code hash (`check.sh` verifies a build against it; all 173 match on the
toolchain named there). `Tools/ghidra-compare/compare.sh <swiftdc>
<outdir>` builds and checks the corpus, renders it with both tools, and
writes `RUN.tsv`: the swiftdc binary's hash, the revision, Ghidra's
version, the toolchain and every input's hash. The rubric and the scored
tables are in `Tools/ghidra-compare/scores/2026-11-13/`. Scoring itself
is by hand (agents under `RUBRIC.md`), so a re-score is a new dated
directory, not an edit. To re-score swiftdc alone, render the corpus
with the new binary, diff each function against the last scored renders,
and re-score only the rows whose text changed; `scores/2026-11-30/` was
made that way.

## Re-score after the fixes (2026-11-13b)

swiftdc's columns were re-scored on the same pinned corpus at 5f012f8,
fourteen commits after the first scoring (Ghidra's columns are unchanged;
tables in `Tools/ghidra-compare/scores/2026-11-13b/`, where `RUN.tsv`
names the binary). The rubric gained one clause: a `return // x0 = v`
comment claims no result, so its interface is declined, never correct,
and its body counts only if `v` checks against the disassembly.

| | swiftdc 3837ea3 | swiftdc 5f012f8 | Ghidra 12.2 |
|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 12% |
| Swift areas: body wrong | 14% | 13% | 35% |
| Swift areas: body correct | 21% | 24% | 40% |
| All areas: interface correct | 67% | 67% | 78% |
| All areas: interface wrong | 14% | 10% | 10% |
| All areas: body correct | 26% | 33% | 54% |
| All areas: body wrong | 23% | 18% | 30% |
| All areas: body partial or declined | 51% | 49% | 16% |

swiftdc counts, 2,601 builds: interface 1734 / 356 / 511 to 1748 / 263 / 590 (correct / wrong / declined); body 671 / 912 / 594 / 424 to 862 / 990 / 466 / 283 (correct / partial / wrong / declined).

What moved, by area: integer arithmetic bodies 221 to 329 correct (the C
half from 0 of 111 to 94); Objective-C wrong bodies 25 to 4; noncopyable
correct bodies 32 to 47 and interfaces 53 to 67; frames wrong interfaces
257 to 173. What did not: collections (0 rows changed), and most of the
bare-return class. Its attribution above was too generous to the fix:
137 frames bodies, 22 globals bodies and most of switch are still wrong
for a missing return value, because x0 there is only the last call's
result (`return use(k)`), the result is a float in d0, or it is loaded
from memory. No row scored worse; one new comment was wrong (a UBSan
float function shown an `x0` that was a leftover, fixed after this
scoring).

## Re-score at efecd5db (2026-12-05)

swiftdc's columns were re-scored on the same pinned corpus at efecd5db,
115 commits after c7903f8. All 173 dylibs still match `MANIFEST.tsv`.
480 of 5,991 rendered functions changed text; 193 of them are scored
rows, and 68 changed score, 60 up and 8 down. Ghidra's columns are
unchanged. Tables and `RUN.tsv` are in
`Tools/ghidra-compare/scores/2026-12-05/`; the rubric gained an addendum
for the hedged async header, `entry_self_N`, a result stored to an
escaped local, enum case stores, `block(…)`, `@YES`/`@NO` and operator
calls.

| | swiftdc c7903f8 | swiftdc efecd5db | Ghidra 12.2 |
|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 12% |
| Swift areas: body wrong | 10% | 9% | 35% |
| Swift areas: body correct | 30% | 31% | 40% |
| All areas: interface correct | 68% | 68% | 78% |
| All areas: interface wrong | 3% | 3% | 10% |
| All areas: body correct | 35% | 37% | 54% |
| All areas: body wrong | 9% | 9% | 30% |
| All areas: body partial or declined | 55% | 54% | 16% |

swiftdc counts, 2,601 builds: interface 1776 / 85 / 740 to 1770 / 85 /
746 (correct / wrong / declined); body 921 / 1154 / 245 / 281 to 967 /
1138 / 232 / 264 (correct / partial / wrong / declined).

Correct bodies rose by 46. Twenty-eight are Objective-C methods at -O0
(objcrt, PARTIAL to CORRECT), sixteen are in packs (thirteen one-line
subscripts from DECLINED, `KC.subscript` and `sup` from WRONG), and two
are `Pair.sum` in noncopyable. Body WRONG fell by 13: collections lost
six (`_consumeAndCreateNew(?)` shows its argument as unresolved where
the list was empty, `hasByte`'s tail call returns, and coll3.mod3's
loop test is `<ᵁ` again, the row the last re-score sent down), actors
three (`sumStream`'s `t = 0` store is back), frames two, strings one,
and packs a net one.

Eight rows went down, none for a new false statement in the scorers'
reading of the binary:

- `vla` in six frames builds, interface CORRECT to DECLINED. The true
  `return // x0 = buffer0` comment the last re-score recorded as lost
  is back, and the rubric reads an x0 comment as no result claim. The
  body cells did not move.
- `S2.subscript(i:j:)` at g2 -O and evo, body DECLINED to WRONG.
  `return ?` became `return (arg0 + arg1)` over `adds x0, x0, x1; b.vs`
  to a trap. The sum is right. These tables have scored a checked add
  shown without its trap as WRONG since makeColl, so the row follows
  the precedent; swiftdc's own convention is that `+` is Swift's
  trapping add and `&+` the wrapping one.

Detail lost without moving a score, each now in issues.md: at -Onone a
call that takes the address of a local prints `(?)` where it named the
local (`contains(local_39)`, `firstIndex(of:)(local_50)`,
`init(local_40)`, and the buffers of four `Task.init` and
`Task.detached` calls); `NSString.init(string:)` at -Onone ends
`return ?` where `return r0` was true; `big3` at callers -O2 stores `?`
where it stored the true raw `w1`. Several prose examples inside the
area tables quote renders that have since changed; the tables keep
them as written and each re-score paragraph says which.

## Re-score at c7903f8 (2026-12-03)

swiftdc's columns were re-scored on the same pinned corpus at c7903f8,
77 commits after c2d82b6. All 173 dylibs still match `MANIFEST.tsv`.
898 of 5,992 rendered functions changed text; 431 of them are scored
rows, and 253 changed score, 252 up and 1 down. Ghidra's columns are
unchanged. Tables and `RUN.tsv` are in
`Tools/ghidra-compare/scores/2026-12-03/`; the rubric gained an addendum
for `return // x0 = ?`, per-lap loop updates, `do { } while`, pair
stores, async frame stores and the renumbered specialization header.

| | swiftdc c2d82b6 | swiftdc c7903f8 | Ghidra 12.2 |
|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 12% |
| Swift areas: body wrong | 12% | 10% | 35% |
| Swift areas: body correct | 28% | 30% | 40% |
| All areas: interface correct | 68% | 68% | 78% |
| All areas: interface wrong | 10% | 3% | 10% |
| All areas: body correct | 34% | 35% | 54% |
| All areas: body wrong | 17% | 9% | 30% |
| All areas: body partial or declined | 48% | 55% | 16% |

swiftdc counts, 2,601 builds: interface 1760 / 256 / 585 to 1776 / 85 /
740 (correct / wrong / declined); body 895 / 970 / 448 / 288 to 921 /
1154 / 245 / 281 (correct / partial / wrong / declined).

Most of the movement is wrong claims turning into declines. 171
interface rows left WRONG, nearly all C functions with no signature
whose bare `return` became `return // x0 = ?`: frames 166 to 50,
switch 55 to 15, globals 19 to 4. Body WRONG halved for the same reason
and because sanitizer hooks now show `(…)` where their arguments were
dropped or invented. Correct bodies rose by 26: Swift awaited values
(checkCancel, callGA, withHandler, Bank.plain, callMain), generic
receivers named as stack buffers (useOpaque, useColl, isInt, compo),
the pair store in `bump`, and intmath's 32-bit byte swap and shift.

One row went down. coll3.mod3 at -O went from PARTIAL to WRONG: its
new per-lap update printed `cmp; cinc lo`, an unsigned test, as a
plain `<`. That is a soundness defect in the loop-update printer, fixed
in the next commit.

The scorers also found detail that got worse without moving a score,
each now OPEN in PRODUCTION-READINESS.md: big_args at f2_ubsan drops
its `use(a)` call; vla at -O2 lost a true `return // x0 = …` comment;
divFull's `__divti3` arguments became `(…)`; sumStream's `t = 0` store
is still missing; and sup at g2 -O still lacks the `return` on its
tail call where its twin obj now has it.

## Re-score at c2d82b6 (2026-11-30)

swiftdc's columns were re-scored on the same pinned corpus at c2d82b6,
seventeen days and 278 commits after 5f012f8. All 173 dylibs
still match `MANIFEST.tsv`. 138 of the 173 renders had changed; the rows
whose own function text changed were re-scored (427 function builds),
and 115 changed score. Ghidra's columns are unchanged. Tables and
`RUN.tsv` are in `Tools/ghidra-compare/scores/2026-11-30/`; the rubric
gained one addendum (an argument list ending in `…` states what was
tracked, so it is an unresolved piece, never a dropped argument).

| | swiftdc 3837ea3 | swiftdc 5f012f8 | swiftdc c2d82b6 | Ghidra 12.2 |
|---|---|---|---|---|
| Swift areas: interface wrong | 1% | 1% | 1% | 12% |
| Swift areas: body wrong | 14% | 13% | 12% | 35% |
| Swift areas: body correct | 21% | 24% | 28% | 40% |
| All areas: interface correct | 67% | 67% | 68% | 78% |
| All areas: interface wrong | 14% | 10% | 10% | 10% |
| All areas: body correct | 26% | 33% | 34% | 54% |
| All areas: body wrong | 23% | 18% | 17% | 30% |
| All areas: body partial or declined | 51% | 49% | 48% | 16% |

swiftdc counts, 2,601 builds: interface 1748 / 263 / 590 to 1760 / 256 /
585 (correct / wrong / declined); body 862 / 990 / 466 / 283 to 895 /
970 / 448 / 288 (correct / partial / wrong / declined). On the six Swift
areas (1,077 builds) the body is correct on 300 (was 261) and wrong on
126 (was 137).

It moved less than that much work might suggest, and the re-score says
why: most of the work was on shapes this corpus has few of, and some of
it cost detail here.

What moved up:

- **Class initializers.** `init` now stores through its object and
  returns it (`self.n = 0`, `return self`). Most of the interface gain
  is this: correct interfaces rose in actors 133 to 147, wrappers 50 to
  60, noncopyable 67 to 72, strings 228 to 233 and packs 157 to 159.
- **Strings**: 109 to 121 correct bodies. Scalar constants render exactly
  (`sinkU(0x20ac)`, `return 0x20ac`).
- **Actors**: 33 to 44 correct bodies, 17 to 10 wrong. At -Osize a tail
  into an outlined fragment is spelled `OUTLINED_FUNCTION_n(…)` where it
  printed a false or empty argument list.
- **Linker**: wrong bodies 10 to 5. A stale argument is gone
  (`one_arg(3)` where it was `one_arg(3, 7)`).
- **Wrappers**: 28 to 37 correct bodies. A by-value struct's one word is
  named (`first.getter(self: arg0.items)`).

What moved down, each checked against the disassembly:

- **Frames interfaces, 82 to 59 correct.** Ten rows are a real loss:
  `longjmp(0x8040, arg0)` is now `longjmp(0x8040, ?)`, over a plain
  `mov x1, x0`. Twelve are the rubric, not the render: `vla` and
  `aligned64` end in a true `return // x0 = …` comment where they had a
  bare `return`, and a comment claims no result.
- **A call argument the analysis has is not printed.** The largest class
  the re-score found, in five areas: `hot.cold.1(arg0)` to
  `hot.cold.1(?, …)`, `f #1 (arg0, arg1)` to `f #1 (?, ?, …)`,
  `FileDesc.deinit((arg0.fd & 0xffffffff))` to `deinit(?, …)`,
  `sub_b24(0, 0xe000000000000000)` to `sub_b24(…)`, and every call to an
  in-image callee in the pc-guard, TSan and ASan frame builds
  (`sink(local_13b0, 7)` to `sink(?, ?, …)`). `swiftdc lab` shows the
  values and a proven layout at those sites (`call x0=arg0`, `layout
  body-reads(1)`): the render declines them. Nothing printed is false,
  so most rows stayed partial; it is still less than was shown.
- **Two 32-bit operations lost their result.** `rev w0, w0` and
  `lsl w0, w0, w1` rendered exactly (`byteSwap32(…)`,
  `(arg0 << (arg1 & 31))`) and now render `return ?` at all three levels
  (6 rows, correct to declined). The tracer still has the value.
- **One store is no longer shown.** `sumStream` at -Osize lost
  `mem64[x22 + 0x40] = 0`, the `var t = 0` the next funclet reads back
  (partial to wrong). `Bank.plain` at -O lost `return (arg0 + 1)` across
  its suspension (correct to declined).
- **One row moved on an unchanged line.** `coll.dot` at -Onone is wrong
  for a `makeIterator()` printed without its receiver, as it was at the
  last scoring, which let it through; the stricter score stands. Two
  unchanged rows of the same shape are still scored partial.

What did not move: collections bodies (3 correct of 175), switch (no
scored row changed), the Objective-C runtime (no score changed), and the
bare-return class in frames, globals and switch, whose values come from
a frame load, a global reload or d0.

The losses are recorded as open in
[PRODUCTION-READINESS.md](../PRODUCTION-READINESS.md#2026-11-30-the-ghidra-comparison-re-scored-at-c2d82b6).

## What each tool gets wrong

Ghidra, confidently:

- **Swift's calling convention.** A five-word noncopyable `Big` taken by
  value in x0…x4 reads the next Int as a field; an Optional's tag register
  read as a parameter returns the searched value instead of the index
  (`firstIdx`); `self` in x20 shown as an invented by-value parameter beside
  a raw `unaff_x20`; enum payloads truncated to a byte.
- **Runtime and send arguments.** Dropped variadic arguments
  (`stringWithFormat:` loses its values), an x8 result buffer or a float put
  in the receiver slot, value-witness calls with empty argument lists,
  `print` losing its terminator.
- **`___chkstk_darwin` as returning a value**: in every large-frame function,
  the argument it preserves becomes "chkstk's result".
- **Constants as unrelated symbols** (`&MACH_HEADER.cpusubtype + 2` for an
  integer), and `@try` handlers and a `checkCancel` throw path dropped as
  unreachable.

swiftdc:

- **C return values**: a bare `return` (above), the largest single defect.
- **Leaves it does not seed**: `return ?` for `add w0, w0, #7`, because a
  struct or noncopyable parameter, or a C argument, is not in the entry state.
- **Checked arithmetic**: the overflow trap folded into `+`, and a wrapping
  `&+` rendered as the same `+`, so the two read alike (see Defects).
- **Tail calls without `return`**, a -Osize result computed before an
  outlined return helper dropped, the first segment of an -O string
  interpolation dropped, sanitizer hooks taking leftover registers, an
  invented `if (error == nil)` in a C function under ASan.

Neither tool attributed an identically-folded body to the wrong name.

## Telling examples

| function | truth | Ghidra | swiftdc |
|---|---|---|---|
| `afterInoutBig` (-O) | `big.a = k; return k + 1` | `*(param_1.a) = param_1.b; return param_1.b + 1` | `mem64[arg0] = arg1; return (arg1 + 1)` |
| `Big.plusD` (-O) | `self.d + k` | `plusD(long param_1, Big param_2) … *(unaff_x20 + 0x18) + param_1` | `return (self.d + arg0)` |
| `-[Q many:…]` (O2) | `arrayWithObjects:a,b,c,d,e,f,a,b,nil` | drops arguments | `[NSArray arrayWithObjects:arg0, …, arg1, 0]` |
| `cbig` (O2) | `sink(buf, n)` across `___chkstk_darwin` | `sink(buf, chkstk())` | `sink(local_11190, arg0)` |
| `borrowFD` (-O) | `fd + 7` | `return param_1 + 7` | `return ?` |
| `konst` (O2, C) | `return 42` | `return 0x2a` | bare `return` |
| `sumAll` (-O) | traps on overflow | `SCARRY8(…)` then the trap | the trap is gone |
| `-[Kid sum:]` (O2) | fast enumeration sum | the whole loop | `[? integerValue]`, `return ?` |

Per-function tables and more examples are in
`Tools/ghidra-compare/scores/2026-11-13/`.

## Defects this found in swiftdc

Fixed since: a value struct whose fields span both register banks (an
`Int`, a `Double` and an `Int32`) is now read from its registers, so
`Gauge.scaled()` from Ghidra issue #9741 renders its value instead of
`return ?` (the commit after this document; the scores above predate it).

Also fixed since: a value-returning C function rendered a bare `return`;
its return now carries what x0 holds as a comment (`return // x0 = 42`,
36ba8db; a value built from a call binds the call, 5f012f8). The C areas
have not been re-scored since, so the tables above still count it.

OPEN, in the tracker:

1. A C function whose x0 is only its last call's result shows no result:
   nothing in the binary says whether it returns it.
2. A checked `+` and a wrapping `&+` render the same `+`; the overflow trap is
   folded away, so neither reading is safe.
3. Leaves with an unseeded parameter decline (`return ?`).
4. Calls to in-image callees through a register, and to void runtime hooks,
   take leftover registers as arguments.
5. Tail calls without `return`; -Osize outlined return helpers dropping the
   result.
6. clang's `adr`/`ldrb` C jump tables stay `indirect_jump(?)`.

## Against Ghidra issue #9741

The five cases in [NationalSecurityAgency/ghidra#9741](https://github.com/NationalSecurityAgency/ghidra/issues/9741)
(`Engine.speed.getter`, `Engine.speed.modify`, `Gauge.scaled()`,
`Gauge.raise(by:)` and the `Gauge` type), on the issue's own source at -O:

| case | Ghidra 12.2 | swiftdc |
|---|---|---|
| `speed.getter` | extra `Engine *param_1` | `return self.speed` |
| `speed.modify` | a `double` in d0 that is never read | `yield &self.speed` |
| `scaled()` | `scaled(Gauge param_1)` (body value right, from `in_d0`) | `return (self.scale * Double(self.level))` |
| `raise(by:)` | a by-value `Gauge param_2` | `self.level = min(self.level + arg0, self.limit)` (as a select) |
| `Gauge` | 16 bytes, `limit` missing | 20 bytes, `limit: Int32` at 0x10 |

## Re-score at f5d702d3 (2026-12-07)

swiftdc's columns were re-scored on the same pinned corpus at f5d702d3,
52 commits after efecd5db, for the 22 scored rows whose render changed
(24 of 5,991 rendered functions changed text). Ghidra's columns are
copied. 11 rows changed score, 9 up and 2 down: body correct 967 to 976
of 2,601, body partial 1,138 to 1,129; interface 1770 / 85 / 746 to
1768 / 85 / 748. Up: `-[Kid scale]` in six objcrt builds reads
`return ([super scale] * 3.0)`, `-[L addDbl:]` passes `@(3.5)`, and
`ident` at packs g -Onone returns `result`. Down: `passAddr` and
`passArrAddr` at globals cglob3 -O0, a true `return // x0 = extVal`
comment on a void function, which the rubric reads as no result claim.
A merged `withMutation` specialization outside the scored rows lost its
true key-path argument at 9ac22ee2 (issues.md
`merged-spec-keypath-lost`). Tables and counts:
`Tools/ghidra-compare/scores/2026-12-07/`.

