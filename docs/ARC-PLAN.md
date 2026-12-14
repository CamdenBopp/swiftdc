# ARC plan: reference counting as ownership, not noise

Written 2026-12-13 at 6b320035. A plan; nothing in it is built. It is
the series of sprints that follows
[ARCHITECTURE-PLAN.md](ARCHITECTURE-PLAN.md), and it depends on that
plan's auditor, value identity, memory model and function effects.
Starting it earlier would mean building a private version of each, which
is the pattern that plan exists to stop.

Line references were read at 6b320035 and will drift.

## Summary for the owner

ARC (automatic reference counting) is how Swift and Objective-C keep an
object alive: the compiler inserts a "retain" call when something starts
holding an object and a "release" call when it stops. The last release
destroys the object and runs its `deinit`.

swiftdc hides almost all of these calls today, on the grounds that they
are bookkeeping. That is right most of the time and it makes the output
readable. It is also a claim, and today the claim is made by the
callee's name, not by proof:

- A release may be the last one, which runs a `deinit`. That is program
  behaviour, and hiding it hides a call.
- A retain with no matching release is not bookkeeping. It is a leak, or
  ownership handed to someone else (a stored property, a returned
  object, `Unmanaged.passRetained`).
- `weak` and `unowned` references are loads and stores that can yield
  nil or trap. Six sprints on them ended "decline only" on 2026-12-08.
- `isUniquelyReferenced` is a question with a branch on its answer
  (copy-on-write). It is in the hidden list.

The plan replaces "hidden because of its name" with "hidden because it
is paired", and turns what is left into the ownership facts a reader
wants: who holds what, strongly or weakly, and where an object dies.

| Phase | What it builds | Needs from the architecture plan |
|---|---|---|
| A0 | A contract table for every ownership runtime call, and two oracles | nothing |
| A1 | An audit label for every hidden retain and release | phase 1 (auditor) |
| A2 | An ownership ledger: per object, per path, the net count | phases 2 and 3 (identity, joins) |
| A3 | Ownership conventions at calls and returns | phase 5 (function effects) |
| A4 | Stores that own: fields, globals, boxes, captures | phase 4 (memory model) |
| A5 | Weak and unowned references | phase 4 |
| A6 | Where objects die: last releases and `deinit` bodies | A2, A4 |
| A7 | Objective-C specifics: autorelease, blocks, bridging | A2 to A4 |

A0 and A1 change no output and can start as soon as the auditor exists.
Everything after A1 changes output and is scored row by row.

## What exists today

- **Hiding by name.** `isRuntimeNoise` (Pseudo.swift:1528) hides a call
  whose callee starts with one of about 20 prefixes: `swift_retain`,
  `swift_release`, the bridge-object and unknown-object pairs,
  `objc_retain`, `objc_release`, the autorelease family,
  `swift_beginAccess`, `swift_endAccess`, `swift_isUniquelyReferenced`,
  `swift_task_alloc`, `swift_task_dealloc`, `__chkstk`. Three names are
  exempted by hand (`objc_autoreleasePoolPush`, `Pop`,
  `objc_retainBlock`).
- **Two guards on the hiding.** The call must be the runtime's own
  function, proven by an identity contract and not by its name alone
  (`arcIdentityContract`), since an in-image `swift_endAccess` that
  wrote a field was once hidden. And a release of a stack-promoted
  object stays visible because it can run a `deinit`
  (`releasesStackObject`, sprint 144, 4029ef87).
- **Retain results.** A set of 12 or so callees is known to return
  their argument (`argumentIdentityRuntimeCallees`), so `x0` after
  `swift_retain(x)` is still `x`.
- **Idioms.** `objc_storeStrong` as an assignment (sprint 124), super
  initializer adoption (sprints 120, 128, 132), a tail-called retain
  rendering its producer once (sprint 31).
- **Declined.** Native weak slots (sprints 148 to 153) and the checked
  unowned upgrade (sprint 161): the calls render with real targets and
  nothing is concluded.
- **Not modelled at all.** No count is kept. Nothing checks that a
  hidden retain has a release, on any path.

Open items that belong to this plan (issues.md): ARC-1, ARC-2 (both
assigned to another agent, see "Ownership of the work"), ARC-3 to
ARC-12 (reported by a sweep, never reproduced by the integrator),
`callee-saved-arg-after-retain`, `register-named-retain-arity`,
`icf-getter-hidden-retain`, `weak-init-returned-destination`,
`objc-block-helper-tail-calls-hidden`,
`super-init-arc-stack-arguments`, and the unowned-upgrade entry from
sprint 160.

## Rules

The architecture plan's rules apply. Three are specific to ARC:

1. **A call is hidden only when a named rule explains it.** "Paired
   with the release at 0x…", "balanced on every path", "the callee's
   convention consumes it". No rule, no hiding: the call is shown.
2. **Counts are per path.** If two paths into a join disagree about an
   object's net count, nothing is claimed about it after the join.
3. **An unknown callee may do anything with a reference it is given**:
   keep it, release it, store it. Only a convention (rule A3) or a
   summary says otherwise.

## Phase A0: contracts and oracles

**A0.1 Contract table (refactor).** Replace the prefix list with a
table keyed by exact runtime name, built from the 295-entry runtime
catalogue already extracted from the compiler checkout
(`/Users/camden/swift`) and from the Objective-C runtime's ARC entry
points. Each row states:

- the count change, to which argument: `+1`, `-1`, `+n` (`_n` forms),
  `0`;
- what it returns: its argument, a new reference, nothing;
- the kind of reference: strong, unowned, weak, bridge object, unknown
  object, block;
- whether it can run a `deinit` (any strong `-1`);
- whether it can trap (`swift_unownedRetainStrong` on a dead object) or
  yield nil (`swift_weakLoadStrong`);
- whether it reads or writes a memory slot (the weak and
  `objc_storeStrong` families do);
- register-named forms (`objc_retain_x19`, `swift_release_x20`) and
  which register they take.

The first commit must be output-identical: the table reproduces today's
hidden set exactly, the two sets compared by a test. Differences found
while building it (a prefix that hides a name it should not) are filed
and fixed separately.

**A0.2 Compiler oracle (validation).** For Swift fixtures built from
source, `swiftc -emit-sil` gives the truth: `strong_retain`,
`strong_release`, `copy_value`, `destroy_value`, `load_weak`,
`store_weak`, `unowned_retain`, `begin_access`. For Objective-C,
`clang -S -emit-llvm` shows the `objc_*` calls before the optimizer
merges them. A script lists, per function, the ownership operations the
compiler emitted, to compare with what swiftdc concluded. This follows
`Tools/ghidra-compare/interface_oracle.py`, which does the same for
entry registers.

**A0.3 Emulator oracle (validation).** `emu-oracle` already reports
every call out of the image. Bind the retain and release entry points
to counting stubs and report, per run, the net count per object
address. A claim "this function leaves its argument's count unchanged"
or "returns a +1 reference" is then checked against a run, as returned
values are today.

**A0.4 Fixtures (tests).** One Swift and one Objective-C fixture per
shape, at -Onone, -O and -Osize, each with a comment naming the true
ownership: a balanced local, a stored property, a returned object, a
consumed parameter, a closure capture (strong, weak, unowned), a
`deinit` with a visible effect, `Unmanaged` both ways, a copy-on-write
mutation, an autoreleased return, a block copied to the heap.

## Phase A1: account for every hidden retain and release

Uses the architecture plan's auditor (`render.call` with a disposition
and a rule). For ARC calls the rule is one of:

- `paired`: a matching opposite call on the same object identity in
  the same function, on every path (once A2 exists; before that,
  `paired-straight-line` for the same block only);
- `transfer-in`, `transfer-out`: explained by a convention (A3);
- `stored`: the reference went into memory (A4);
- `access-marker`: `swift_beginAccess` and `swift_endAccess`, which
  are exclusivity checks and not counts;
- `allocation-lowering`: `swift_task_alloc` and friends;
- `unexplained`.

No output changes. The result is a count of `unexplained` hidden calls
across the fixtures and two real apps. That number sizes the rest of
this plan, and I will not guess it here.

## Phase A2: the ownership ledger

**Design.** For each object identity (architecture phase 2) and each
program point, the net strong count change since function entry, as a
small integer or `unknown`. Transfer functions come from the contract
table. At a join the counts must agree or the identity becomes
`unknown` from there on. Two identities that may be the same object
(architecture phase 4's may-alias) share one ledger entry, or both
become `unknown`.

**Used for.**

1. Hiding rule `paired`, on every path and not only the same block.
2. Finding the unbalanced ones. A net `+1` at a return, with the object
   returned, is a +1 return. A net `-1` on a parameter is a consumed
   parameter. A net `+1` on an object stored into memory is the store's
   retain. Anything else unbalanced is shown.
3. The first proof that a release is the last one: the function
   allocated the object, the count is back to zero, and the reference
   never escaped.

**Steps.** Ledger in shadow with a probe claim per function and the
A0.3 oracle checking it (validation). Then hiding moves from the name
rule to the ledger one callee family at a time: strong Swift, bridge
object, unknown object, Objective-C (soundness, each its own commit).

## Phase A3: conventions at calls and returns

What a callee does with a reference it receives, and what it hands
back, from four sources in this order of trust:

1. **Swift signatures.** The mangling carries ownership: `__owned`,
   `__shared`, `consuming`, `borrowing`. Defaults come from the
   compiler source and must be read there, not assumed: initializer
   and setter arguments are consumed, other arguments are guaranteed,
   results are returned owned.
2. **Objective-C conventions.** The `init`, `new`, `copy`,
   `mutableCopy` and `alloc` families return +1. Everything else
   returns +0, usually autoreleased. `ns_returns_retained` and
   `ns_consumed` are not in the binary; the method family is.
3. **Summaries.** Architecture phase 5, extended with the ledger's
   result for each in-image function: net change per pointer argument,
   and whether the result is +1.
4. **Unknown.** Rule 3 above.

With conventions, a retain before a call that consumes its argument is
`transfer-out`, and the release after a call that returns +1 is the
end of the returned object's life. ARC-1 (a pass-through callee) and
ARC-2 (the receiver dropped by the no-formals rule) are in this area.

## Phase A4: stores that own

A strong reference written to memory moves ownership into that memory.
Rendered shapes, each a separate commit with its fixture:

- **A stored property.** Load the old value, store the new, retain the
  new, release the old: an assignment `self.x = v`. `objc_storeStrong`
  already renders this way; the open-coded Swift form should too.
- **A global or static.**
- **A box.** `swift_allocBox`, then captures stored into it.
  `swift_projectBox` has no handling today.
- **A closure context.** `swift_allocObject` with a context's metadata,
  then the captured values stored at fixed offsets. Rendered as the
  closure's capture list, with each capture marked strong, weak or
  unowned from the calls made on it. This needs the context's layout,
  which metadata gives only in part; where it does not, the stores
  render as stores.
- **An array or dictionary element**, through the collection work in
  the architecture plan's phase 8.

Each of these leans on architecture phase 4 to say which object and
field a store lands in.

## Phase A5: weak and unowned

**Weak.** A weak slot is memory with four operations: init, assign,
load (yielding a strong reference or nil), destroy. Native Swift
(`swift_weak*`), unknown-object (`swift_unknownObjectWeak*`) and
Objective-C (`objc_initWeak`, `objc_storeWeak`,
`objc_loadWeakRetained`, `objc_destroyWeak`) forms share one model.
Rendered:

```
weak self.delegate = arg0          // init or assign
let d = self.delegate              // load: strong, may be nil
if (d != nil) { … }
```

The load's result joins the ledger at +1. The slot is a region in the
memory model, so two loads with a call between them are two values.
This is what sprints 148 to 153 declined for want of a memory model.

**Unowned.** `swift_unownedRetainStrong` upgrades and traps if the
object is dead. The trap is program behaviour: rendered as the checked
read it is, and named as a hiding rule only if the owner decides
checked reads are implicit, which is the same question as the overflow
trap (architecture plan, decision 2). `unowned(unsafe)` is a plain
load with no call, and renders as one.

**Unmanaged.** `passRetained` and `takeRetainedValue` are deliberately
unbalanced. The ledger shows them as such and they are never hidden.

## Phase A6: where objects die

- **Last release.** A release the ledger proves is the last one is a
  statement: `release(obj) // last reference: runs T.deinit` when the
  type is known and has a `deinit` or a field with one. A type with
  no destructor work is the only case hidden.
- **Ordering.** Sprint 144 kept the stack-promoted case. The general
  case follows from the ledger.
- **`deinit` bodies.** A deallocating deinit destroys each stored
  property in order and calls `swift_deallocClassInstance`. Render the
  user-written part first, then one line naming the fields destroyed,
  so the member releases are accounted for and do not read as noise.
  ARC-3 to ARC-12 include "deinit self".
- **Copy-on-write.** `swift_isUniquelyReferenced` and its branch leave
  the hidden list. The pattern "not unique, so copy, then mutate"
  renders as one named step (`makeUnique(&x)`) when the whole pattern
  is matched, and as the call and branch otherwise.

## Phase A7: Objective-C specifics

- **Autorelease.** `objc_autoreleaseReturnValue` paired with the
  caller's `objc_retainAutoreleasedReturnValue` is a +0 return handed
  over without touching the pool. Each side is explained by its
  convention (A3). An unpaired `objc_autorelease` is shown.
- **Pools.** Push and pop already render. Give them a scope:
  `@autoreleasepool { … }`, when the structurer has a tree
  (architecture phase 6).
- **Blocks.** `objc_retainBlock` and `_Block_copy` move a stack block
  to the heap and return a different pointer; they stay statements.
  The copy and dispose helpers retain and release each capture and are
  the truth about what a block holds strongly:
  `objc-block-helper-tail-calls-hidden` is the open defect.
- **Bridging.** `swift_bridgeObjectRetain` on a value that may be a
  tagged pointer changes no count. The ledger treats bridge objects as
  their own kind so they never pair with a strong release.
- **MRC code.** Manual retain and release are the programmer's own
  calls. In an image with no ARC marker (the `objc_imageinfo` flags
  say), nothing is hidden by the `paired` rule without the owner's
  decision below.

## How each step is proven

- The fixture's source comment states the true ownership, and the test
  pins the render at all three optimization levels.
- The compiler oracle (A0.2) is the truth for which operations exist.
- The emulator oracle (A0.3) checks every balance and +1 claim it can
  run.
- Mutation proofs as always, each half of a two-part rule separately.
- The auditor's `unexplained` count is the scoreboard. It may only go
  down, and a step that raises it says why.
- A re-score of the Ghidra comparison at the end of each phase. The
  comparison has almost no ARC rows today (GAPS.md M-2: "ARC is
  noncopyable types only"), so A0.4's fixtures are added to its corpus
  first, or ARC work will be invisible to the score.

## Risks

| Risk | Mitigation |
|---|---|
| Showing more retains and releases makes output noisier | Only unexplained and semantically meaningful ones are shown. A1 measures how many that is before any output moves. |
| A wrong pairing hides a real last release | Pairing needs the same identity on every path. May-alias makes it unknown. The emulator checks counts. |
| The optimizer reorders, merges and removes pairs across calls | The ledger is per path and tolerant of order. Fixtures at -O and -Osize for every shape. |
| Conventions are assumed and wrong | Each is read from the compiler source and recorded with the file it came from before it is used. |
| Closure and box layouts are only partly in metadata | Decline to raw stores where the layout is unproven. |
| Size | Roughly 80 to 120 commits after the architecture phases. An estimate, to be revised after A1's count. |

## Ownership of the work

ARC-1 and ARC-2 are assigned to another agent (issues.md lines 51 and
52) and I have been told not to work on them. This plan covers the same
ground in phase A3. Before A3 starts, either that agent finishes them,
or the owner reassigns them. A0 to A2 do not touch them.

## Decisions for the owner

1. **Timing.** *Recommendation: A0 and A1 right after the
   architecture plan's phase 1, the rest after its phase 5.* A0 and A1
   change no output and tell us how big the problem is.
2. **Last releases.** Show `release(obj) // last reference: runs
   T.deinit` when proven, or keep hiding all releases? *Recommendation:
   show it.* It is the one place a hidden call is real behaviour.
3. **Manually managed Objective-C.** In code written without ARC,
   hide balanced retain and release pairs, or show every one, since
   the programmer wrote them? *Recommendation: show every one.*
4. **ARC-1 and ARC-2.** Leave them with the other agent, or fold them
   into phase A3 here? *Recommendation: ask that agent for its state
   first; fold them in if nothing has landed.*
