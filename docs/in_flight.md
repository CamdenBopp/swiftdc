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

## Agent investigations, dispatched 2026-12-04

Seven read-only agents each reproduced one finding and proposed a diff in the session scratchpad (`agents/<name>/`, with `REPORT.md` or `INTEGRATOR-NOTES.md`). None of the diffs has been compiled. All seven reported on 2026-12-04; the integrator has checked only s03-2 so far. Each lands as its own item, built, tested and mutated by the integrator, in this order (soundness first):

1. s03-2: an await issued from its own resume funclet prints as a plain call at -O. Checked by the integrator. No diff yet: `AsyncFuncletIndex.isResumeCandidate` rejects a self-resume.
2. s16-1: an in-image variadic call printed complete (`vsum(3)`). Agent reproduced at -O0, -O2, -Os; diff adds a trailing `…` where the callee's incoming-stack address is taken.
3. OSIZEASYNC: the false "no suspension point" header. Agent found it at -O too (a resume funclet shared by code folding), 78 fixture entries in all; diff prints "its suspension points were not recovered" unless the body is proven to leave only through ResumeParent. 44 -Onone leaves would lose a true header until a follow-up.
4. s09-1: imported `String.hasPrefix` never labels its receiver. Diff prints a leading `self:`; four pinned tests change.
5. s08-1 remainder: enum tags in stores (`self.dir = 2`) and in field and ordered compares. Three diffs, stores first.
6. Sprint #92, F05-c: mostly delivered already; the struct argument's own value is still `?`. Diff names a two-word integer struct (`take:(3, 4)`).
7. Sprint #93, L04-b: a struct with a tuple field gets no layout. Two diffs: placement, then naming `arg0.pair.0`. Receivers excluded.

Verdicts only (in issues.md): s12-2, s08-3, s07-2.

## OSIZEASYNC: "no suspension point" claimed for an unrecovered chain

- Source: sweep triage item OSIZEASYNC (s04-1, s03-1), ranked with s03-2.
- Started: 2026-12-04, investigation only. No source edited.
- Reproduced: at e034006e, 16 async functions in the s03 and s04 -Osize sweep fixtures print `// async function: no suspension point` above a body that hops or awaits (`P1.leaf`, `P1.chain`, `P1.catcher`). Their resume funclets print "its parent async function was not recovered".
- Plan: the soundness half first. `asyncHeaderLine` makes the claim only when the body is proven to leave solely through its ResumeParent return (the proof `isLeafAsyncCallee` already holds, hoisted in a refactor commit of its own), and otherwise says the suspension points were not recovered. Recovering chains through `OUTLINED_FUNCTION` bodies is a separate, later item.
- Left: everything. Parked until the owner says whether the sweep soundness items or the sprint queue (#87) come next.
