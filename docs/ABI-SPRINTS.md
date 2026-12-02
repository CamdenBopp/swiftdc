# ABI completeness sprints

The ordered queue for closing swiftdc's Swift ABI coverage on Darwin arm64,
one sprint at a time. A sprint is one provable behaviour that lands as one
commit. This file is the queue and its status. The detail for each sprint
(the compiler rule, the swiftdc change site, a fixture sketch, the expected
render before and after, negative controls and mutations) is in the four
card files under
[research/abi-sprints-2026-11-23](research/abi-sprints-2026-11-23/).

It refines the batches of [ABI-CLOSURE-PLAN.md](ABI-CLOSURE-PLAN.md) and
keeps the item IDs of its eight audits (L, M, G, C, A, E, F, O, U), so a
sprint closes part of a named audit item. `X` sprints come from open
entries in [PRODUCTION-READINESS.md](PRODUCTION-READINESS.md) that no audit
item owns.

## What the cards are, and are not

The cards were written on 2026-11-23 from a source read of swiftdc at
`ca9eef5` and of the Swift compiler at `1b7bd8e`. That is not the plan's
pin: Swift 6.4.2 at `83eb1244` is kept under `work/abi-gap-audit/`, and a
card's compiler citation is re-read against the pin before its sprint
lands. Clang's Swift calling convention and LLVM's AArch64 backend were not
read; cards that rest on them say so.

No card was compiled or run. Every "before" render is a prediction and
every "possibly wrong" classification is an inference from code. Across
the 84 audit items the read found none fully closed, 43 partially closed,
14 safely declined and 27 possibly wrong. A sprint's first step replaces
the prediction with a measurement.

## How a sprint runs

1. **Reproduce.** Reduce the card's sketch to a fixture and render it with
   the release binary of the current tip. Record what it prints.
2. **Decide.** A wrong render is a soundness sprint and lands a fix. A
   decline is a completeness sprint and lands the recovery. A phase 1
   candidate that cannot be made to render wrong lands its fixture as a
   negative control, and the status says "guarded".
3. **Fix** one behaviour, in the consumer the card names, at -Onone, -O and
   -Osize.
4. **Prove every test red** by mutating each independent gate separately,
   with a rebuild between mutations.
5. **Run it.** Where the fixture's functions can be called, add them to
   `Fixtures/Sample/sprintnative.c` and hold the render to what the
   machine did (SprintNativeOracleTests). A hand-written body is run
   before it is trusted: the first native run found one that broke the
   calling convention. A body that cannot be called (a funclet, a
   stripped or hand-written fragment) goes in the emulator sweep
   instead: add its image to `sweptImages` in EmulatorOracleTests.
6. **Measure** the full enforcing suite and the blast radius against the
   tip, and explain every changed line.
7. **Commit** with the readiness record, set the status here to the commit
   hash, and publish through `Tools/integration-gate.sh --push`.

A sprint that grows past one behaviour is split, and the new sprint takes
the next free letter under the same item ID. A sprint blocked on evidence
the binary does not hold is marked "declined" with the reason: it stays
outside demonstrated completeness.

## Phase 1: suspected wrong output

These jump the queue. Each is a place where the source read found a
premise that could print a false value, receiver, argument, type or exit.
They are ordered by how much ordinary Swift and Objective-C code the
premise touches.

| # | Sprint | Behaviour | Axis | Size | Status |
|---|---|---|---|---|---|
| 1 | [G01-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Keep a source metatype argument visible | soundness | M | fixed in `c3c80c3`: reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-g01-a-a-metatype-argument-dropped-from-its-call) |
| 2 | [G06-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Do not print a generic cast with a truncated target | soundness | S | fixed in `a16d9d0`: reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-g06-a-a-cast-target-cut-short) |
| 3 | [E05-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Keep shared cleanup before throw | soundness | M | fixed by declining in `c6f6e08`: reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-e05-a-a-throw-printed-ahead-of-work-it-shares) |
| 4 | [E07-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Retain trapping-tail outcome uncertainty | soundness | S/M | fixed in `3625d5b`: reproduced in a stripped image, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-e07-b-a-tail-into-a-body-that-may-not-return) |
| 5 | [F04-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Never fold a virtual tail through a base implementation's body | soundness | S | guarded: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-f04-a-a-virtual-tail-is-not-folded-through-the-base-body) |
| 6 | [C10-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Reject a storage property's function type as its entry signature | soundness | S | fixed in `e4a5913`: reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-c10-a-a-propertys-function-type-read-as-its-accessors-signature) |
| 7 | [O06-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Require provider proof before preserving fields across access markers | soundness | S | fixed in `4fb7ead`: reproduced with an in-image twin, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-o06-a-a-field-carried-across-an-access-markers-name-twin) |
| 8 | [E10-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Qualify error-runtime helpers | soundness | S | fixed in `373f25e`: reproduced with authored assembly only, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-e10-a-error-runtime-helpers-recognized-by-prefix) |
| 9 | [E10-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Make willThrow evidence path-local | soundness | S/M | fixed in `27b6cd5`: reproduced with authored assembly only, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-e10-b-the-throw-hooks-evidence-on-a-path-that-did-not-run-it) |
| 10 | [O01-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Hide runtime calls only under an exact effect contract | soundness | S | fixed in `113266f`: reproduced with an in-image twin, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-o01-a-a-call-hidden-as-runtime-bookkeeping-by-its-name) |
| 11 | [F05-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Prove the dispatcher before interpreting an Objective-C send | soundness | M | fixed in `477c832`: reproduced with authored assembly only, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-f05-a-a-stub-named-a-send-for-its-selector-load) |
| 12 | [F06-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Stop deriving objc_direct from missing metadata | soundness | S | fixed in `cd5db2c`: reproduced with authored code, see [readiness](PRODUCTION-READINESS.md#2026-11-23-sprint-f06-a-objc_direct-inferred-from-missing-metadata) |
| 13 | [F01-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Reject address-shaped x20 as external nominal Self proof | soundness | S | fixed: reproduced with authored assembly; declined unless one of three proofs holds, 193 true receivers lost in swift-syntax against 1,622 for the blanket rule, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-f01-a-an-address-in-x20-is-a-foreign-values-receiver-only-with-proof) |
| 14 | [E07-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Propagate a callee's no-success result | soundness | M | fixed: reproduced on compiled Swift, see [readiness](PRODUCTION-READINESS.md#2026-11-23-a-callee-whose-result-is-never-hands-back-no-value) |
| 15 | [E03-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Require a proven direct typed-error carrier | soundness | S/M | fixed: reproduced with authored assembly beside compiled controls, see [readiness](PRODUCTION-READINESS.md#2026-11-24-a-typed-error-is-named-from-x0-only-beside-a-proven-direct-result) |
| 16 | [M04-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep pointer reach past outgoing stack holes | soundness | M | fixed: reproduced with authored assembly, see [readiness](PRODUCTION-READINESS.md#2026-11-23-a-stack-argument-past-a-hole-or-past-the-sixteenth-word) |
| 17 | [L03-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Preserve an FP barrier when counting integer pieces | soundness | M | count fixed, unreachable until Float16 is laid out: see [readiness](PRODUCTION-READINESS.md#2026-11-23-a-float-between-two-integers-keeps-them-in-separate-registers) |
| 18 | [L06-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Bound recursive Optional direct-result claims | soundness | S/M | guarded: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-23-nested-optional-results-are-held-to-the-compilers-x8-use) |
| 19 | [M02-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Include a proven async context in unknown-edge reach | soundness | M | fixed in `4954763`, and the veneer side in `ccd79d5` |
| 20 | [M01-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Decline ordinary preservation for an unproved nondefault convention | soundness | M | fixed one call further than the card: reproduced with authored assembly, see [readiness](PRODUCTION-READINESS.md#2026-11-24-a-register-stored-and-never-reloaded-is-clobbered-for-every-caller-up-the-chain) |
| 21 | [A02-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Stop entry-slot seeds at unproved child effects | soundness | S/M | fixed in `d94c2c5`, see [readiness](PRODUCTION-READINESS.md#2026-11-27-an-entrys-context-slot-is-not-carried-across-an-awaited-child) |
| 22 | [A08-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Qualify rendered runtime-hop roles | soundness | S/M | fixed: reproduced with authored assembly, in-image and from another image, see [readiness](PRODUCTION-READINESS.md#2026-11-28-sprint-a08-a-a-task-switch-or-a-runtime-wait-is-the-runtimes-by-its-binding) |
| 23 | [C06-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Separate a placed capture word from its source value category | soundness | M | guarded: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-28-sprint-c06-a-a-capture-by-address-is-not-read-as-the-value-it-points-at) |
| 24 | [G04-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Require enum evidence for enum-only witness names | soundness | S | fixed in `cf55245`, see [readiness](PRODUCTION-READINESS.md#2026-11-27-an-enum-only-witness-slot-is-named-only-for-an-enums-table) |
| 25 | [C07-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Make an unsupported specialization contract explicitly unavailable | soundness | M | guarded: not reproduced on 2026-11-28 at f53d53d. A reduction with `Arg = Dead` on a free function, across a String, on a method's formal and on its `self`, a constant argument and a propagated closure rendered every call's list as its IR has it at -O and -Osize, and each specialized body declined (`return ?`). Held by DroppedArgumentsTests; no merged or representation-changing clone was emitted to test |
| 26 | [O01-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Derive direct runtime result ABI from an exact declaration | soundness | S | fixed in `04c5995` and `4e78b4f` |
| 27 | [F10-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Provider-qualify the void-runtime result discard | soundness | S | guarded in `79be42e`: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-27-a-void-runtime-names-result-stays-declined-bound-or-not) |
| 28 | [M07-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Separate authenticated slot identity from invocation proof | soundness | M | fixed for import stubs: reproduced on a byte-patched copy of a compiled arm64e image, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-m07-a-an-arm64e-stub-is-held-to-how-its-slot-is-signed) |
| 29 | [C06-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Validate repeated propagated-closure roots | soundness | S | fixed on crafted symbols, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c06-b-a-repeated-closure-root-must-name-an-earlier-closure) |
| 30 | [C09-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Decline ordinary function directness for differentiable products | soundness | S | fixed at the classification; no compiled reduction is possible here (no `_Differentiation`), see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c09-a-a-differentiable-function-value-is-not-an-ordinary-one) |
| 31 | [O02-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Render the producer once through a tail-called retain | soundness | S | fixed: reproduced on compiled Swift, see [readiness](PRODUCTION-READINESS.md#2026-11-28-sprint-o02-a-a-producer-retained-in-the-tail-is-printed-once) |
| 32 | [X08](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Distinguish empty render causes without claiming purity | soundness | S | fixed: reproduced on compiled Swift and C, see [readiness](PRODUCTION-READINESS.md#2026-11-28-sprint-x08-a-body-with-no-recovered-statement-is-not-called-pure) |

### Found while drafting sprints 13 to 20

Unbuilt patches for sprints 13 to 20 were drafted on 2026-11-23 from a
read of HEAD at `c639424`. They are not in the tree: each still runs the
full cycle above. The read found three defects no card owns. They join
phase 1 when their cards are written.

| Found by | Behaviour | Axis |
|---|---|---|
| L06-a | Decline a direct result for an existential metatype of four or more witness-bearing protocols (`SwiftLowering` calls any `.Type` direct): **fixed** in `cdc7083` | soundness |
| E07-a | Do not name x0 as the result on the error path of a synchronous `throws(E)` callee (the async path already declines): **fixed**, see [readiness](PRODUCTION-READINESS.md#2026-11-24-the-result-of-a-typed-throwing-call-ends-at-its-error-edge) | soundness |
| M02-a | Count x22 as read by an in-image veneer that tail-branches to an async import (the summary side of M02): **fixed** in `ccd79d5` | soundness |
| L03-a | Give `Swift.Float16` a size in the layout reader, so a struct holding one is placed (needs the L03-a count): **fixed** in `3b440f5` | completeness |

## Phase 2: completeness

The four domains in rotation, each in the order its card file recommends,
which already respects the dependencies inside a domain. The rotation is
the default; when a real binary shows one decline dominating, that sprint
moves up and the move is recorded here.

| # | Sprint | Behaviour | Axis | Size | Status |
|---|---|---|---|---|---|
| 33 | [L02-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Preserve singleton enum source slots at calls | completeness | S | fixed: reproduced on compiled Swift, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-l02-a-a-parameter-after-a-one-case-enum-keeps-its-register) |
| 34 | [C01-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place an ordinary thick function argument as a pair | completeness | M | placed as a two-register slot, the value itself still `?`: reproduced on compiled Swift, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c01-a-a-function-value-takes-its-two-registers) |
| 35 | [E12-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Retain exact runtime terminal attributes | soundness | S | fact carried, nothing reads it yet, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-e12-a-the-runtime-table-keeps-a-declarations-no-return) |
| 36 | [F09-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover the declared width of one scalar C result | completeness | M | fixed for every narrow integer the SDK declares; enum and `bool` results remain, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-f09-b-a-narrow-c-result-has-its-declared-width) |
| 37 | [L01-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep a Float16 producer when forwarding its FP result | completeness | S | guarded: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-l01-a-a-widened-float16-result-keeps-its-producer) |
| 38 | [C01-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve a thick function result's code/context pairing | completeness | M | paired; the call's own arguments and result remain, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c01-b-a-returned-function-value-is-its-two-words-together) |
| 39 | [E12-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Cut only proven normal continuations | soundness | M | fixed for the runtime's own no-return entries; the SDK's C ones (`abort`, `exit`) have no declaration table yet, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-e12-b-nothing-follows-a-runtime-call-that-never-returns) |
| 40 | [F01-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Place an ordinary direct value receiver from ordered pieces | completeness | M | fixed at the method's entry where the body reads a receiver register; callers still pass `self: ?`, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-f01-b-a-struct-receiver-arrives-as-its-ordered-registers) |
| 41 | [L01-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Seed a one-Float16 stored field | completeness | S | fixed for any struct formal passed directly, through the ordered registers of sprint 40, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-l01-b-a-struct-formals-float16-field-is-its-float-register) |
| 42 | [C02-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Seed a neutral closure-context role at a proved entry | completeness | M | fixed for a synchronous, non-generic partial-apply forwarder with scalar formals; captures are `context[0x10]`, untyped, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c02-a-a-partial-apply-forwarder-reads-its-closure-context) |
| 43 | [E10-c](research/abi-sprints-2026-11-23/03-async-errors.md) | Render a proved untyped error value without requiring its hook | completeness | S/M | the exit is proven a throw by the error edge of `cbnz x21`, swiftc's usual layout (the edge straight into the shared epilogue) included since the edge-throw follow-up; its value is still `?`, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-e10-c-a-rethrow-with-no-hook-is-a-throw) |
| 44 | [F01-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Distinguish thin value metatype from class metatype context | completeness | M | fixed at the entry of a class's static method: x20 is its metadata and dispatch through it is named; a `C.Type` formal is still unplaced, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-f01-c-a-class-method-dispatches-through-the-metadata-in-x20) |
| 45 | [L01-c](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place Unicode.Scalar as its one narrow integer piece | completeness | S | fixed as a formal, a result and a getter receiver; a struct field of that type still has no layout, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-l01-c-a-unicodescalar-is-one-32-bit-integer) |
| 46 | [C03-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Type one concrete captured field from descriptor plus layout evidence | completeness | M | first slice only: the card's `{ k }` with no formals now reads `context[0x10]`; no capture descriptor is read yet, so a capture has no type and a Float or narrow one is still `?`, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-c03-a-first-slice-a-forwarder-with-no-formals-has-its-context) |
| 47 | [A05-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover a suspension-free async scalar return | completeness | S/M | fixed for a constant result: the proof existed, and an earlier branch swallowed it; a result built from an integer formal is still `?`, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-a05-a-an-async-functions-constant-return) |
| 48 | [F02-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover read-only indirect Self without inventing mutation | completeness | M | guarded: not reproduced, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f02-a-an-indirect-receiver-is-read-or-changed-as-its-body-does) |
| 49 | [L01-d](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place Unmanaged without inventing ownership | completeness | S | fixed: one reference word, no ownership implied; an optional one is still unplaced, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-l01-d-an-unmanaged-is-one-reference-word) |
| 50 | [C03-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Forward one proven scalar capture through a partial-apply thunk | completeness | M | delivered by sprint C02-a (a012e4e): the card's `{ $0 &+ k }` forwarder is `closure #1 (arg0, context[0x10])` at -Onone and `return (context[0x10] + arg0)` optimized, pinned by `ClosureContextTests`; the capture is the context word, not a typed or named field, see [readiness](PRODUCTION-READINESS.md#2026-11-29-sprint-c02-a-a-partial-apply-forwarder-reads-its-closure-context) |
| 51 | [E01-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Prove compare-plus-branch error outcomes | completeness | S/M | fixed: the zero proof follows x21 through a callee-saved copy and back, and the test is read as `cbz`/`cbnz x21` or `cmp x21, #0; b.eq/b.ne`, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-e01-a-a-parked-error-register-is-still-zero-when-restored) |
| 52 | [F02-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Apply a specialized Self transformation before placement | completeness | M | fixed for a dead `self` (or any dead argument past the formals): the entry keeps its formals and a call to it passes no receiver; an exploded `self` and a dead formal still decline, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f02-b-a-specialization-that-drops-its-self-keeps-its-formals) |
| 53 | [L01-e](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Seed one typed pointer field in a direct struct | completeness | S/M | the field already seeded (`arg0.p`), now guarded at three levels; the probe found a soundness defect instead, fixed: a pointer's metatype was taken for the pointer, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-l01-e-a-pointers-metatype-is-not-a-pointer) |
| 54 | [C03-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve the physical input layout of a merged closure | completeness | M | fixed for general-register formals: the words a merged body reads past its formals are named by position; a merged forwarder reads its captures from its context; a float or struct formal and an async body still decline, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-c03-c-a-merged-function-reads-its-appended-inputs) |
| 55 | [E02-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Attach a versioned untyped error token to a call | completeness | M | fixed: x21 after an untyped-throwing call is that call's error, `error`, or `error1`, `error2` where a function has several; a typed throw, an async callee and an unarmed register get none, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-e02-a-a-catch-names-the-error-its-call-left) |
| 56 | [F03-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Seed a nonallocating class initializer's instance receiver | completeness | M | fixed for a plain initializer of a class by metadata: `self.n = arg0`, `return self`; a failable, throwing or async one declines, and a nested type's initializer is no longer a member of the type around it, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f03-a-a-class-initializer-stores-through-its-object) |
| 57 | [L03-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Seed nested single-field projections from ordered pieces | completeness | M | fixed for a wrapper whose one field covers its bytes at each level: `arg0.i.n`; two fields sharing a register and a generic inner layout decline, and a receiver names the wrapper field, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-l03-b-a-wrapped-scalar-is-named-by-its-path) |
| 58 | [G01-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Emit canonical scalar generic requirements in one ordered plan | completeness | M | fixed for the witness call itself: named by the requirement's index and kind where no method descriptor names it, with its receiver and without Self's hidden metadata and table; a marker protocol or a same-type requirement still leaves the tables unplaced, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-g01-b-a-generic-witness-call-is-named-by-its-requirements-shape) |
| 59 | [A01-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Share bounded region dependency loading | completeness | M | fixed for the filtered array path: a selected funclet's chain is decoded on demand, as the streaming path decodes it; a sweep of 60 async fixtures leaves one filtered-only difference, an outlined fragment, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-a01-a-a-funclet-filtered-alone-reads-its-chain) |
| 60 | [F03-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Carry allocator metatype without labeling it instance self | completeness | S | fixed for a plain allocating initializer: x20 is the class metadata, rendered `Self`, never the declaring class; a failable, throwing or async one declines, and a call through a metatype argument is still unresolved, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f03-b-an-allocating-initializer-allocates-from-self) |
| 61 | [L02-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep production empty-struct layout evidence | completeness | S/M | fixed: a struct whose descriptor counts no fields keeps an empty layout record and takes no register; one that only lays out no fields (no property reflection) is not empty and declines, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-l02-b-an-empty-struct-formal-takes-no-register) |
| 62 | [G01-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Fulfill a generic metadata requirement from a nominal parameter | completeness | M | fixed for a Swift class formal declared at the top of its module: the parameters among its arguments are supplied, and the rest keep their registers in order; an Objective-C class, a class nested in another type and a generic superclass bound still decline every metadata argument, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-g01-c-a-class-formal-leaves-the-other-metadata-in-order) |
| 63 | [A05-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover nonsending formal locations only from an independent prefix proof | completeness | M | fixed for the entry of a plain async free function: a body that reads a register past its last formal proves the two isolation words, and its formals are seeded from x2; the `@concurrent` twin, a float formal, a seventh formal, a generic, an indirect result, a throwing function and a method decline; the awaited call's own arguments are split off as A05-g, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-a05-b-a-nonsending-body-proves-where-its-formals-are) |
| 64 | [F03-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Distinguish destroying from deallocating entries | completeness | M | fixed for the entry's result role: a destroying `deinit` returns its object (`return self`) in every render, where before it did only if a caller in the image read the result; a deallocating entry returns nothing; the result of a call to one is split off as F03-e, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f03-c-a-destroying-deinit-returns-its-object) |
| 65 | [L07-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Project a one-field nominal direct result | completeness | M | fixed for a struct of this image whose one field covers it, down a path of such wrappers, to an 8-byte integer or a float: `make(arg0).d * 2.0`, and a branch tests the field; a narrower integer, a generic layout and an image without reflection decline; a float field in a condition and the result stored to memory are not named, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-l07-a-a-one-field-struct-result-is-read-as-its-field) |
| 66 | [G01-d](research/abi-sprints-2026-11-23/02-generics-closures.md) | Account for early metadata of an indirect nominal self | completeness | M | fixed for a method of a generic struct that stores a value of its parameter: its own metadata is seeded in the register after the formals, and a parameter's metadata read out of it names the value witness call; a struct with a requirement, a constrained extension, a method with its own generic signature or `throws`, an accessor and an enum decline, and the formal's own address is still unplaced, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-g01-d-a-generic-structs-method-is-handed-its-own-metadata) |
| 67 | [E03-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Map one direct typed-error payload from the combined schema | completeness | M | the card's case (an enum error beside a float and an integer result) already named its case since E03-a and is now pinned at three levels; fixed beside it: a typed throw that joins the return's tail names its case from x0 at the `ret` it reaches, where it was always `throw ?`; an error with a payload is split off as E03-c, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-e03-b-a-typed-throw-into-the-returns-tail-names-its-case) |
| 68 | [F03-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve a self-returning callee's result at a later store | completeness | S | fixed for any callee whose Swift signature names a one-register result: its call is bound and a store to a raw address names it (`let r0 = c.me()`, `mem64[arg1] = r0`); a store's address, a store into `self`, and a result of a runtime entry point or an unnamed body are as before, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-f03-d-a-stored-call-result-is-named-at-its-store) |
| 69 | [L08-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Continue the other bank after one bank spills | completeness | M | fixed for an entry's scalar formals: past a scalar that went to the stack, a scalar of the other bank takes the next register of its own (`return (arg9 + 0.5)` after nine Ints), held to a native run; a composite past the spill declines, and a call's arguments are split off as L08-e, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-a-a-full-register-bank-does-not-stop-the-other) |
| 70 | [G01-e](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place a scalar hidden generic role after GP exhaustion | completeness | M | fixed for a witness table behind formals and metadata that are all in registers: each table past x7 is the next eight-byte slot above the entry sp, and the witness call through it is named; metadata or a formal on the stack still declines, and the float bank is untouched, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-g01-e-a-witness-table-past-the-registers-is-read-from-the-stack) |
| 71 | [E04-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover a fixed typed-error buffer on its throw edge | completeness | M | fixed for a no-payload enum beside a proven five-word result: the buffer is seeded in the general register after the formals and a throw names the tag stored through it in its own block; two throws whose stores share a block, a call or store after the tag, and any other width, offset or index decline, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-e04-a-a-typed-error-stored-through-its-buffer-names-the-throw) |
| 72 | [F05-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover a selector declaration through proved receiver ancestry | completeness | M | fixed: a send to a receiver of known class takes the nearest declaration among that class's in-image superclasses (`[self take:2.5 tail:17]`); a class with no declaring ancestor, a superclass in another image and the other side of the class decline, and a receiver's class is still known only for `self` and a typed ivar, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-f05-b-a-send-takes-the-declaration-its-receiver-inherits) |
| 73 | [L08-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Read packed narrow outgoing parameters by byte interval | completeness | M | fixed for a call's integer stack arguments: one that begins inside an eight-byte slot is read from the store that begins at its own offset with its own width (`packed(…, (arg0 & 255), (arg1 & 0xffff), …)`); a store of another width, such as two constants merged into one, declines it and everything after it, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-b-a-narrow-stack-argument-is-read-where-it-is-packed) |
| 74 | [G02-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Distinguish a class archetype reference from an opaque value address | completeness | M | fixed for the result: a value of a type parameter the function's own clause binds to `AnyObject` is returned in x0 (`return arg0`), an unconstrained one by address as before; a superclass bound, a class-only protocol and a member type are not read as that requirement, and the formal is still seeded as an address, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-g02-a-a-generic-value-bound-to-anyobject-is-returned-in-x0) |
| 75 | [E05-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Retain correlated outcome through a merged select | completeness | M | fixed for a forward: a typed call leaves x21 as a flag token, and a `ret` behind two selects on it is `return try (pick(arg0) + 1)` where the flag, the thrown lane's x0, the callee's direct carrier and the returned lane are each proven; fifteen controls keep the unresolved exit, and a value selected on the flag in a catch is split to E05-c, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-e05-b-a-typed-throw-handed-on-through-two-selects-is-one-forward) |
| 76 | [F06-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover positively proved objc_direct layout | completeness | M | fixed for an instance method: one no branch reaches is direct where its nil-receiver path is proven to test self and return zero with no effect (`ObjCDirectEntryProof`), so `relay:to:` reads `[self listed:arg1 of:arg0]` where it read `[self listed:arg0 of:?]`; seven late-IMP controls keep `_cmd`; a class method and an IMP that copies the prologue stay open, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-f06-b-a-direct-method-nothing-calls-is-proven-by-its-own-entry) |
| 77 | [L08-c](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Seed one incoming stack scalar from entry-SP coordinates | completeness | M | fixed for word-sized integers: a formal past the eighth integer register is the eight bytes at its offset above the entry sp (`return arg8`, `return (arg8 - arg9)`), while every stack argument before it is a whole word; a narrow, Float or generic one ends the placement, and five authored bodies pin which frame word a load reads, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-c-a-word-sized-integer-formal-is-read-from-the-stack) |
| 78 | [G02-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Name the output destination of one opaque generic result | completeness | M | fixed for a word-sized integer: a call whose callee returns its own type parameter is sized by the metadata the caller loads for it (`type metadata for Swift.Int`), so `copy(n) + 1` reads `let r0 = copy<A>(local_28)` / `return (r0 + 1)`; a constrained callee, the caller's own parameter, and narrow, String and struct results decline, see [readiness](PRODUCTION-READINESS.md#2026-12-01-sprint-g02-b-a-generic-result-bound-to-an-int-is-that-calls-value) |
| 79 | [A05-c](research/abi-sprints-2026-11-23/03-async-errors.md) | Project a two-GP awaited result | completeness | M | fixed for a struct of two whole eight-byte integer fields: the resume funclet reads `awaited1.a` in x0 and `awaited1.b` in x1 and the suspension binds `let awaited1 = await pair(?)`; three words, a float field, two fields in one word, a padded second word, an optional and a typed-throws callee stay unnamed ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-a05-c-an-awaited-pair-of-words-is-its-two-fields)) |
| 80 | [F08-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Reconstruct one complete GP aggregate message result | completeness | M | fixed for a struct of two 64-bit integers sent to self or to an ivar of a named class: `[self pairFrom:x].b - 5` reads `return ([self pairFrom:arg0].x1 - 5)`, both members of one send bind `let r0`, and a tail send from a method returning a long is `.x0`; an `id` receiver, disagreeing implementations, an inherited method and every other shape stay unnamed ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-f08-a-a-message-that-returns-two-longs-is-read-by-member)) |
| 81 | [L08-d](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place a split two-word Swift String formal | completeness | M | fixed on both sides of a call: after seven Ints a String is x7 and the first stack word, after eight it is two stack words, and the formals after it are read past them (`arg8` at `[sp, #8]`); a caller renders `split(1, 2, 3, 4, 5, 6, 7, "split", (arg0 + 40))`; a typed throw, an `Int?` at the edge and a method stay unplaced ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-d-a-string-split-at-x7-keeps-its-place-and-so-does-what-follows)) |
| 82 | [G02-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place one formal indirect result beside a direct result | completeness | M | fixed at the entry for a pair of a bare type parameter and a word-sized integer: x0 is the element's buffer and the formals start at x1, so `split<A>(A, Int) -> (A, Int)` reads `initializeWithCopy value witness for A(&result.0, arg0)` / `return (result.0, (arg1 + 3))`; two buffers, a Double or String beside the buffer and a call's arguments stay unplaced ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-g02-c-a-tuple-results-buffer-in-x0-is-no-formal)) |
| 83 | [A05-d](research/abi-sprints-2026-11-23/03-async-errors.md) | Project a mixed-bank awaited result | completeness | M | fixed for a struct of two eight-byte fields in either bank: `Mixed { n: UInt64, d: Double }` resumes with n in x0 and d in d0 (`return (awaited1.n + 2)`, `return (awaited1.d * 3.0)`), in either declaration order, and two Doubles are d0 and d1; a Float field, three registers and a typed-throws callee stay unnamed ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-a05-d-an-awaited-integer-and-double-are-x0-and-d0)) |
| 84 | [F08-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Reconstruct one HFA message result | completeness | M | fixed for a struct of two doubles sent to self or to an ivar of a named class: `[self pointFrom:k].y` reads `return [self pointFrom:arg0].x1`, both members of one send bind `let r0`, and a tail send from a method returning a double is `.x0`; floats, three doubles, a mixed pair and unproven receivers stay unnamed ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-f08-b-a-message-that-returns-two-doubles-is-read-by-member)) |
| 85 | [L01-f](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place Int128 as a wide piece, not a scalar whitelist entry | completeness | M | fixed at the entry of a free function: an Int128 or UInt128 takes two consecutive integer registers from any start, or 16 aligned stack bytes with x7 unused when only x7 is left, so the formals after it are named (`early(n, k)` reads `return (arg1 + 1)`); the wide value, a wide result and a call's layout stay unread ([entry](PRODUCTION-READINESS.md#2026-12-02-sprint-l01-f-the-formals-after-an-int128-are-placed)) |
| 86 | [G02-d](research/abi-sprints-2026-11-23/02-generics-closures.md) | Keep two indirect result destinations distinct | completeness | M | fixed at the entry of a free function returning a pair of its two type parameters: the buffers are x0 and x1 in tuple order, the formals x2 and x3, the metadata x4 and x5, so `both<A, B>` reads `initializeWithCopy value witness for A(&result.0, arg0)` and `…B(&result.1, arg1)`; three buffers and a call's arguments stay unplaced ([entry](PRODUCTION-READINESS.md#2026-12-02-sprint-g02-d-two-tuple-result-buffers-keep-their-elements-apart)) |
| 87 | [A05-e](research/abi-sprints-2026-11-23/03-async-errors.md) | Name a by-address awaited result after proven initialization | completeness | M | open, with a guard: the buffer's address is a leading argument in x0 and the callee initializes it only on a normal return, but nothing swiftdc proves binds that buffer to the resume's load, so no source changed; `AwaitedIndirectBufferTests` keeps five such shapes unnamed at three levels ([entry](PRODUCTION-READINESS.md#2026-12-02-sprint-a05-e-an-awaited-result-in-a-buffer-stays-unnamed-and-a-test-says-so)) |
| 88 | [F08-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve machine-proved nil-path indirect result initialization | completeness | M | fixed for one load: a four-byte load of the upper half of a stack word that holds a current eight-byte zero reads 0, so the nil exit of the authored `f08c_exact` reads `return 0`; a partial, adjacent, overwritten or absent zero and a `_stret` name prove nothing; the compiler's own one-field wrapper still reads `return ?` ([entry](PRODUCTION-READINESS.md#2026-12-02-sprint-f08-c-the-upper-half-of-a-zeroed-stack-word-reads-as-zero)) |
| 89 | [L04-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place an ordinary labeled tuple formal by its SIL abstraction | completeness | M | fixed at the entry for a tuple of word-sized integers and Doubles: each element is the next register of its bank, named by label or position, so `pairThen((a, b), k)` reads `sink(arg0.a) + arg0.b + arg1`; an inout tuple, a String or nested element, a tuple that crosses x7 and a call's arguments stay unplaced ([entry](PRODUCTION-READINESS.md#2026-12-02-sprint-l04-a-a-tuple-formal-is-one-register-per-element)) |
| 90 | [C07-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Recover one scalar Dead-argument transformation | completeness | M | open |
| 91 | [E09-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Separate direct typed outcomes across an await | completeness | M | open |
| 92 | [F05-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover struct-taking sends only when a call-site declaration becomes applicable | completeness | M | open |
| 93 | [L04-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Flatten a tuple stored as one struct field | completeness | M | open |
| 94 | [C07-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place retained self after a method becomes thin | completeness | M | open |
| 95 | [E09-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Carry an indirect typed error through await | completeness | M/L | open |
| 96 | [O05-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Initialize destination storage through a proved copy witness | completeness | M | open |
| 97 | [L05-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Admit a frozen cross-module value only with boundary evidence | completeness | M | open |
| 98 | [C07-d](research/abi-sprints-2026-11-23/02-generics-closures.md) | Recover a merged specialization's body-proven appended operand | completeness | M | open |
| 99 | [A07-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Read a successful Task.value result buffer | completeness | M | open |
| 100 | [O05-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Expire source storage after a proved take | completeness | M | open |
| 101 | [L05-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place one ordinary indirect output beside a direct result | completeness | M | open |
| 102 | [C05-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Prove both boundaries of one synchronous reabstraction thunk | completeness | M | open |
| 103 | [A07-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Read an async-let get result | completeness | M | open |
| 104 | [O05-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Replace live destination state through assign-with-copy | completeness | M | open |
| 105 | [L07-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep two direct result projections tied to one call | completeness | M | open |
| 106 | [C04-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Recover one C function-pointer formal without a context word | completeness | M | open |
| 107 | [A04-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Preserve one owner slot across an exact ordinary awaited body | completeness | M | open |
| 108 | [O05-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Expire storage and aliases after destroy | completeness | M | open |
| 109 | [L06-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place Optional<Float16> payload and tag | completeness | S/M | open |
| 110 | [C04-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Recover a block invoke's implicit object argument | completeness | M | open |
| 111 | [A04-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Join two ordinary-await results in order | completeness | M | open |
| 112 | [O05-e](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Render a proved outlined copy as destination assignment | completeness | S | open |
| 113 | [L06-c](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Decode one fixed single-payload enum's register tag | completeness | M | open |
| 114 | [G08-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Decode a descriptor-backed metadata accessor's key operands | completeness | M | open |
| 115 | [A07-c](research/abi-sprints-2026-11-23/03-async-errors.md) | Consume an async-let result exactly once | completeness | M | open |
| 116 | [O05-f](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Mark indirect result initialized only on its producing outcome | completeness | M | open |
| 117 | [L06-d](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Decode one two-payload enum's proven common tag bits | completeness | M | open |
| 118 | [G08-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Track metadata response state separately from its pointer | completeness | M | open |
| 119 | [A07-d](research/abi-sprints-2026-11-23/03-async-errors.md) | Preserve async-let finish cancellation and destruction | completeness | M | open |
| 120 | [F07-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Prove initializer adoption through a private O0 ARC local | completeness | M | open |
| 121 | [L09-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place one Swift SIMD2<Float> without scalarizing it | completeness | M | open |
| 122 | [G03-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Name a generic witness slot without a method-name descriptor | completeness | S | open |
| 123 | [A07-e](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover immediate continuation completion | completeness | M | open |
| 124 | [F07-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Prove adoption through an exact objc_storeStrong helper | completeness | M | open |
| 125 | [L09-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep SIMD3 padding outside source value lanes | completeness | M | open |
| 126 | [G03-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Follow one inherited protocol witness-table path | completeness | M | open |
| 127 | [A07-f](research/abi-sprints-2026-11-23/03-async-errors.md) | Join delayed continuation completion with the inline case | completeness | M | open |
| 128 | [F07-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve legacy Super's search-start distinction | completeness | M | open |
| 129 | [L10-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Place one foreign small GP record with structured provenance | completeness | M | open |
| 130 | [G03-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Follow one conditional conformance table identity | completeness | M | open |
| 131 | [A07-g](research/abi-sprints-2026-11-23/03-async-errors.md) | Distinguish group-next nil, value and error | completeness | M | open |
| 132 | [F07-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Track class-method super search through metaclasses | completeness | M | open |
| 133 | [L10-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Preserve foreign HFA whole-group exhaustion | completeness | M | open |
| 134 | [G04-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve initialized-copy witness destination identity | completeness | M | open |
| 135 | [A07-h](research/abi-sprints-2026-11-23/03-async-errors.md) | Model group wait-all completion without an invented value | completeness | M | open |
| 136 | [F04-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover resilient super dispatch by method descriptor | completeness | M | open |
| 137 | [L11-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Start Darwin unnamed arguments after named stack extent | completeness | M | open |
| 138 | [G04-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Invalidate source initialization after a proved take witness | soundness | M | open |
| 139 | [E06-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover try? optional outcomes | completeness | M | open |
| 140 | [F04-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Keep witness declaration ABI independent of implementation identity | completeness | M | open |
| 141 | [M02-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Give a proven coroutine role its own input reach | soundness | M | open |
| 142 | [G05-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Select the correct table in a two-protocol existential | completeness | M | open |
| 143 | [E06-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Preserve catch dispatch and error cleanup | completeness | M | open |
| 144 | [O02-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Keep observable last-release ordering | soundness | M | open |
| 145 | [M03-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Preserve a proved low SIMD slice across an upper-lane-only write | completeness | M | open |
| 146 | [G05-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve out-of-line existential payload identity | completeness | M | open |
| 147 | [E06-c](research/abi-sprints-2026-11-23/03-async-errors.md) | Distinguish forced-try trap from catch | completeness | S/M | open |
| 148 to 153 | [O03-a through O03-f](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | One native weak-slot transition per commit | completeness | S each | open |
| 154 | [M05-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Prove one additional complete framed forwarding shape | completeness | M | open |
| 155 | [G05-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place an existential metatype's metadata and tables | completeness | M | open |
| 156 | [E08-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Forward an untyped throwing branch tail | completeness | M | open |
| 157 | [F12-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Route unknown-object weak storage without interpreting its bits as native | completeness | M | open |
| 158 | [M06-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Keep coroutine partial return distinct from function completion | soundness | M | open |
| 159 | [G06-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Place a scalar following a proved resilient indirect formal | completeness | M | open |
| 160 | [E08-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Forward typed errors without losing reabstraction | completeness | M | open |
| 161 | [O03-g](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve checked-unowned upgrade's possible trap | completeness | M | open |
| 162 | [M07-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Require a matching authenticated return token | soundness | M | open |
| 163 | [G06-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve a generic opaque factory's result destination | completeness | M | open |
| 164 | [E11-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover foreign integer-sentinel error policy | completeness | M | open |
| 165 | [F12-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Keep unsafe unowned transport separate from checked storage | soundness | S | open |
| 166 | [M08-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Intersect effects across a backdeployment alternative | soundness | M | open |
| 167 | [G08-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Name one field selected by a dynamic field-offset vector | completeness | M | open |
| 168 | [E11-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover foreign nil-result error policy | completeness | S/M | open |
| 169 | [O04-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve the decline for ownership distinctions erased before IRGen | soundness | S | open |
| 170 | [M08-b](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Expire exact-body effects at a replacement chain | soundness | M | open |
| 171 | [G07-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Recover a scalar class metadata argument after pack lengths | completeness | M | open |
| 172 | [E11-c](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover foreign nonnil-error policy | completeness | S/M | open |
| 173 | [O04-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Retain a dependent address's proved base lifetime | completeness | M | open |
| 174 | [M10-a](research/abi-sprints-2026-11-23/01-lowering-machine.md) | Select one target-dependent effect from artifact facts | soundness | M | open |
| 175 | [G07-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Keep an invocation's pack shape separate from metadata-pack identity | completeness | M | open |
| 176 | [A06-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Bind witness async code and context size to one descriptor | completeness | M | open |
| 177 | [O06-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Pair a dynamic access token with its actual end | completeness | M | open |
| 178 | [G07-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Resolve a witness-pack element using the matching shape and index | completeness | M | open |
| 179 | [A06-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Bind an async class override descriptor | completeness | M | open |
| 180 | [O06-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve signed-access temporary writeback | completeness | M | open |
| 181 | [G07-d](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve value-pack element addresses as an address array | completeness | M | open |
| 182 | [A02-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Admit byte-accurate scoped transport state | completeness | M | open |
| 183 | [F11-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Identify a global block literal and its invoke target | completeness | M | open |
| 184 | [G07-e](research/abi-sprints-2026-11-23/02-generics-closures.md) | Gate one generic value-parameter role by descriptor version | completeness | S/M | open |
| 185 | [A08-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Establish one versioned switch-effect contract | completeness | M/L | open |
| 186 | [F11-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Identify a stack block from reaching header stores | completeness | M | open |
| 187 | [C08-a](research/abi-sprints-2026-11-23/02-generics-closures.md) | Restore one synchronous generic closure binding from its context | completeness | M | open |
| 188 | [F11-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover one scalar block capture at its proved field offset | completeness | M | open |
| 189 | [C08-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Associate a generic async forwarder's descriptor with its binding context | completeness | M | open |
| 190 | [F11-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Model block heap copy as a new storage identity | completeness | M | open |
| 191 | [C10-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Give a key-path getter its own boundary | completeness | M | open |
| 192 | [A07-i](research/abi-sprints-2026-11-23/03-async-errors.md) | Preserve cancellation callback write reach | completeness | M | open |
| 193 | [F11-e](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Apply block invocation's hidden first operand and result schema | completeness | M | open |
| 194 | [C10-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Give a key-path setter its own value/base boundary | completeness | M | open |
| 195 | [A07-j](research/abi-sprints-2026-11-23/03-async-errors.md) | Retire task-backed coroutine storage with through-dealloc | completeness | M | open |
| 196 | [F11-f](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Keep C callback arguments independent of Swift closure context | completeness | M | open |
| 197 | [C10-d](research/abi-sprints-2026-11-23/02-generics-closures.md) | Give key-path index equality its two-packet boundary | completeness | S/M | open |
| 198 | [A05-f](research/abi-sprints-2026-11-23/03-async-errors.md) | Select the SwiftTail call-preservation contract | completeness | M | open |
| 199 | [F11-g](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve argument/result conversion across a representation-changing thunk | completeness | M | open |
| 200 | [C10-e](research/abi-sprints-2026-11-23/02-generics-closures.md) | Give key-path index hash its packet/size boundary | completeness | S/M | open |
| 201 | [A07-k](research/abi-sprints-2026-11-23/03-async-errors.md) | Recognize one SwiftCoro activation boundary | completeness | M/L | open |
| 202 | [F10-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Retain foreign ownership attributes in the boundary fact | completeness | M | open |
| 203 | [C10-f](research/abi-sprints-2026-11-23/02-generics-closures.md) | Resolve one serialized generic key-path binding | completeness | M | open |
| 204 | [F10-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Correlate an imported NSError outcome with its actual out parameter | completeness | M | open |
| 205 | [C09-b](research/abi-sprints-2026-11-23/02-generics-closures.md) | Preserve differentiable original/JVP/VJP component identity | completeness | M | open |
| 206 | [F10-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve exported Swift throws to Objective-C error translation | completeness | M | open |
| 207 | [C09-c](research/abi-sprints-2026-11-23/02-generics-closures.md) | Distinguish a distributed local implementation from its thunk | completeness | M | open |
| 208 | [O07-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover a scalar _read yield without treating the continuation as value | completeness | M | open |
| 209 | [O07-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover one ordered multi-piece yield and its overflow | completeness | M | open |
| 210 | [O07-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Decode a callee-allocated coroutine's entry descriptor and allocator role | completeness | M | open |
| 211 | [O08-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Match a legacy coroutine activation's normal completion | completeness | M | open |
| 212 | [O08-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Distinguish legacy abort from normal completion | completeness | M | open |
| 213 | [O08-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Complete a new yielding accessor even when its caller throws | completeness | M | open |
| 214 | [O08-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Replace the continuation across repeated YieldMany activations | completeness | M | open |
| 215 | [X01](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Name a defined global data symbol without claiming its value | completeness | S | open |
| 216 | [X02](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Index selector references independently of function names | completeness | M | open |
| 217 | [X03](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Index exact string references as data references | completeness | M | open |
| 218 | [X04](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Cross-reference data-symbol reads and writes | completeness | M | open |
| 219 | [X05](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover a proved native Array storage count | completeness | M | open |
| 220 to 221 | [X06 and X07](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Recover Dictionary and Set counts separately | completeness | M | open |

## Phase 3: last by scope

The closed-caller async transport chain (A03), which depends on most of
the async sprints above and on the uncommitted proof work described in its
card file; dynamic replacement and foreign async completion (U01, U02);
and C++ interop (F13, O09), which is outside the Swift and Objective-C
target and ranked last.

| # | Sprint | Behaviour | Axis | Size | Status |
|---|---|---|---|---|---|
| 222 | [A03-a](research/abi-sprints-2026-11-23/03-async-errors.md) | Admit one complete local caller activation | completeness | L | open |
| 223 | [A03-b](research/abi-sprints-2026-11-23/03-async-errors.md) | Recover the first authentic closed scalar across a hop | completeness | M | open |
| 224 | [U01-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Retain declared ABI while keeping replacement target effects open | completeness | M | open |
| 225 | [U01-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Identify previous implementation separately from original definition | completeness | M | open |
| 226 | [U01-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve async replacement descriptor association | completeness | M | open |
| 227 | [U01-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve coroutine replacement's distinct descriptor category | completeness | M | open |
| 228 | [U02-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Identify the declaration's completion-block slot | completeness | S | open |
| 229 | [U02-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Associate a successful completion invocation with its Swift continuation | completeness | M | open |
| 230 | [U02-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Choose foreign-async failure from the declared sentinel polarity | completeness | M | open |
| 231 | [U02-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve exported async-to-completion direction and optional handler | completeness | M | open |
| 232 | [F13-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Represent a C++ member receiver separately from Swift Self | completeness | M | open |
| 233 | [F13-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Identify constructor destination independently of ordinary result | completeness | M | open |
| 234 | [F13-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Distinguish nontrivial indirect C++ result from register aggregate | completeness | M | open |
| 235 | [O09-a](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve nontrivial C++ copy-construction effects | completeness | M | open |
| 236 | [O09-b](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve nontrivial C++ move-construction source state | completeness | M | open |
| 237 | [O09-c](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Preserve complete destructor and cleanup responsibility | completeness | M | open |
| 238 | [F13-d](research/abi-sprints-2026-11-23/04-foreign-ownership.md) | Retain a proved virtual this adjustment | completeness | M | open |
| 239 | [A05-g](PRODUCTION-READINESS.md#2026-11-30-sprint-a05-b-a-nonsending-body-proves-where-its-formals-are) | Place an awaited call's arguments behind a callee's proven nonsending prefix | completeness | M | open: split from A05-b; `outer(a, b)` awaiting `inner(b, a)` is still `inner(?, ?)` where `inner`'s body proves its prefix |
| 240 | [F03-e](PRODUCTION-READINESS.md#2026-11-30-sprint-f03-e-a-destroying-deinit-hands-its-receiver-back) | Give a call to a destroying deinit its receiver as the result | completeness | S | fixed: x0 after the call is the object the caller passed in x20, where that is known; `swift_deallocClassInstance(self, 32, 7)` and a subclass's `return self`, see [readiness](PRODUCTION-READINESS.md#2026-11-30-sprint-f03-e-a-destroying-deinit-hands-its-receiver-back) |
| 241 | [E03-c](PRODUCTION-READINESS.md#2026-12-01-sprint-e03-b-a-typed-throw-into-the-returns-tail-names-its-case) | Name a direct typed error that carries a payload | completeness | M | open: split from E03-b; `throws(Code)` with `struct Code { var code: UInt64 }` beside a `(Double, UInt64)` result returns `{ double, i64 }`, the code in x0, and renders `throw ?` |
| 242 | [L08-e](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-a-a-full-register-bank-does-not-stop-the-other) | Place a call's other-bank arguments past a spilled one | completeness | M | open: split from L08-a; `nineIntsThenDouble(1, …, 9, x * 2)` renders its last argument `?`, and a call's layout declines whole at the first formal that does not fit |
| 243 | [E05-c](PRODUCTION-READINESS.md#2026-12-01-sprint-e05-b-a-typed-throw-handed-on-through-two-selects-is-one-forward) | Render a value a catch selects on a typed call's flag | completeness | M | open: split from E05-b; `catchTOne` (libF3Errors.O) ends in `ret` with x0 `(flag == 0) ? r0 : (arg1 * 373) - 379`-shaped selects and renders `return ?`. The flag token exists; the thrown lane's x0 is the error, not the call's result, so it needs its own name before the select can print |
| 244 | [G02-e](PRODUCTION-READINESS.md#2026-12-01-sprint-g02-b-a-generic-result-bound-to-an-int-is-that-calls-value) | Name the address of an image's own type metadata | completeness | M | open: split from G02-b; `add x1, x9, #0x10` past `…Mf` is `type metadata for M.Trio` and renders as a bare address, so a generic result bound to a local struct is not sized and `copy(t).c` is `return ?` |
| 245 | [F08-e](PRODUCTION-READINESS.md#2026-12-01-sprint-f08-a-a-message-that-returns-two-longs-is-read-by-member) | Hand on or store a two-word message result as one value | completeness | M | open: split from F08-a; `forward:` (libObjCPairResult), which returns `[self pairFrom:x + 6]`, renders the bare send with `return ?` at -O0 and no return at -O1; the members' declared names and an inherited or `id`-typed receiver are also unread |
| 246 | [L08-f](PRODUCTION-READINESS.md#2026-12-01-sprint-l08-d-a-string-split-at-x7-keeps-its-place-and-so-does-what-follows) | Read a String argument wholly on the stack as its value | completeness | M | open: split from L08-d; `callWhole` (libSplitString) renders `whole(1, …, 8, (0x656c6f6877, 0xe500000000000000), (arg0 + 42))` at -O, the two small-string words raw, and a stray `"whole"` with `?` at -Onone, where the same literal in registers reads `"split"` |
| 247 | [G02-f](PRODUCTION-READINESS.md#2026-12-01-sprint-g02-c-a-tuple-results-buffer-in-x0-is-no-formal) | Place the arguments of a call whose callee takes a tuple result buffer in x0 | completeness | M | open: split from G02-c; `useSplit` (libTupleBuffer), which calls `split(k, k &+ 1)`, renders `TupleBuffer.split<A>(?, ?)` and `return ?`: the caller's x0 is the buffer, x1 the address of k and x2 the Int, and the direct element comes back in x0 |
| 248 | [X20-a](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-a-a-dispatch-thunk-keeps-the-receiver-that-x20-already-holds) | Read a dispatch thunk's receiver from the x20 its caller set earlier | completeness | S | fixed: `sink(n); x.hashValue` reads `hashValue.getter(self: arg0)` where it read `hashValue.getter()`; in the comparison corpus all 43 instance calls through dispatch thunks now show a receiver, 14 of them named ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-a-a-dispatch-thunk-keeps-the-receiver-that-x20-already-holds)) |
| 249 | [X20-b](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-b-a-stack-buffer-that-is-sized-at-run-time-has-a-name) | Name a stack buffer that is sized at run time when it is a receiver | completeness | M | fixed: the address a probed allocation leaves in a register is `buffer<n>`, so `count<S: Sequence>` reads `makeIterator(self: buffer1)` and `next(self: buffer2)`; in the comparison corpus 37 of 43 instance calls through dispatch thunks name their receiver, up from 14 ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-b-a-stack-buffer-that-is-sized-at-run-time-has-a-name)) |
| 250 | [X20-c](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-c-a-dispatch-thunk-call-shows-its-receiver-when-x20-is-not-followed) | Show a dispatch thunk call's receiver when x20 is not followed | completeness | S | fixed: where an outlined helper sets x20, `makeIterator()` reads `makeIterator(self: ?)`; 141 thunk calls in 34 fixture images gained the receiver's place ([entry](PRODUCTION-READINESS.md#2026-12-01-sprint-x20-c-a-dispatch-thunk-call-shows-its-receiver-when-x20-is-not-followed)) |

## Landed before the queue

Found by probing while the cards were being written, and not sprints:

- `ca9eef5`: `Int64` and `UInt64` struct fields are read from registers.
- `10f90df`: the flags `bics` sets, so subset tests render.
- `bf340f3`: an inlined fragment's call keeps its library binding (found while
  preparing O06-a): runtime calls at -Osize sites show their arguments.
