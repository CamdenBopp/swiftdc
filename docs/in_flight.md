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

## OSIZEASYNC: "no suspension point" claimed for an unrecovered chain

- Source: sweep triage item OSIZEASYNC (s04-1, s03-1), ranked with s03-2.
- Started: 2026-12-04, investigation only. No source edited.
- Reproduced: at e034006e, 16 async functions in the s03 and s04 -Osize sweep fixtures print `// async function: no suspension point` above a body that hops or awaits (`P1.leaf`, `P1.chain`, `P1.catcher`). Their resume funclets print "its parent async function was not recovered".
- Plan: the soundness half first. `asyncHeaderLine` makes the claim only when the body is proven to leave solely through its ResumeParent return (the proof `isLeafAsyncCallee` already holds, hoisted in a refactor commit of its own), and otherwise says the suspension points were not recovered. Recovering chains through `OUTLINED_FUNCTION` bodies is a separate, later item.
- Left: everything. Parked until the owner says whether the sweep soundness items or the sprint queue (#87) come next.
