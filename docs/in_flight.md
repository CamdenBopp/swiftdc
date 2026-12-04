# In flight

Work that has started and has not landed. One entry per item, newest
first. An entry is written when the work starts, updated when its state
changes, and removed when the commit lands and the item is in
[fixed.md](fixed.md). An entry that stalls goes back to
[issues.md](issues.md) with what was learned. The procedure is in
[CLAUDE.md](../CLAUDE.md#tracking-files).

Each entry says: the id and where it came from, when it started, what was
reproduced and on which binary, the change so far and the files it
touches, what has been verified, and what is left.

## Sprint #91, E09-a: separate direct typed outcomes across an await

- Source: [ABI-SPRINTS.md](ABI-SPRINTS.md) row 91, the first plainly open sprint; card 23 of research/abi-sprints-2026-11-23/03-async-errors.md.
- Started: 2026-12-04, step 1 (reproduce) only. No source edited.
- Reproduced: at a55c8620 on libTypedThrowsAwait.opt.dylib (typedthrowsawait.swift, -O). `useCode` reads `await TypedThrowsAwait.codeAsync(?)`; its success continuation reads `TypedThrowsAwait.onValue(?)` and its error continuation `TypedThrowsAwait.onError(?)`. The card expects the success value in the first and `error.raw + 1000` in the second, never the success value on the error edge. So this is a decline today, a completeness sprint.
- What the analysis shows (`swiftdc lab`): resume #1 stores the awaited x0 to its context at +0x18 (`str x0, [x9, #0x18]`), then picks the continuation by `cbz x20` (0xc30 for success, 0xc60 for error) and hops. Each continuation reads that slot. Nothing seeds the slot per outcome.
- The card does not match this fixture: it says "no cross-hop value proof implied", but `useCode` hops to the generic executor between the await's return and both uses, so the value crosses in a context slot. `asyncChainSlots` declines every slot of a chain that awaits a callee that is not a leaf ("unproved-transfer-effect"), and `codeAsync` yields. Carrying that slot is a different, larger proof and is not this sprint.
- The card's shape does occur without the hop. A scratch variant with `nonisolated(nonsending)` on both functions (not yet a fixture) keeps both uses in the await-return funclet: `mov x19, x0; …; cbz x20, success; add x0, x19, #0x3e8; bl onError; …; mov x0, x19; bl onValue`. It reads `if (x20 == 0) { TTA.onValue(?) } else { TTA.onError(?) }` at a55c8620. That is the sprint: seed x0 of an await-return funclet as the awaited success value on the `x20 == 0` edge and as the error payload on the other, never at the merged entry.
- Left: add the variant to the fixture (three levels), read how the synchronous typed-throw path names an error payload on its edge (sprints E03-a, E03-b, E07-a) and reuse it, then the fix, tests, mutations, suite, blast radius. The hop case goes to issues.md as its own item when this lands.

## OSIZEASYNC: "no suspension point" claimed for an unrecovered chain

- Source: sweep triage item OSIZEASYNC (s04-1, s03-1), ranked with s03-2.
- Started: 2026-12-04, investigation only. No source edited.
- Reproduced: at e034006e, 16 async functions in the s03 and s04 -Osize sweep fixtures print `// async function: no suspension point` above a body that hops or awaits (`P1.leaf`, `P1.chain`, `P1.catcher`). Their resume funclets print "its parent async function was not recovered".
- Plan: the soundness half first. `asyncHeaderLine` makes the claim only when the body is proven to leave solely through its ResumeParent return (the proof `isLeafAsyncCallee` already holds, hoisted in a refactor commit of its own), and otherwise says the suspension points were not recovered. Recovering chains through `OUTLINED_FUNCTION` bodies is a separate, later item.
- Left: everything. Parked until the owner says whether the sweep soundness items or the sprint queue (#87) come next.
