# Verdicts on the reproduced soundness rows

A second pass, 2027-01-01, on the release build of 97d92acb: 33 skeptical verifiers re-ran the 71 rows of [REGISTER.md](REGISTER.md) that its reviewers marked soundness and reproduced, each told to refute the claim and to default to the weaker verdict. These are the verifiers' reports. A row here is still a lead until the integrator has checked it against the listing and it has a fixture in `Fixtures/Sample`; row 1 has been checked.

Tally: confirmed-wrong 50, confirmed-silent-omission 12, decline-only 6, true-as-notation-defines 3.

The probe sources are in [probes/](probes/), one directory per review area and per verifier (`verify/`); `<scratchpad>/prep/swiftsrc/` in a path below is that directory. They are build inputs for a reproduction, not fixtures: each was built with `xcrun swiftc -parse-as-library -emit-library -Onone|-O|-Osize -module-name <M> <file> -o lib<M>.<level>.dylib`, where `<M>` is the module the renders below name.

| Row | Ids | Verdict | Levels |
|---|---|---|---|
| 1 | s02-name-01 + s03-02 + b19-1 + b20-01 + b30-1 | confirmed-wrong | -Onone, -O, -Osize (all re-run with bin/cur). At -Onone both the caller's argument list and the callee's arg names are false. At -O and -Osize the callers now decline with `…` (the new fix), but the callees still name the result buffer arg0. |
| 2 | b20-02 | confirmed-wrong | -Onone, -O, -Osize (all three, structured and pseudo) |
| 3 | b20-03 | confirmed-wrong | Wrong render at -Onone only (three sites). At -O and -Osize the wrong seeds show in lab only and the render is decline-only. |
| 4 | b20-04 | confirmed-wrong | -Onone, -O, -Osize for the `mem64[arg0] = …` store line; the `C.pair(self: ?, arg0)` call line is -Osize only |
| 5 | r11-2 + r14-1 + r14-3 | confirmed-silent-omission | -Onone, -O, -Osize for the generic forms (gSD, gSubD, gInitD, gSVSet) and the class-bound getter (r14 subD); -Onone and -O for the opaque existential forms (eMD, eSubD, cSubD, r14 wName). At -Osize the opaque existential forms decline (OUTLINED_FUNCTION_n(…), indirect_call(?, recovered_args: […]), return ?). |
| 6 | r10-3 + b25-01 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce with bin/cur) |
| 7 | s06r-1 + r08-2 + r11-3 | confirmed-wrong | -O and -Osize, stripped (strip -x -T). Reproduced with the current binary: probe2 -O (both callers), probe2 -Osize (caller2 only; hashStep is not folded with the witness there and prints sub_890), probeC -Osize (PC.run), p7 -O (heading only). Not tested at -Onone: nothing folds there. |
| 8 | r11-1 | confirmed-wrong | -Onone and -O. At -Osize the same functions decline (OUTLINED_FUNCTION_n(?, …), return ?), nothing false. |
| 9 | r18-04 | decline-only | -Onone (claim's level; -O and -Osize rendered too: static object address or raw stores, claim does not apply) |
| 10 | b24-01 | confirmed-wrong | -Onone (only level claimed; -O/-Osize not checked) |
| 11 | b21-1 | confirmed-wrong | -Onone, -O, -Osize (vtable call and witness call; also a strip -x copy at -O). The unnamed-callee case prints `?` at all three levels. |
| 12 | b22-1 | confirmed-silent-omission | -O (all three sites); -Onone (withUnsafeThrowingContinuation, line 747); -Osize (checked resume #1). The asyncLet_finish half is -O only: -Osize prints `swift_asyncLet_finish(…)`. |
| 13 | b29-1 | confirmed-wrong | -O wrong (nsPlain, nsThrows, S.m funclet 1); -Osize declines (?, outlined); -Onone cannot produce the shape, not built |
| 14 | s01-1 + s02-name-02 | confirmed-wrong | -Onone, -O, -Osize (all three re-rendered with bin/cur) |
| 15 | s03-01 + r14-2 | confirmed-wrong | -O and -Osize (both reproduced with the current binary; -Onone has no such clone) |
| 16 | r08-1 + r10-1 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce, unstripped) |
| 17 | b26-01 + b29-3 | confirmed-silent-omission | -Onone, -O, -Osize (all three reproduce) |
| 18 | b26-02 + r16-02 | true-as-notation-defines | swift_getKeyPath: -Onone, -O, -Osize; swift_once: -O, -Osize (-Onone calls the addressor instead); swift_getOpaqueTypeConformance2: -O, -Osize (-Onone prints `?`) |
| 19 | s04-1 | confirmed-wrong | -O and -Osize (nothing merges at -Onone) |
| 20 | s04-2 | confirmed-silent-omission | -O and -Osize |
| 21 | s04-3 | confirmed-silent-omission | -O and -Osize |
| 22 | s04-4 | confirmed-silent-omission | -O reproduced (two sites). -Osize and -Onone: no specialization is made and the renders are correct (`return (arg0 == self)`; `let r0 = Swift.=== infix(arg0, self)`). |
| 23 | b20-05 | confirmed-silent-omission | -Onone, -O, -Osize (all reproduced on bin/cur, filtered and whole-image) |
| 24 | b20-06 | confirmed-silent-omission | -Onone as claimed (Gq useH cq and cpair, Gr callH cq, Gs callHA plus, checked against the listing). Also seen at -O and -Osize, which the row did not claim: Gq specialized useExtAny `ext(self: ?)` (listing checked at -O), Gs -Osize `plus(self: ?)`, Gr -Osize `extPairInt(self: ?)`, `ext(self: ?)` (listing not read). |
| 25 | b24-02 | confirmed-silent-omission | -Osize |
| 26 | b24-03 | confirmed-wrong | -Osize |
| 27 | b19-2 | confirmed-wrong | -Osize (not -O: there the name carries `<Arg[0] = Dead>` and the call prints `(…)`) |
| 28 | b19-3 | confirmed-wrong | -Onone (Array.count.getter); -O and -Osize (_StringObject.sharedUTF8.getter) |
| 29 | s02-name-03 | confirmed-wrong | -Onone only, as the row claims. At -O and -Osize the local type is gone and loc renders `return P3.S.m(self: arg0, arg1, arg0)`, which the listing supports (mov x2, x0; mov x0, x1; mov x1, x2; b 0xd5c). |
| 30 | s01-3 | confirmed-wrong | -Onone, -O, -Osize (all three re-rendered with bin/cur) |
| 31 | r17-01 | confirmed-wrong | -O and -Onone (no -Osize build of this two-module probe) |
| 32 | r17-03 | confirmed-wrong | -Onone only (-O prints separate returns with `return ?`; -Osize prints `return ?`) |
| 33 | s07o-2 + b21-2 | confirmed-wrong | -Onone and -O (throwMade); -Onone (NSError in Base.check). Not at -Osize: the call is spelled once and the exit is declined as machine_return(). |
| 34 | r15-01 | confirmed-wrong | -Onone (claimed level; reproduced). -O and -Osize checked for comparison: one spelling, not affected |
| 35 | b21-4 | confirmed-silent-omission | -Onone only. -O and -Osize print `swift_willThrow(self.last)`. |
| 36 | b23-1 | confirmed-wrong | -Onone (at -O and -Osize the closure, defer and helper are inlined away) |
| 37 | b23-2 | confirmed-wrong | -Onone, -O, -Osize (all three reproduced) |
| 38 | b23-3 | confirmed-silent-omission | -O (project fixture libCoroAccessors.opt.dylib, built with the experimental CoroutineAccessors feature) |
| 39 | r09-01 | confirmed-wrong | -O (libNmNoNames.O.dylib, built -O -Xfrontend -disable-reflection-names); -Onone and -Osize not built, the mechanism is metadata reading and not lowering |
| 40 | r12-span-store-named-as-case | confirmed-wrong | -O and -Osize wrong; -Onone correct (self.a = P8.Dir.e / self.b = P8.Dir.n) |
| 41 | r10-2 | confirmed-wrong | -Onone, -O, -Osize (reviewer named -Onone and -O; -Osize shows it too) |
| 42 | r08-3 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce, stripped with strip -x) |
| 43 | r08-4 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce, stripped); the new two-image probe at -Onone and -O |
| 44 | r08-5 + b27-11 | confirmed-wrong | -Onone: reproduced on both probes (PA.GenSub, MetaP.G1). -O and -Osize: not shown, prints `__swift_instantiateGenericMetadata(?, ?, ?, ?, type descriptor for GenSub)` and `return // x0 = ?`, which is decline-only. |
| 45 | b27-1 | confirmed-wrong | -Onone, -O, -Osize (W.f4c and f8 at all three; f1, f2, W.f4 at -Onone and -O; User2.joinedS at -O and -Osize) |
| 46 | b27-2 | confirmed-wrong | -O only (-Onone uses two slots and is true; -Osize is all OUTLINED_FUNCTION calls and claims nothing) |
| 47 | b29-4 | decline-only | -O and -Onone both: render prints only ? where self belongs |
| 48 | b20-10 | decline-only | -Onone, -O, -Osize: the false seed shows in lab at all three; no render is wrong at any of them (structured and pseudo identical in all 12 function/level cases). |
| 49 | s07o-1 | confirmed-wrong | -O only. -Onone has no merged thunk and renders `let r0 = P2.Alpha.alphaOnly(self: ?, arg0, arg1)`. No -Osize build of the probe exists; not checked there. |
| 50 | r13-01 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce with the current binary) |
| 51 | r13-03 | confirmed-wrong | -Onone, -O, -Osize (all three reproduce with the current binary) |
| 52 | r14-4 + b20-07 | confirmed-wrong | -Onone confirmed in both probes (Gs HA.same, P6 Box.viaActor). -O and -Osize print nothing false: HA.same is folded and renders as sub_1460 with raw args (true), Box.viaActor calls the dead-arg specialization at -O and at -Osize prints sinkObj(arg0), which is what x0 holds; returns are `return ?` at every level. |
| 53 | b21-3 | decline-only | -Onone (separate thunk and forwarder), -O and -Osize (thunk merged into the forwarder). Symptom reproduces at all three. |
| 54 | s01-2 | confirmed-wrong | -Onone, -O, -Osize (all three re-rendered with bin/cur; the claim named -Onone and -O) |
| 55 | s05-1 | confirmed-wrong | -O with library evolution (libP2.evo.O), stripped; unstripped shows a self-contradicting header instead |
| 56 | s05-3 | decline-only | -Onone only (libP1.Onone 0x56dc, libP2.Onone 0x33fc). At -O the renamed funclet is folded (libP2.O 0x1cfc, libP2.evo.O 0x1ddc) and lab shows async-funclet(none) with x22=async-callee-context |
| 57 | b29-2 | confirmed-wrong | -O (caller libPB.O.dylib; the only level the claim names). Free @concurrent caller is wrong; actor caller Reader.read declines with (self: ?, ?). -Onone not built. |
| 58 | s02-name-04 | confirmed-wrong | -Onone and -O on p7 (no -Osize build of p7 exists); -Onone and -Osize on p4. p4 at -O prints the specialization of init(größe:k:) as sub_13a8, which claims nothing. |
| 59 | s01-4 + s02-name-05 | confirmed-wrong | -Onone only (both shapes). At -O and -Osize the f callee is a nameless local rendered by body-reads (`sub_d6c(arg2, arg1)`, `sub_b78(arg0)`), which is true; the g and h calls stay positional(1) and are right. |
| 60 | r17-02 | confirmed-wrong | -Onone only (-O and -Osize inline the closure and print `return (arg0 + 1)`, which is true) |
| 61 | r13-02 | confirmed-wrong | -O and -Osize confirmed wrong; -Onone prints `return ?` (declines, nothing false) |
| 62 | r16-01 | confirmed-silent-omission | -Onone, -O, -Osize (probe A getPartial); -Onone, -O (probe B getPartialLive; no -Osize build of B exists) |
| 63 | r18-01 | confirmed-wrong | -Onone, -O, -Osize (all three re-rendered, structured and pseudo agree) |
| 64 | r18-02 | confirmed-wrong | -Onone and -O (no -Osize dylib was built for P6; not checked there) |
| 65 | r18-03 | confirmed-wrong | -Onone wrong; -O and -Osize correct (`mem8[r0 + 0x20] = (arg0 & 255)`) |
| 66 | r18-05 | confirmed-wrong | -Onone wrong; -O and -Osize print raw stores, `?`, raw x8 and `P4.sinkFives(r0)` (nothing false) |
| 67 | r09-02 | decline-only | -O (libBox.O.dylib); -Onone and -Osize not built, the sharing is in IRGen type info (GenHeap.cpp), not an optimizer pass |
| 68 | b26-03 | confirmed-wrong | -O and -Osize (fabricated argument); -Onone has no such call in the probe. Only with -Xfrontend -enable-direct-retain-release |
| 69 | b28-1 | confirmed-wrong | -Onone, -O, -Osize (all three reproduced with the current binary) |
| 70 | b28-2 | true-as-notation-defines | -O and -Osize (the reviewer built no -Onone dylib; none compiled, the claim does not depend on it) |
| 71 | b22-2 | true-as-notation-defines | -O (sub_1a0c). -Osize has a cousin, sub_17b4: `P2.leaf(?)` then `return // x0 = ?` with no await, also the documented tail-call form. |

## Row 1: s02-name-01 + s03-02 + b19-1 + b20-01 + b30-1

A tuple result with an address-only element puts its buffer(s) in x0 (x1) ahead of the formals; swiftdc seeds the formals from x0 unless the name prints its own generic clause before the argument list. Members of generic types, protocol extensions, (Any, Int), (URL, Int), (some P, Int), specializations, closures; -Onone, -O, -Osize

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all re-run with bin/cur). At -Onone both the caller's argument list and the callee's arg names are false. At -O and -Osize the callers now decline with `…` (the new fix), but the callees still name the result buffer arg0.

Fixture: <scratchpad>/prep/swiftsrc/s02-demangled-name-parsing/p5.swift: C5.pair with callC (class), G5.pair with callPair (struct). Fixture-sized. Common shape: any member of a generic type or protocol extension returning (T, Int), (Element, Bool) and the like.

Render:

```
-Onone: `P5.C5.pair(self: arg0, local_48, arg2)` in P5.callC; `initializeWithCopy value witness for A(arg0, (self + ?), ?)` in P5.C5.pair; `P5.G5.pair(self: ?, local_58, ?)` in P5.callPair. -O and -Osize: `mem64[arg0] = x8; mem64[arg0 + 0x8] = x23` in generic specialization <Swift.String> of P5.C5.pair; `mem64[arg0] = x3; mem64[arg0 + 0x8] = x4` in the G5.pair specialization; `initializeWithCopy value witness for A(arg0, (self + ?), ?)` in P5.C5.pair.
```

What the listing shows:

```
-Onone caller: `127c: mov x1, x2` (k = arg2), `1280: ldr x2, [sp, #8]` (j = arg1), `12a0: add x0, sp, #0x18` (result buffer), `12a4: bl 0xee4`. Callee: `f5c: ldr x0, [sp]` then `f70: blr x8` (copy destination is entry x0), `f8c: subs x8, x8, x1` with x8 = entry x2 (j - k = x2 - x1). So the formals are (arg2, arg1), not (local_48, arg2), and arg1 is absent from a closed list. -O specialization at 0xcdc: `cfc: mov x22, x0`, `d18: stp x8, x23, [x22]` (String stored into the buffer), `d1c: sub x19, x19, x21` with x19 = x2, x21 = x1; its caller `f38: mov x0, sp; f3c: mov x1, x2; f40: mov x2, x8; f44: bl 0xcdc`. -Osize: `c90: stp x8, x23, [x22]`, `910: stp x3, x4, [x0]`.
```

Analysis (`swiftdc lab`):

```
-Onone callee: `entry swift-instance self: C5 seeds: x0=arg0 x1=arg1 x20=self`; caller: `12a4 bl 0xee4 ; call x0=sp-0x48 x1=arg2 x2=arg1 x20=arg0 ; layout swift-signature(2)`. -O specialization: `entry swift-function seeds: x0=arg0 x1=arg1`; caller: `layout unproven-generic-layout(0)`.
```

Note: NOTATION.md defines `arg0, arg1, …` as the function's parameters in source order, and parameter 0 is k: Int in x1, so a store through arg0 is a false statement about k; no entry excuses it. The two fixes since the reviewers' binary removed only the -O and -Osize caller half. Written up in <scratchpad>/prep/swiftsrc/verify/row-1.md, raw output in <scratchpad>/prep/swiftsrc/verify/s02/row1.out. Only the s02 probe was re-run; the s03, b19, b20 and b30 probes for the other shapes in the row ((Any, Int), (URL, Int), some P, closures) were not.

## Row 2: b20-02

A call to a function with leading result buffers prints the buffers as its formals and drops or shifts the real ones (`dateDate(buffer1, buffer0)`)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three, structured and pseudo)

Fixture: Exists: pd.swift dateDate/callFoundation (libGs), or without Foundation pc.swift V2.anyInt/callV2 and pd.swift F.anyInt/callF. Shape: a non-generic function or method returning a tuple with an address-only element ((Any, Int), (Date, Date)), called where the caller's values are tracked; uncommon but ordinary.

Render:

```
Gs.dateDate(buffer1, buffer0)
Gs.F.anyInt(self: arg0, local_50)
Gr.V2.anyInt(self: (25, arg0.a), local_40, (arg1 + 24))
```

What the listing shows:

```
dateDate(k+61, 62), libGs -Onone: `1090: adds x2, x8, #0x3d` / `1094: mov x0, x20` / `109c: mov x3, x8` (w8=#0x3e) / `10a0: bl 0xee8`; callee reads j from x3 (`efc: mov x0, x3`). -O: `ec8: mov x0, x23; ecc: mov x1, x22; ed0: mov w3, #0x3e; ed4: bl 0xdc4`.
F.anyInt -O: `1348: add x0, sp, #0x20; 134c: add x1, x1, #0x48; 1350: bl 0x11cc` (k+72 in x1 dropped, buffer printed as k).
V2.anyInt -O: `19f4: mov x4, x1; 19f8: mov x3, x0; 19fc: mov x0, sp; 1a00: add x1, x2, #0x18; 1a04: mov w2, #0x19; 1a08: bl 0x1098` (self is x3:x4 = (arg0.a, arg0.b), not (25, arg0.a); k is arg1+24, j is 25).
```

Analysis (`swiftdc lab`):

```
ed4 bl 0xdc4 ; → Gs.dateDate ; call x0=stack-buffer(site: 3704) x1=stack-buffer(site: 3676) x3=0x3e ; layout swift-signature(2)
1a08 bl 0x1098 ; → Gr.V2.anyInt ; call x0=sp-0x40 x1=(arg1 + 0x18) x2=0x19 x3=argument-field(argument: 0, offset: 0) x4=argument-field(argument: 0, offset: 8) ; layout swift-leading(2)
```

Note: Could not refute. The named calls print closed lists with no `…`; the result buffers fill the formals' positions, the real formals are dropped (62 in x3, arg1+72) or shifted into the receiver. NOTATION.md gives the 'what the registers held' reading only to indirect_call and block calls (lines 56, 118), not to a named call. The lab lines show the analysis had the right register values and laid them out from x0. Written up in <scratchpad>/prep/swiftsrc/verify/row-2.md; outputs in <scratchpad>/prep/swiftsrc/verify/b20/.

## Row 3: b20-03

Self metadata and extension tables are placed without counting the leading result buffers; k is labelled a witness table

Verdict: **confirmed-wrong**. Levels: Wrong render at -Onone only (three sites). At -O and -Osize the wrong seeds show in lab only and the render is decline-only.

Fixture: Exists: pb.swift H.pair / H.cpair (libGq.Onone), also pc.swift H.tT (libGr.Onone); 29 instructions, no Foundation. Shape: unspecialized method of a generic struct returning (T, T); rare outside generic containers, and the wrong render needs -Onone.

Render:

```
(extension in Gq):Gq.H<A where A: Gq.Q>.cpair(Swift.Int) -> (A, A) {
    /* unresolved call @ 0x1770 */ indirect_call(?, recovered_args: [type metadata for Self, self, …])
Also Gq.H.pair @ 0x1428 and Gr.H.tT @ 0x2208, same line.
```

What the listing shows:

```
libGq -Onone cpair: `1720: str x1, [sp, #0x20]` (entry x1 = result buffer 1) / `1740: ldr x2, [x3, #0x10]` (H<T> metadata is x3) / `1754: ldr x8, [x8, #0x10]` (initializeWithCopy) / `176c: ldr x0, [sp, #0x20]` / `1770: blr x8`. x0 at 0x1770 is the destination of the second copy of t, not type metadata. Caller: `2168: adds x2, x8, #0x43; 216c: bl 0x1710` puts k in x2, buffers in x0/x1, metadata x3, table x4.
```

Analysis (`swiftdc lab`):

```
cpair @ 0x1710: entry swift-instance self: H seeds: x0=arg0 x1=generic-metadata(parameter: Self) x2=generic-witness-table(requirement: 0) x20=self
1770 blr x8 ; call x0=generic-metadata(parameter: Self) x1=self ; layout positional(2)
pairInt (all levels): seeds: x0=arg0 x1=generic-metadata(parameter: Self) x20=self
```

Note: The seeds are wrong at all three levels as claimed (x1 is buffer 1 or k, x2 is k labelled a witness table), but only lab shows that at -O/-Osize: there H.pairInt prints `indirect_call(?, recovered_args: [?, self, …])` (true) and pair/cpair are folded into sub_f3c printing `[…]`. 'k is labelled a witness table' never reaches a render at any level. NOTATION.md:56 does not excuse the -Onone line: the list is defined as what the argument registers held, and x0 did not hold the metadata. The `mem64[arg0] = x2` line in the <S> specialization of H.pairInt is row 1's defect, not this one. Written up in <scratchpad>/prep/swiftsrc/verify/row-3.md.

## Row 4: b20-04

Witness thunks and protocol-extension members name result buffer 0 as the Int formal; k is never forwarded (-Osize)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize for the `mem64[arg0] = …` store line; the `C.pair(self: ?, arg0)` call line is -Osize only

Fixture: Exists: pb.swift, `protocol witness for P.pair(Int) -> (Self, Self) in conformance C` (libGq.Osize, 12 instructions); also the <S> specialization of P.extPairInt at -O/-Osize (4 instructions). Shape: a protocol requirement or extension member returning (Self, Self) or (Self, Int); uncommon in app code.

Render:

```
protocol witness for Gq.P.pair(Swift.Int) -> (A, A) in conformance Gq.C : Gq.P in Gq {
    Gq.C.pair(self: ?, arg0)
    mem64[arg0] = x0
    mem64[x19] = x1
(-Onone and -O witnesses: `mem64[arg0] = x0`, `mem64[arg0] = x8`; specialization <Gq.S> of P.extPairInt at -O/-Osize: `mem64[arg0] = x2`)
```

What the listing shows:

```
libGq -Osize: `e20: mov x19, x1` / `e24: mov x21, x0` / `e28: ldr x20, [x20]` / `e2c: bl 0xd88` / `e30: str x0, [x21]` / `e34: str x1, [x19]`. Entry x0 is result buffer 0; the only source parameter k is in x2 and is never read. -Onone S witness: `d70: str x0,[sp]; d78: mov x0, x2; d80: bl 0xc8c; d84: ldr x9,[sp]; d8c: str x0,[x9]` (k is x2, the store base is entry x0). Specialization: `a64: str x2, [x0]; a68: mov x0, x1` (x0 buffer, x1 k).
```

Analysis (`swiftdc lab`):

```
@ 0xe10: entry swift-function seeds: x0=arg0
e2c bl 0xd88 ; → Gq.C.pair(Swift.Int) -> (Gq.C, Gq.C) ; call x0=arg0 ; layout swift-signature(1)
```

Note: Could not refute. `arg0` is 'the function's parameters, in source order' (NOTATION.md:66) and the thunk's only parameter is k: Int, so `mem64[arg0] = x0` states a store at address k where the listing stores through the result buffer. The register's '(-Osize)' scope is too narrow: the store line is wrong at every level. 'k is never forwarded' is true of the -Osize code (C.pair ignores k and the compiler dropped the move), so the `C.pair(self: ?, arg0)` line matches the source by accident while misdescribing x0. The unspecialized P.extPair/P.extPairInt bodies print only `[…]` or `OUTLINED_FUNCTION_12(?, ?, ?, …)`, which claims nothing. Same root as row 1 (b20-01 entry seeding); this row is its witness-thunk and specialization instances. Written up in <scratchpad>/prep/swiftsrc/verify/row-4.md.

## Row 5: r11-2 + r14-1 + r14-3

A witness call named by index and kind prints a closed argument list that omits formals: opaque-existential path never adds `…`, `, static` kinds miss the generic shape, every getter (subscripts included) is assumed to take nothing

Verdict: **confirmed-silent-omission**. Levels: -Onone, -O, -Osize for the generic forms (gSD, gSubD, gInitD, gSVSet) and the class-bound getter (r14 subD); -Onone and -O for the opaque existential forms (eMD, eSubD, cSubD, r14 wName). At -Osize the opaque existential forms decline (OUTLINED_FUNCTION_n(…), indirect_call(?, recovered_args: […]), return ?).

Fixture: r11-protocols-witness-tables/p3.swift: gSD (static method, Double), gSubD (subscript getter, Double index), eMD (method on any S, Double); also r14-existentials/p3.swift wName (String formal). Fixture-sized: three functions and a three-requirement protocol. Common shape: any protocol method with a Double/CGFloat/String formal called on `any P`, any static requirement or protocol init with arguments, any protocol subscript getter.

Render:

```
gSD: `return P3.S requirement 4 (method, static) witness for A()` | gSubD: `return P3.S requirement 0 (getter) witness for A(self: arg0)` | eMD: `return P3.S requirement 8 (method) witness for arg0(self: ?)` | eSubD: `return P3.S requirement 0 (getter) witness for arg0(self: ?)` | r14 wName: `return P3.Shape requirement 6 (method) witness for arg0(self: ?)`
```

What the listing shows:

```
eMD -O: `af4: mov v8.16b, v0.16b` ... `b04: ldr x8, [x21, #0x48]` `b08: mov v0.16b, v8.16b` ... `b18: blr x8` (d0 is set to d for the call; -Onone: `da8: ldr d0, [sp, #8]` before `dbc: blr x8`). gSD -O: d0 untouched from entry to `848: blr x8`, callee is `static func sd(_ d: Double)`. wName -O: `1020: mov x0, x20` `1024: mov x1, x19` (the two String words) before `1034: blr x8`. No `…` in any of these lists.
```

Analysis (`swiftdc lab`):

```
b18  blr x8  ; → P3.S requirement 8 (method) witness for arg0  ; call x0=[arg0 + 24] x1=[arg0 + 32] v0=float-result(arg1) x20=r@0xb00 x8=[[arg0 + 32] + 72]  ; layout positional(0)   ||   848  blr x8  ; → P3.S requirement 4 (method, static) witness for A  ; call x0=generic-metadata(parameter: A) ... v0=float-result(arg1) ...  ; layout positional(1)
```

Note: Could not refute any of the three merged sub-claims on the current binary: opaque existential path, `, static` kinds, and getters taken as argument-free all print a closed list while the listing passes a Double or a two-word String the declared callee takes. NOTATION.md line 17 defines `…` as the only marker of an open list, so these lists are closed (decision 6). Sibling forms already print `…` correctly: gMD `(self: arg0, …)`, gFVSet `(self: arg0, …)`, cMD `(…)`. Lab shows the analysis holds v0=arg1 at the call and still chooses layout positional(0)/positional(1). Write-up: <scratchpad>/prep/swiftsrc/verify/row-5.md

## Row 6: r10-3 + b25-01

A vtable-slot call on a non-self receiver prints exactly like a direct call to the base implementation, carries its address as branchTarget, and xrefs counts it as a direct caller while overrides show as uncalled

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce with bin/cur)

Fixture: <scratchpad>/prep/swiftsrc/r10-class-layout-vtables/p8.swift, function slotCall (classes B8/D8), dylibs libP8.{Onone,O,Osize}.dylib. Abstract-base variant: b25-dispatch/disp2.swift, D2.run. Fixture-sized (18 lines). Shape is very common: any non-final class method called on a parameter, field or call result where the image overrides it.

Render:

```
P8.slotCall(P8.B8) -> Swift.Int {
    return (P8.B8.v(self: arg0) + 1)
}
P8.B8.v() -> Swift.Int {
    return 1
}
JSON at 0x9ec: "branchTarget" : "0x8a0", "callee" : "P8.B8.v() -> Swift.Int", "text" : "blr\tx8"
xrefs -f P8.B8.v: callers (1): 0x9ec  P8.slotCall(P8.B8) -> Swift.Int
```

What the listing shows:

```
-O listing (objdump agrees):
  9e0:  ldr x8, [x0]
  9e4:  ldr x8, [x8, #0x58]
  9e8:  mov x20, x0
  9ec:  blr x8  ; → P8.B8.v() -> Swift.Int  self=arg0
-Onone: c24 ldr x8,[x20]; c28 ldr x8,[x8,#0x58]; c2c blr x8. -Osize: 9d0/9d4/9dc same.
The target is the word in slot 0x58 of the receiver's own metadata, not 0x8a0. Executed: run() = slotCall(D8()) returns 3 in all three dylibs (D8.v = 2, plus 1); the renders read together give 2.
```

Analysis (`swiftdc lab`):

```
9ec  blr x8   ; → P8.B8.v() -> Swift.Int  ; call x0=arg0 x20=arg0 x8=[[arg0 + 0] + 88]  ; layout swift-signature(0)
```

Note: The render names one fixed callee for a call whose target is loaded from the receiver's class, and it is spelled exactly like the real direct call in D8.direct at -Onone (`let r0 = P8.B8.v(self: ?)` for `bl 0x8ec`). NOTATION.md line 47 defines `callee(self: x, a)` only as "The receiver is x" and gives no "or an override" reading, so the notation does not cover it. I settled it by running the probe through ctypes: run() returns 3, the renders say 2. JSON carries branchTarget 0x8a0 on the blr, xrefs lists slotCall as a direct caller of B8.v, and `xrefs --unreferenced` lists D8.v's address (0x964) as uncalled while its footer's count of indirect sites (1) excludes 0x9ec. The b25 probe still shows it with the current binary: D2.run prints `let r0 = D2.Shape.area(self: arg0, arg1)`. Side observation: D8.viaSelf now prints `indirect_call(?, recovered_args: […])` at all three levels, a decline. Record: <scratchpad>/prep/swiftsrc/verify/row-6.md

## Row 7: s06r-1 + r08-2 + r11-3

In a stripped image a folded body is named after the one owner that has a metadata record; headings and every direct call take that name (free function called `Widget: Scorer.method`)

Verdict: **confirmed-wrong**. Levels: -O and -Osize, stripped (strip -x -T). Reproduced with the current binary: probe2 -O (both callers), probe2 -Osize (caller2 only; hashStep is not folded with the witness there and prints sub_890), probeC -Osize (PC.run), p7 -O (heading only). Not tested at -Onone: nothing folds there.

Fixture: Fixture-sized reduction exists: <scratchpad>/prep/swiftsrc/s06-stripped-recovery/probe2.swift (11 lines), libP2.O.stripped.dylib functions sub_8dc and sub_90c, libP2.Osize.stripped.dylib sub_8f8. For the dropped receiver: r08-context-descriptors/probeC.swift, libPC.Osize.stripped.dylib, PC.run. Frequency: any stripped optimized image where a small body is shared by a class member or witness and something with no metadata record (free function, final-class member, outlined fragment); the -Osize outliner's `mov x0, x20; b swift_retain` fragment folding with a method that returns self is likely in ordinary app code. The project's own count was 8 of 81 such sites over 425 inputs.

Render:

```
probeC -Osize stripped, in PC.run (structured and pseudo): `PC.Heavy.method()` three times (calls at 0x14b4, 0x1504, 0x1560). probe2 -O stripped: `sub_8dc { let r0 = Widget: Scorer.method(arg0); let r1 = Widget: Scorer.method((arg0 + 1)) ... }` and `sub_90c { let r0 = P2.Kennel.method(arg0); let r1 = P2.Kennel.method((arg0 + 2)) ... }`. probe2 -Osize stripped: `sub_8f8 { let r0 = P2.Kennel.method(arg0); let r1 = P2.Kennel.method((arg0 + 2)) ... }`. Unstripped controls print `sub_e7c()`, `sub_888(arg0)`, `sub_8a0(arg0)` under `// N symbols folded onto 0x… by identical code folding; none can be attributed`.
```

What the listing shows:

```
probeC: callee `e7c: mov x0, x20; e80: b 0x1c4c (swift_retain)` is the outliner's retain fragment (nm unstripped: _$s2PC5HeavyC4makeACyF and _OUTLINED_FUNCTION_24 at 0xe7c). Call sites: `14a0: str x0, [x19, #0x30]` (the Mid instance) ... `155c: ldr x20, [x19, #0x30]; 1560: bl 0xe7c`, and `1500: ldr x20, [x19, #0x28]; 1504: bl 0xe7c`. The value in x20 at 0x1560 is a Mid and at 0x14b4 a Node, so the call is not a Heavy member call, and x20 is passed and read by the callee yet absent from the closed list `()`. probe2 -O: `918: mov x19, x0; 91c: bl 0x8a0; 920: mov x20, x0; 924: add x0, x19, #2; 928: bl 0x8a0; 92c: add x0, x0, x20`. x20 at 0x91c is the caller's saved incoming x20 and at 0x928 the first call's integer result; no Kennel or Widget receiver exists, which a direct call of a class method or witness would pass in x20. Source: caller calls the free functions hashStep and mixStep.
```

Analysis (`swiftdc lab`):

```
probeC: `1560  bl 0xe7c  ; → PC.Heavy.method  ; call x20=[r@0x143c + 48] x8=[r@0x143c + 16]  ; layout body-reads(0)` and `PC.Heavy.method  @ 0xe7c  entry  swift-instance  self: Heavy  seeds: x20=self`. probe2 -O: `928  bl 0x8a0  ; → P2.Kennel.method  ; call x0=(arg0 + 2) x20=r@0x91c  ; layout body-reads(1)` and `P2.Kennel.method  @ 0x8a0  entry  swift-instance  self: Kennel  seeds: x20=self`.
```

Note: Survives, with a caveat on how strong each site is. Strongest is probeC -Osize: the call named `PC.Heavy.method()` is a retain of an array element that is a Node or a Mid, and the receiver register the callee reads is missing from a closed list (decision 6; NOTATION.md line 18 says an unproven receiver prints `self: ?`). In probe2 the name is a true name of the address (the vtable and witness table do point there, bytes identical, values and the x0 argument are right), so only the attribution at the call site is false; STABLE-1.0.md Q6 counts any name the unstripped image gives the address as right and PRODUCTION-READINESS.md's OPEN entry calls the heading 'true of the body'. No NOTATION.md line defines a metadata name as 'one of several owners'; line 131 says the opposite for the unstripped case ('which one a caller meant is not known'), and the unstripped build declines at every one of these sites. If the owner rules that a metadata name claims only the address, probe2 reduces to an absent receiver and probeC is still a silent omission. A symbol-free check exists: a direct call to a body named as an instance member or witness whose x20 is not a value of that type. r11-3 (p7 -O, 0xad8 headed `P7.Gauge.modify`, shared with NB.Node.t.modify per nm) reproduces as a heading only with body `yield ?`; its witness half was not separately probed, but probe2's `Widget: Scorer.method` is a witness case. Also seen: three different addresses (0xe58, 0xe7c, 0xe84) all headed `PC.Heavy.method`. Full record: <scratchpad>/prep/swiftsrc/verify/row-7.md; saved outputs in <scratchpad>/prep/swiftsrc/verify/s06/.

## Row 8: r11-1

genericMetadataRegisters miscounts the integer registers of aggregate and class-bound existential formals, so metadata and witness tables are seeded one register off and the wrong protocol is named

Verdict: **confirmed-wrong**. Levels: -Onone and -O. At -Osize the same functions decline (OUTLINED_FUNCTION_n(?, …), return ?), nothing false.

Fixture: r11-protocols-witness-tables/p6.swift: geDD (struct of two Doubles) and geCBX (class-bound existential `any CBP`), with protocols Q and R; same wrong line for geH4, geFF (p6), geNest and geBI (p9). Fixture-sized: two functions. Moderately common: a generic function with two constrained parameters plus a formal that is a float aggregate or a class-bound existential (a delegate).

Render:

```
geDD: `return ((/* unresolved call @ 0xe3c */ ? + P6.Q requirement 2 (method) witness for A(self: arg2, …)) + 2000)` and `indirect_call(?, recovered_args: [?, type metadata for B, ?, type metadata for A, type metadata for B, …])` | geCBX: `let r0 = P6.R requirement 1 (method) witness for B(self: arg1, …)`
```

What the listing shows:

```
Source: `t.q1() &+ u.r2()`; no q2 or r1 call exists. geDD -O (true regs x0=t x1=u x2=T x3=U x4=T:Q x5=U:R): `e20: mov x19, x5` `e24: mov x21, x3` `e28: mov x22, x1` ... `e44: ldr x8, [x19, #0x18]` `e48: mov x20, x22` `e4c: mov x0, x21` `e50: mov x1, x19` `e54: blr x8` is R requirement 2 (r2) for B on u, rendered as Q requirement 2 for A. In the recovered_args list x1 is `mov x1, x4` (the T:Q table), not type metadata for B; x3 is U's metadata, not A's. geCBX -O (true regs x2=t x3=u x4=T x5=U x6=T:Q x7=U:R): `ff0: mov x1, x6` `ff8: mov x0, x4` `1000: ldr x8, [x6, #0x10]` `1004: mov x20, x2` `1008: blr x8` is Q requirement 1 (q1) for A on t, rendered as R requirement 1 for B. llvm-objdump agrees with the listing word for word.
```

Analysis (`swiftdc lab`):

```
geDD entry seeds: x0=arg1 x1=arg2 x3=generic-metadata(parameter: A) x4=generic-metadata(parameter: B) x5=generic-witness-table(requirement: 0) x6=generic-witness-table(requirement: 1)  (true: x2..x5)  ||  e54  blr x8  ; → P6.Q requirement 2 (method) witness for A  ; call x0=generic-metadata(parameter: A) x1=generic-witness-table(requirement: 0) x20=arg2 ...  ; layout witness-shape(0)  ||  geCBX entry seeds: x0=arg0 x1=existential-witness-table(argument: 0) x2=arg1 x3=generic-metadata(parameter: A) ... x6=generic-witness-table(requirement: 1)  (arg2's register x3 is missing; true metadata at x4..x7)
```

Note: Could not refute. The seeds are one register late for DD/FF/H4/Nest (float aggregates that take no integer register) and one early for `any CBP` and BI, so the slot number is read from the wrong table and the named protocol and type parameter are both false: the reader is told q2 was called where r2 was, and r1 where q1 was. `self:` is right in both. NOTATION.md has no entry weakening `P requirement N (kind) witness for X`; line 56 excuses the recovered_args list as an argument list but not the wrong metadata names in it. Not every shape in the probes goes wrong: geCB2 (p6), geCGP and geTupDD (p9) only print `indirect_call(?, recovered_args: […])`. Write-up: <scratchpad>/prep/swiftsrc/verify/row-8.md

## Row 9: r18-04

Array-literal elements print without the element type: enum tags read as raw values, Int8 -1 as 255, Double as hex (-Onone)

Verdict: **decline-only**. Levels: -Onone (claim's level; -O and -Osize rendered too: static object address or raw stores, claim does not apply)

Fixture: r18-stdlib-layouts/p3.swift litHeadings, litNegative, litDoubles; p4.swift litI8 (fixture-sized). Common in debug builds: any array literal of a non-Int element type.

Render:

```
P3.sinkHeadings([2, 0, 3])
P3.sinkI32([0xffffffff, 2])
P3.sinkD([arg0, 0x4004000000000000])
P4.sinkI8([255, (arg0 & 0xffffffff)])
```

What the listing shows:

```
None for this row. The listing stores exactly these bits: 1670 mov w8, #2; 1674 strb w8, [x0, #0x20]; 1678 strb wzr, [x0, #0x21]; 167c mov w8, #3; 1680 strb w8, [x0, #0x22] (Heading tags 2,0,3). 1384 mov w9, #0xff; 1388 strb w9, [x0, #0x20] (Int8 -1). 16cc mov w8, #-1; 16d0 str w8, [x0, #0x20] (Int32 -1). 17fc fmov d0, #2.5; 1800 str d0, [x0, #0x28].
```

Analysis (`swiftdc lab`):

```
1684 bl 0x1604 ; → Swift._finalizeUninitializedArray<A>… ; call x0=array-literal(count: 3, site: 0x1668) ; 168c bl 0x1054 → P3.sinkHeadings(Swift.Array<P3.Heading>) ; call x0=r@0x1684
```

Note: Reproduces exactly as described, but every printed element is the stored bit pattern at the stored width; no case name or raw value is claimed. The misreading hazard is real (tag 2 is .south, a reader of `Heading: Int` takes 2 as .east; 255 for Int8 -1; hex for Double), and the callee signature gives the element type, so this is an unapplied type, a completeness gap. NOTATION.md has no line for `[a, b]` (row 265), so it cannot be true-as-notation-defines either. What settles it: the owner's definition of the form. If `[a, b]` means the elements' Swift values, this becomes confirmed-wrong; if it means stored bits, it is true. The one false element in these renders, `(arg0 & 0xffffffff)` for a byte store (138c strb w8, [x0, #0x21]), is row 65's finding, not this row's. Details: <scratchpad>/prep/swiftsrc/verify/row-9.md

## Row 10: b24-01

A closure literal compiled at a generic abstraction pattern is laid out from its printed type: a capture prints as a formal (-Onone; `map`, `filter` closures)

Verdict: **confirmed-wrong**. Levels: -Onone (only level claimed; -O/-Osize not checked)

Fixture: b24-closures-contexts/p8.swift mapPairs (stdlib map, no attributes) or p4.swift oStrInt, libP8.Onone.dylib / libP4.Onone.dylib. Common in debug builds: any capturing closure literal passed to a generic parameter (map, filter, reduce) whose formal is not one general register.

Render:

```
closure #1 ((Swift.Int, Swift.Int)) -> Swift.Int in P8.mapPairs(...) { P8.consume(arg0.1, ?) }  |  forwarder: closure #1 (arg0.0, ?)  |  P4: closure #1 (Swift.String, Swift.Int) -> Swift.Int in P4.oStrInt(...) { return P4.consume(arg1, ?) }
```

What the listing shows:

```
P8 forwarder 7cc: ldr x1, [x9, #0x10] (x9 = x20 context, so x1 = capture k); closure 770: mov x8, x0 (x0 is the pair's address); 774: mov x0, x1 (x0 = k); 788: ldr x1, [x8] (x1 = p.0); 79c: bl consume. True call is consume(k, p.0), not consume(arg0.1, ?). P4 forwarder 908: ldr x2, [x20, #0x10]; closure 8e0: mov x0, x2; 8ec: ldr x1, [x1]; 8f8: bl consume. True call is consume(k, b), not consume(arg1, ?).
```

Analysis (`swiftdc lab`):

```
P8 closure: entry swift-function seeds: x0=argument-field(argument: 0, offset: 0) x1=argument-field(argument: 0, offset: 8); 79c call x0=argument-field(argument: 0, offset: 8) x1=[argument-field(argument: 0, offset: 0) + 0]. P4 closure: seeds: x2=arg1; 8f8 call x0=arg1
```

Note: Reproduced with the current binary in structured, pseudo and the listing notes; objdump agrees with the listing. The closure's entry registers are seeded from the printed formals at their natural layout, but the closure is compiled at the generic pattern (formals by address, capture next). The capture prints as a formal field (arg0.1) or as a later formal (arg1). NOTATION.md:132 (reads at entry) only warns that extra registers exist; it does not redefine arg0.1 or arg1, and the P4 closure prints no such line. p5 oTuple shows the same render. Written up in <scratchpad>/prep/swiftsrc/verify/row-10.md

## Row 11: b21-1

On the thrown edge of a witness, vtable or unnamed callee with a typed error, x0 (the error) is named as the call's result: `report(r0)`

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (vtable call and witness call; also a strip -x copy at -O). The unnamed-callee case prints `?` at all three levels.

Fixture: b21-errors/p5.swift, functions viaClassReport and viaPTReport (about 8 lines with K, P, report). Any catch that uses the error of a throws(E) class method or protocol requirement; typed throws is still uncommon in app code.

Render:

```
let r0 = P5.K.run(self: arg0, arg1)
if (error != nil) {
    P5.report(r0)
}
(witness: `let r0 = P5.P requirement 0 (method) witness for arg0(self: ?, arg1)` then `P5.report(r0)`; -Onone prints `P5.report((r0 & 0xffffffff))`)
```

What the listing shows:

```
libP5.O viaClassReport:
1424: mov x21, #0
1428: blr x8  ; → P5.K.run(Swift.Int) throws(P5.E1) -> Swift.Int
142c: cbz x21, 0x1438
1430: bl 0x1234  ; → P5.report(P5.E1) -> ()  args(r0)
Callee K.run on its throw path: 1310: mov x0, #0 (E1.a); 1314: mov w21, #1; 1320: ret ; throw P5.E1.a
So on the x21 != 0 path x0 is the E1 error, not run's Int result. Source: `catch { report(error) }`.
```

Analysis (`swiftdc lab`):

```
1430  bl 0x1234  ; → P5.report(P5.E1) -> ()  ; call x0=r@0x1428 v0=r@0x1428  ; layout swift-signature(1)
```

Note: NOTATION.md line 49 defines `let r0 = callee(…)` as the call's result bound once, so `report(r0)` says report receives run's Int result; it receives the thrown error. The tool already declines the same shape for a direct call (`P5.t1(arg0)` then `P5.report(?)`, all levels). The register's third case, an unnamed callee, is decline-only: viaClosureReport prints `P5.report(/* unresolved call @ 0x1468 */ ?)`. Details in <scratchpad>/prep/swiftsrc/verify/row-11.md

## Row 12: b22-1

`swift_continuation_await()` and `await swift_asyncLet_finish()` print an empty list though the listing sets their arguments; NOTATION says only `…` leaves a count open

Verdict: **confirmed-silent-omission**. Levels: -O (all three sites); -Onone (withUnsafeThrowingContinuation, line 747); -Osize (checked resume #1). The asyncLet_finish half is -O only: -Osize prints `swift_asyncLet_finish(…)`.

Fixture: b22-async/p2.swift: `checked` (-O, -Osize), `unsafeThrowing` (-O), `throwingLet` (-O); dylibs b22-async/libP2.{Onone,O,Osize}.dylib. Fixture-sized already. Common: every withCheckedContinuation / withUnsafeContinuation inlined at -O.

Render:

```
(1) suspend resume partial function for P2.checked(): `swift_continuation_await()`; (1) ... P2.unsafeThrowing(): `swift_continuation_await()`; (2) ... P2.throwingLet(Int): `await swift_asyncLet_finish()` (structured and pseudo agree)
```

What the listing shows:

```
1ff4: add x0, x22, #0x10 / 2008: b _swift_continuation_await; 20e4: add x0, x22, #0x10 / 20f4: b _swift_continuation_await; 131c: add x0, x22, #0x10 / 1320: add x1, x22, #0x2b8 / 1324: add x3, x22, #0x290 (x2 set at 1304 or 1318) / 1328: b _swift_asyncLet_finish. llvm-objdump agrees.
```

Analysis (`swiftdc lab`):

```
2008  b 0x2b9c ; → swift_continuation_await ; layout positional(0)   |   1328  b 0x2b6c ; → swift_asyncLet_finish ; layout positional(0)
```

Note: Reproduced with bin/cur. RuntimeFunctions.def:2565-2569 gives swift_continuation_await one argument (ContinuationAsyncContext*, x0); :2718-2726 gives swift_asyncLet_finish four besides the context. Named call, closed list, no `…`; NOTATION.md:17 makes `…` the only open form, and the same tool prints `swift_continuation_await(…)` at other sites (-Onone line 706, -Osize line 608). Caveat: NOTATION.md:101 shows the spelling `swift_continuation_await()` in the ObjC-async row, but that row defines the suspension, not the empty list as open, so it does not excuse it. issues.md:772 lists `await swift_asyncLet_finish()` as 'none wrong', written before decision 6. Details: <scratchpad>/prep/swiftsrc/verify/row-12.md

## Row 13: b29-1

A generic hop at entry is taken as proof there is no nonisolated(nonsending) prefix; after inlining that is false and formals and the isolation cast get wrong names. The frame-slot pass also decides separately from the entry pass

Verdict: **confirmed-wrong**. Levels: -O wrong (nsPlain, nsThrows, S.m funclet 1); -Osize declines (?, outlined); -Onone cannot produce the shape, not built

Fixture: b29-actors-isolation/p3.swift `nsPlain` with libP3.O.dylib (fixture-sized: nsPlain + @concurrent cc3 + sink). Shape: a nonisolated(nonsending) function that awaits a small inlined @concurrent helper first; plausible in Swift 6.2+ code, absent in older code.

Render:

```
(1) P3.sink(arg3, arg2)
    await hop_to_executor(_swift_implicitisolationactor_to_executor_cast(arg0, arg1))
(2) P3.sink(?, ?)
    return (arg3 - arg2)
nsThrows also: if (arg3 != arg2) { return (arg3 - arg2) }
```

What the listing shows:

```
ca8: stp x4, x5, [x22, #0x30]
cac: stp x2, x3, [x22, #0x20]   ; formals a, b arrive in x2, x3
cb0: stp x0, x1, [x22, #0x10]   ; caller's isolation pair, not formals
cdc: ldp x1, x0, [x22, #0x20] ; ce4: bl sink   => sink(b, a) = sink(arg1, arg0)
ce0: ldp x19, x20, [x22, #0x10] ; mov x0,x19; mov x1,x20 ; cf0: bl _swift_implicitisolationactor_to_executor_cast  => the isolation words, not arg0/arg1
d3c: ldp x9, x8, [x22, #0x20] ; d40: sub x0, x8, x9  => returns arg1 - arg0
Source: let r = await cc3(b, a) [sink(b,a); b &- a]; sink(d, c); return r
```

Analysis (`swiftdc lab`):

```
entry async-funclet(swift-function) seeds: x2=arg0 x3=arg1 x4=arg2 x5=arg3 x22=async-context (right) but ce4 bl 0x8e8 ; call x0=arg3 x1=arg2 x20=arg1 ; cf0 ; call x0=arg0 x1=arg1 ; d50 br x1 ; exit x0=(arg3 - arg2)
```

Note: Not refuted. The entry pass seeds the formals correctly from x2, but the frame slots are named as if x0..x3 were the formals, so the resume funclets print the wrong formals in a closed argument list, the isolation cast and the return value. NOTATION.md line 66 defines argN as the parameter in source order, so no notation rule excuses it. objdump matches the listing. Record: <scratchpad>/prep/swiftsrc/verify/row-13.md

## Row 14: s01-1 + s02-name-02

An operator with `<` or `>` after its first character (`\

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three re-rendered with bin/cur)

Fixture: Yes. <scratchpad>/prep/swiftsrc/verify/s01/c14.swift (`~>` against the plain-named `tilde`, 7 lines, -Onone); also s01-mangling-grammar/p2.swift `V.|>` against `V.pipe`. Common: custom operators with `>` after the first character (`|>`, `~>`, `=>`, `>>>`) are usual in functional-style Swift; any with a float or aggregate parameter misnumbers.

Render:

```
P2.~> infix(Swift.Double, Swift.Int) -> Swift.Int {
    return (5 * arg0)
}
static P2.V.|> infix(P2.V, P2.V) -> Swift.Bool {
    return (arg0 < arg3)
}
(-Osize ~>: `return (arg0 + (arg0 << 2))`; -O/-Osize V.|>: `return (arg0 < arg3)`)
```

What the listing shows:

```
_$s2P22tgoiySiSd_SitF (-Onone):
  a6c: str d0, [sp, #8]   ; parameter 0, the Double
  a70: str x0, [sp]       ; parameter 1, the Int
  a78: mul x0, x8, x0     ; 5 * parameter 1
_$s2P21VV2ogoiySbAC_ACtFZ (-O):
  914: cmp x0, x3         ; l.a < r.b, two parameters, no fourth
  918: cset w0, lt
Control, same body and level: `C14.tilde(Swift.Double, Swift.Int) -> Swift.Int { return (5 * arg1) }`; `static P2.V.pipe(l:r:)` at -Onone prints `return (arg0.a < arg1.b)` over identical instructions.
```

Analysis (`swiftdc lab`):

```
P2.~> infix(Swift.Double, Swift.Int) -> Swift.Int @ 0xa60: entry swift-function seeds: x0=arg0  (control tilde: seeds: x0=arg1 v0=float-result(arg0)); static P2.V.|> @ 0x974: seeds: x0=arg0 x1=arg1 x2=arg2 x3=arg3
```

Note: NOTATION.md line 66 defines argN as the function's parameters in source order. Under the printed signature (Double, Int) arg0 is the Double, but the value multiplied is the Int in x0, which the tool itself calls arg1 for the plain-named twin. For V.|> the render reads a fourth parameter of a two-parameter function and drops the field projections. Nothing is declined. No notation line makes argN a register number. Call sites also print the whole signature as the callee or cut the name inside its parameter list (`P2.=> infix(Swift.Int, (arg0, closure #1 ..., 0)` at -Onone), and -O `V.pipe` prints `static P2.V.|> infix(P2.V, P2.V) -> Swift.Bool(arg0.a, ?, ?, arg1.b)`; those are ugly but their values are true per register. One compile used (the control). Record: <scratchpad>/prep/swiftsrc/verify/row-14.md

## Row 15: s03-01 + r14-2

A generic specialization of an existential-to-generic clone is seeded from the printed existential signature; later formals shift (`arg2 < 101` for `k < 101`)

Verdict: **confirmed-wrong**. Levels: -O and -Osize (both reproduced with the current binary; -Onone has no such clone)

Fixture: s03-specializations/g.swift, function useShape (clone `generic specialization <PG.Rect> of function signature specialization <Arg[0] = Existential To Protocol Constrained Generic> of PG.useShape`), dylibs libPG.O.dylib and libPG.Osize.dylib; class-bound variant r14-existentials/p5.swift takeLate4 and takeOpaque4 (libP5.O/Osize.dylib). Six-instruction body, fixture-sized as is.

Render:

```
generic specialization <PG.Rect> of function signature specialization <Arg[0] = Existential To Protocol Constrained Generic> of PG.useShape(PG.Shape, Swift.Int, Swift.Int) -> Swift.Int {
    if (arg2 < 101) {
        return (arg2 + (arg1 * arg0))
    } else {
        return PG.sink(?)
    }
}

Also (p5, -O and -Osize): `P5.sink(arg2)` in the <P5.Ob> clone of takeLate4 (source `sink(m)`, m is arg3) and `P5.sink(arg2)` in the <P5.Pt> clone of takeOpaque4 (source `sink(k)`, k is arg1); at -O takeOpaque4 also prints `return (arg1 + arg0)` for s.a + s.b.
```

What the listing shows:

```
Clone (-O 0x728, -Osize 0x72c, same in llvm-objdump):
  728: cmp x2, #0x65
  72c: b.lt 0x738
  730: mov x0, x3
  734: b 0x688 ; PG.sink
  738: madd x0, x1, x0, x2
  73c: ret
Caller driveG passes `useShape(Rect(w: a, h: b), 5, b)` as:
  6f0: mov w2, #5   (k)
  6f4: mov x3, x1   (j = b)
  6f8: bl 0x728     (x0 = w, x1 = h)
and the second call as `708: mov x2, x20` (k = a), `70c: mov w3, #9` (j).
So x0/x1 are the two words of arg0 (Rect), x2 is k (arg1), x3 is j (arg2). The render's `arg2 < 101` states j < 101 where the compare is on k; `arg2 + (arg1 * arg0)` states j + k * s where the value is k + s.w * s.h.
p5 takeLate4<Ob>: `1018: mov x19, x2` (j), `1024: mov x0, x3`, `1028: bl sink ; args(arg2)`: x3 is m (arg3), not arg2.
```

Analysis (`swiftdc lab`):

```
PG clone: `entry  swift-function  seeds: x0=arg0 x1=arg1 x2=arg2`. P5 takeLate4<Ob> clone: `entry  swift-function  seeds: x0=arg0 x1=arg1 x2=existential-witness-table(argument: 1) x3=arg2 x4=arg3`.
```

Note: Tried to refute it through notation and failed: NOTATION.md line 66 defines `arg0, arg1, …` as "The function's parameters, in source order", and the header printed over the body lists (Shape, Int, Int), so arg1 and arg2 are named claims, not declines. The entry is seeded one register per printed formal although the generic specialization replaced the existential with the concrete type (two words for Rect, one register and no witness table for the class Ob). The unspecialized FSS clone next to it has `entry none` and prints the raw `x1 < 0x65`, which is honest. `PG.sink(?)` is a decline and not part of the defect. The two fixes since the reviewers' binary do not change the render. How common: moderate. It needs a non-inlined internal function taking `any P` with formals after it, called with a concrete type in the same module at -O or -Osize; ordinary app code, though small helpers usually inline and leave no clone. Record: <scratchpad>/prep/swiftsrc/verify/row-15.md; raw outputs in <scratchpad>/prep/swiftsrc/verify/s03/row15-g.out and <scratchpad>/prep/swiftsrc/verify/s03/row15-p5.out.

## Row 16: r08-1 + r10-1

Under a resilient superclass the descriptor's vtable offset is relative but read as absolute, and a 32-bit load counts as a slot load: the InstanceSize read in `__allocating_init` / `__deallocating_deinit` is named as a method

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce, unstripped)

Fixture: r08-context-descriptors/probeA.swift, class ResSub: JSONEncoder, -f ResSub.__allocating_init (libPA.<level>.dylib). The __deallocating_deinit form needs r10-class-layout-vtables/p3.swift Cli.GKid (libCli.<level>.dylib). Shape: every class whose superclass is a resilient Swift class from another image; few per app, wrong every time.

Render:

```
let r0 = swift_allocObject(Self, (PA.ResSub.other.setter : Swift.Int & 0xffffffff), ?)   |   swift_deallocClassInstance(self, (Cli.GKid.mine() -> A & 0xffffffff), ?)
```

What the listing shows:

```
-O 0xf58: `f64: mov x0, x20` / `f68: ldr w1, [x20, #0x30]` / `f6c: ldrh w2, [x20, #0x34]` / `f70: bl swift_allocObject`. -Onone 0x1088: `1098: ldr w8, [x0, #0x30]` / `109c: mov x1, x8` (llvm-objdump agrees). x20 is the metatype; +0x30 of class metadata is the 32-bit InstanceSize and +0x34 the 16-bit InstanceAlignMask (swift/include/swift/ABI/Metadata.h:959-970), not a vtable slot. GKid -Osize: `e90: ldr x8, [x0]` / `e94: ldr w1, [x8, #0x30]` / `e98: ldrh w2, [x8, #0x34]`.
```

Analysis (`swiftdc lab`):

```
f70  bl 0x20a0  ; → swift_allocObject  ; call x0=self-isa-snapshot x1=(self-vtable-method(offset: 48) & 0xffffffff)  ; layout c-arity(3)
```

Note: The size operand of swift_allocObject is printed as a named method. No NOTATION.md entry lets a method name stand for a metadata header word. One part did not reproduce: r08's own ResSub.__deallocating_deinit loads constants and renders `swift_deallocClassInstance(self, 32, 7)`, which is true; the dealloc form shows only on r10's Cli.GKid, at all three levels. Details: <scratchpad>/prep/swiftsrc/verify/row-16.md

## Row 17: b26-01 + b29-3

Runtime entries that take a SerialExecutorRef or TaskExecutorRef by value are declared one word short per executor (14 rows); `swift_job_run(?, self)` drops an argument

Verdict: **confirmed-silent-omission**. Levels: -Onone, -O, -Osize (all three reproduce)

Fixture: <scratchpad>/prep/swiftsrc/b26-runtime-functions/p2.swift, QExec.run (also TExec.run, TExec.runBoth); dylibs libP2.{Onone,O,Osize}.dylib

Render:

```
-O/-Osize: `swift_job_run(?, self)`; `swift_job_run_on_task_executor(?, ?)`; `swift_job_run_on_serial_and_task_executor(?, ?, ?)`. -Onone: `swift_job_run(?, ?)`
```

What the listing shows:

```
-O QExec.run: `10b8: mov x2, x0` (witness table from the accessor call at 10b4); `10bc: mov x0, x19`; `10c0: mov x1, x20`; `10cc: b 0x1ea8 ; → swift_job_run args(?, self)`. Three registers passed, two printed, no `…`. TExec.run sets x0-x2 (155c-156c), two printed; runBoth sets x0-x4 (15ec-15fc), three printed. Concurrency.h:1136-1137: `SWIFT_CC(swift) void swift_job_run(Job *job, SerialExecutorRef executor)`, SerialExecutorRef is two words.
```

Analysis (`swiftdc lab`):

```
10cc  b 0x1ea8 ; → swift_job_run ; layout c-arity(2)   |   157c → swift_job_run_on_task_executor ; layout c-arity(2)   |   1610 → swift_job_run_on_serial_and_task_executor ; layout c-arity(3)
```

Note: The named runtime call prints a closed list that lacks the executor's second word (the witness table), which decision 6 (STABLE-1.0.md:294) counts as soundness. The values that do print (`?`, `self`) are right. Cause is the table row `swift_job_run v ii` (SwiftRuntimeSignatures.swift:429). I did not re-render the b29-3 half (swift_task_reportUnexpectedExecutor, isCurrentExecutorWithFlags); same table. Reduction exists: p2.swift QExec.run. Rare in ordinary Swift: only code with a custom SerialExecutor or TaskExecutor calls these entries directly. Record: <scratchpad>/prep/swiftsrc/verify/row-17.md

## Row 18: b26-02 + r16-02

A parameter IRGen passes as undef (swift_once context, swift_getKeyPath arguments, opaque-type generic arguments) prints as the stale register (`swift_getKeyPath(0x1e00, arg1)`)

Verdict: **true-as-notation-defines**. Levels: swift_getKeyPath: -Onone, -O, -Osize; swift_once: -O, -Osize (-Onone calls the addressor instead); swift_getOpaqueTypeConformance2: -O, -Osize (-Onone prints `?`)

Fixture: <scratchpad>/prep/swiftsrc/b26-runtime-functions/p2.swift keyPathFor and useGlobal; p8.swift useOpaque; <scratchpad>/prep/swiftsrc/r16-keypaths/probeB.swift kpLive

Render:

```
`return swift_getKeyPath(0x1f88, arg1)` (-O; same form at -Onone and -Osize; r16 kpLive: `swift_getKeyPath(0x1e00, arg1)`); `swift_once(0x8480, one-time initialization function for lazyGlobal, arg2)`; `swift_getOpaqueTypeConformance2(((r0 == 0) ? r0 : ?), 0xa20, 1)`
```

What the listing shows:

```
None. keyPathFor -O is `d38: adrp x0; d3c: add x0, x0, #0xf88; d40: b swift_getKeyPath`: x1 is never written, so it does hold arg1 at the call. useGlobal -O c7c-c94 writes x8, x1, x19, x0 only, so x2 holds arg2. useOpaque -O: `7cc: cbz x0, 0x7dc` then no write of x0 before `7f0: bl`, so x0 is r0 (zero) on that path and unknown on the other. NOTATION.md:45: "`callee(a, b)`: A call with these arguments, in source order as far as the callee's signature or body proves them"; the runtime declarations have the parameter.
```

Analysis (`swiftdc lab`):

```
d40  b 0x1e60 ; → swift_getKeyPath ; layout c-arity(2) (entry seeds x0=arg0 x1=arg1)   |   c94  bl 0x1ecc ; → swift_once ; call x0=0x8480 x1=0xbf4 x2=arg2 ; layout c-arity(3)
```

Note: The symptom reproduces at every level, but it is not a false statement: the entry is declared with the parameter, and the register holds exactly what is printed (for swift_once the stale word really is passed on to the initializer as its context). It misleads at source level, since the key path does not depend on `b`; printing the compiler's undef parameter as `?` would be a quality improvement, not a soundness fix. A stronger verdict would need a case where the printed value differs from the register; I saw none. Register item 8 is not a conflict: `?` prints when x2 is unknown, `arg2` when the function has a live third parameter. Reduction exists: p2.swift keyPathFor. Common shape: any non-generic key path literal or lazy global read in a function with two or three parameters. Record: <scratchpad>/prep/swiftsrc/verify/row-18.md

## Row 19: s04-1

A call to a merged (Tm) body with float formals lists a stale x register and drops the floats with no marker

Verdict: **confirmed-wrong**. Levels: -O and -Osize (nothing merges at -Onone)

Fixture: s04-thunks-helpers/m2.swift: d1, d2, callD1, callD2 with sinkD; libM2.O.dylib, libM2.Osize.dylib. Fixture-sized as is.

Render:

```
M2.callD1: return (merged ….d1(arg0, 31, arg2) + Double((arg2 + arg1)))
M2.callD2: return (merged ….d1(arg0, 47, arg2) * Double((-arg3 + (arg2 * arg1))))
```

What the listing shows:

```
callD1 -O: b1c mov x19, x2; b24 fmov d0, #1.5; b28 fmov d1, #2.5; b2c mov w1, #0x1f; b30 bl 0xa90 (merged M2.d1). x2 is not set for the call. Callee 0xa90 reads only x0, x1, v0, v1 (aa4 mov x19, x1; aa8 mov x20, x0; aac mov v8, v1; ab0 mov v9, v0) and never x2. True call: d1(1.5, 2.5, a) plus merge constant 31 in x1.
```

Analysis (`swiftdc lab`):

```
b30  bl 0xa90 ; → merged M2.d1(Swift.Double, Swift.Double, Swift.Int) -> Swift.Double ; call x0=arg0 x1=0x1f x2=arg2 v0=0x3ff8000000000000 v1=0x4004000000000000 x20=arg1 ; layout positional(3)
```

Note: The third item, arg2, is the caller's own c left in x2, which the callee never reads; the two Doubles that are passed (and that the analysis holds as constants) are absent with no `…`. NOTATION.md line 46 says a list is the arguments as far as the callee's signature or body proves them, and neither proves x2. Same at -Osize (0xb0c). The thunks d1/d2 print `merged ….d1(arg2, 31)` and `(arg2, 47)`, true but silently missing d0, d1. Shape is uncommon: needs a merged pair with a float formal before an integer one. Details: <scratchpad>/prep/swiftsrc/verify/row-19.md

## Row 20: s04-2

A merge constant appended in a float register or on the stack is dropped with no marker; two functions with different behaviour render the same

Verdict: **confirmed-silent-omission**. Levels: -O and -Osize

Fixture: Float register: s04-thunks-helpers/m2.swift f1, f2, callF1, callF2 (libM2.O/Osize.dylib). Stack: m3.swift e1, e2, callE (libM3.O/Osize.dylib). Both fixture-sized.

Render:

```
M2.f1 and M2.f2 both: return merged ….f1(arg0, arg1)
callF1: return (merged ….f1(arg0, arg1) + 1.0)
callF2: return (merged ….f1(arg1, arg0) + 2.0)
M3.e1 and M3.e2 both: return merged ….e1(arg0, arg1, arg2, arg3, arg4, arg5, arg6, arg7)
callE: return (merged ….e1(arg0, arg1, 3, 4, 5, 6, 7, 8) + 1)
```

What the listing shows:

```
M2.f1: b98 fmov d0, #0.25; b9c b 0xba8. M2.f2: ba0 fmov d0, #7.75; ba4 b 0xba8. Callee 0xba8: bb8 mov v8, v0 ... bcc mov v2, v8; bl sinkDD. M3.e1: 960 mov w8, #0x33; 964 str x8, [sp]; 968 bl 0x99c. M3.e2: 984 mov w8, #0x34; 988 str x8, [sp]; 98c bl 0x99c. Callee 0x99c: 9dc ldr x28, [x29, #0x10]; 9e0 str x28, [sp]; bl sink9.
```

Analysis (`swiftdc lab`):

```
c1c  bl 0xba8 ; call x0=arg0 x1=arg1 v0=0x3fd0000000000000 ; layout positional(2)
968  bl 0x99c ; call x0=arg0 … x7=arg7 sp+0=0x33 x8=0x33 ; layout positional(8)
```

Note: Every printed item is true, so this is an omission, not a false value: a named call with a closed list and no `…` lacks an operand the listing passes and the callee reads (decision 6; NOTATION.md line 46 and line 17). The analysis has the value (v0, sp+0 in lab) and the list drops it. f1/f2 and e1/e2 render identical bodies although they pass different constants. Inside the merged bodies the value prints `?`, a decline. Same at -Osize. Float-constant merging is plausible in numeric code; the stack case needs eight integer formals and is rare. Details: <scratchpad>/prep/swiftsrc/verify/row-20.md

## Row 21: s04-3

A merged forwarder of a parameterless closure is called with an empty list, losing the appended constant

Verdict: **confirmed-silent-omission**. Levels: -O and -Osize

Fixture: s04-thunks-helpers/m3.swift: mkA, mkB with sinkI (libM3.O.dylib, libM3.Osize.dylib). Fixture-sized.

Render:

```
partial apply forwarder for closure #1 () -> Swift.Int in M3.mkA(...) {
    merged partial apply forwarder for closure #1 ()
    return ?
}
... in M3.mkB(...) {
    merged partial apply forwarder for closure #1 in M3.mkA(Swift.Int)()
    return ?
}
```

What the listing shows:

```
mkA forwarder: 7e4 mov w0, #0x47; 7e8 b 0x834. mkB forwarder: 82c mov w0, #0x48; 830 b 0x834. Callee 0x834: 844 mov x19, x0; 854 mov x2, x19; 858 bl sinkI, which the tool itself renders as `M3.sinkI(context[0x10], context[0x10], arg0)`. llvm-objdump agrees on both forwarders at -Osize (7e4, 824).
```

Analysis (`swiftdc lab`):

```
7e8  b 0x834 ; → merged partial apply forwarder for closure #1 () -> Swift.Int in M3.mkA(Swift.Int) -> () -> Swift.Int ; layout forwarder-no-formals(0)
```

Note: A named call with a closed, empty list while x0 carries 71 or 72 and the callee reads it as arg0. NOTATION.md has no rule that makes a forwarder's empty list non-claiming; line 46 applies and `…` (line 17) is the documented way to say arguments are unproven. Nothing printed is a false value, so the verdict is the omission (soundness by decision 6). With one formal (m2.swift) the same binary prints `merged partial apply forwarder for closure #1 (arg0, 71)`, so the loss is specific to the no-formals rule. Uncommon but ordinary: two parameterless closures equal up to a constant. Details: <scratchpad>/prep/swiftsrc/verify/row-21.md

## Row 22: s04-4

A dead-argument specialization of a class method is called with no receiver and no marker though the body reads x20

Verdict: **confirmed-silent-omission**. Levels: -O reproduced (two sites). -Osize and -Onone: no specialization is made and the renders are correct (`return (arg0 == self)`; `let r0 = Swift.=== infix(arg0, self)`).

Fixture: Reduction exists: <scratchpad>/prep/swiftsrc/s04-thunks-helpers/rt.swift, `Ci.same(_ o: Ci, _ n: Int) -> Bool { o === self }` (final class, @inline(never), one dead parameter, protocol conformance for the witness site), libRT.O.dylib. Common in -O Swift: any non-inlined class method with an unused parameter gets a Tf4 dead-argument specialization.

Render:

```
RT.Ci.same(RT.Ci, Swift.Int) -> Swift.Bool {
    return function signature specialization <Arg[1] = Dead> of RT.Ci.same(arg0)
}
protocol witness for RT.Shape.same(A, Swift.Int) -> Swift.Bool in conformance RT.Ci : RT.Shape in RT {
    return (function signature specialization <Arg[1] = Dead> of RT.Ci.same(?) & 1)
}
```

What the listing shows:

```
caller: 1678: b 0x1bac   (x20 = self at entry, untouched)
witness: 176c: ldr x0, [x0] / 1770: ldr x20, [x20] / 1774: bl 0x1bac
callee _$s2RT2CiC4sameySbAC_SitFTf4ndn_n: 1bac: cmp x0, x20 / 1bb0: cset w0, eq / 1bb4: ret
```

Analysis (`swiftdc lab`):

```
1678  b 0x1bac  ; → function signature specialization <Arg[1] = Dead> of RT.Ci.same(RT.Ci, Swift.Int) -> Swift.Bool  ; layout body-reads(1)   |   callee @0x1bac: entry swift-function seeds: x0=arg0   |   1774 bl 0x1bac ; call (nothing known) ; layout body-reads(1)
```

Note: The named call prints a closed one-element list with no `…` and no `self:`, while the callee's first instruction reads x20 and the witness loads x20 just before the call. NOTATION.md line 46 says the list is what the callee's signature or body proves; the body proves x20, so the notation does not cover it (lines 17 and 18, `…` and `self: ?`, are the forms that would). The layout is body-reads(1), which counts x0 only, and the specialization's entry is classed swift-function with no receiver. In RT.Ci.same the missing receiver is known (lab seeds x20=self). The unspecialized Sq witness in the same image prints `RT.Sq.same(self: ?, ?, ?)`, so only the specialized name loses the receiver. Not confirmed-wrong: `arg0` is right and the specialization's own body declines with `return ?`. objdump agrees with the listing. Details: <scratchpad>/prep/swiftsrc/verify/row-22.md

## Row 23: b20-05

Receiver absent when hidden polymorphic words or a buffer print as extra arguments

Verdict: **confirmed-silent-omission**. Levels: -Onone, -O, -Osize (all reproduced on bin/cur, filtered and whole-image)

Fixture: b20-generic-arguments/pb.swift (libGq.{Onone,O,Osize}.dylib), function useExt<T: P>: calls t.extGen(S(v: 1), k &+ 43), t.extPair(k &+ 41), t.extPairInt(k &+ 42). Already fixture-sized.

Render:

```
(extension in Gq):Gq.P.extGen<A where A1: Gq.Q>(local_48, (arg1 + 43), type metadata for A, type metadata for Gq.S, ?, 0x4020)   [-Onone, -O; -Osize prints ? for the third]. Also: (extension in Gq):Gq.P.extPair(buffer1, buffer0, (arg1 + 41)) and (extension in Gq):Gq.P.extPairInt(buffer1, (arg1 + 42))
```

What the listing shows:

```
-Onone: 18b8 stur x20, [x29, #-0xa8] (arg0 saved); 1a1c ldur x20, [x29, #-0xa8]; no write to x20 until 1a84 bl 0xaec (extGen). -O: 13a0 mov x20, x22; 13e0 bl 0xaec. -Osize: 1300 mov x20, x22; 1338 bl 0xadc. The receiver (address of t) is passed in x20 and the closed list has neither it nor `self: ?` nor `…`.
```

Analysis (`swiftdc lab`):

```
1a84 bl 0xaec ; → (extension in Gq):Gq.P.extGen<A where A1: Gq.Q>(A1, Swift.Int) -> Swift.Int ; call x0=sp-0x48 x1=(arg1 + 0x2b) x2=generic-metadata(parameter: A) x3=0x4070 x4=generic-witness-table(requirement: 0) x5=0x4020 x8=0x4060 ; layout positional(6).   extPair: 1998 bl 0xa10 ; call x0=stack-buffer x1=stack-buffer x2=(arg1 + 0x29) x3=generic-metadata(parameter: A) x4=generic-witness-table(requirement: 0) x20=arg0 ; layout positional(4)
```

Note: Every printed value is what its register holds (x2 Self metadata, x3 U metadata, x4 Self: P table, x5 U: Q table), so nothing printed is false; the defect is the missing receiver on a named closed list, which decision 6 (STABLE-1.0.md line 294) counts as soundness. NOTATION.md line 18 defines `self: ?` for this and it is not printed, though `ext(self: ?, (arg1 + 40))` two lines above does print it. For extPair lab even knows x20=arg0. The extension-member fix in the newer binary does not reach these calls. Shape: a protocol-extension method that is generic itself or returns (Self, X), called on a generic value; ordinary in protocol-oriented Swift. File: <scratchpad>/prep/swiftsrc/verify/row-23.md

## Row 24: b20-06

The `…` marker is lost on a statement call with an empty list: `cq(self: ?)` for a one-formal member (-Onone, seven sites)

Verdict: **confirmed-silent-omission**. Levels: -Onone as claimed (Gq useH cq and cpair, Gr callH cq, Gs callHA plus, checked against the listing). Also seen at -O and -Osize, which the row did not claim: Gq specialized useExtAny `ext(self: ?)` (listing checked at -O), Gs -Osize `plus(self: ?)`, Gr -Osize `extPairInt(self: ?)`, `ext(self: ?)` (listing not read).

Fixture: b20-generic-arguments/pb.swift (libGq.Onone.dylib), function useH<T: Q>: `h.cq(k &+ 66)` alone is enough. Fixture-sized.

Render:

```
(extension in Gq):Gq.H<A where A: Gq.Q>.cq(self: ?)
(extension in Gq):Gq.H<A where A: Gq.Q>.cpair(self: ?)
-O: (extension in Gq):Gq.P.ext(self: ?)
```

What the listing shows:

```
-Onone: 2134 adds x0, x8, #0x42; 2138 bl 0x16bc ; → …cq(Swift.Int) -> Swift.Int  self=?   (k + 66 is passed in x0). 2158 ldur x0, [x29, #-0xa8]; 2144 ldur x1, [x29, #-0xb0]; 2168 adds x2, x8, #0x43; 216c bl 0x1710 ; → …cpair(Swift.Int) -> (A, A)  self=?. -O: 1c0c add x0, x22, #0x32; 1c18 mov x20, x23; 1c1c bl 0x9e0 ; → (extension in Gq):Gq.P.ext(Swift.Int) -> Swift.Int  self=?. Each callee takes one Int; the list is closed with no argument, no `?` and no `…`.
```

Analysis (`swiftdc lab`):

```
2138 bl 0x16bc ; → (extension in Gq):Gq.H<A where A: Gq.Q>.cq(Swift.Int) -> Swift.Int ; layout positional(0)
216c bl 0x1710 ; → (extension in Gq):Gq.H<A where A: Gq.Q>.cpair(Swift.Int) -> (A, A) ; layout positional(0)
```

Note: NOTATION.md line 17 makes `…` the mark for a callee that takes arguments not proven; it is absent here. In the same function `Gq.H.plain(self: ?, ?)` prints the unknown argument, and the consumed call in useL keeps the marker (`…lq(self: ?, …)`), so the loss is specific to a statement call whose list is cut to empty. Mechanism not isolated by me either: at each site the argument register holds an untracked value and lab reports positional(0). The row's "-Onone only" is too narrow. Shape: a constrained-extension or protocol-extension method called from a generic caller with untracked arguments; common in debug builds, present in optimized ones. File: <scratchpad>/prep/swiftsrc/verify/row-24.md

## Row 25: b24-02

A direct call to a partial-apply forwarder drops the context with no marker (-Osize)

Verdict: **confirmed-silent-omission**. Levels: -Osize

Fixture: b24-closures-contexts/p2.swift make + makeAndCall, libP2.Osize.dylib. Occasional: a returned closure called directly where the forwarder is not inlined, mostly -Osize.

Render:

```
P2.make<A where A: P2.P>(arg0, 4)
let r0 = partial apply forwarder for closure #1 in P2.make<A where A: P2.P>(A, Swift.Int)(11)
return r0
```

What the listing shows:

```
12e0: bl make; 12e4: mov x20, x1; 12e8: mov w0, #0xb; 12ec: bl forwarder. Forwarder 1284: ldp x0, x1, [x20, #0x10] and 12a8: ldr x21, [x20, x8] read the context. The closed list (11) has no context, no `…` and no `?`.
```

Analysis (`swiftdc lab`):

```
12ec call x0=0xb x1=r@0x12e0.hi x20=r@0x12e0.hi ; layout positional(1)
```

Note: Reproduced in structured, pseudo and the listing note (args(11)); objdump agrees. Nothing printed is a false value: 11 is x0 and r0 is the result. The defect is the absent context, which the analysis holds (x20 = second word of make's result) and the callee provably reads. make(arg0, 4) prints as a statement with an unused result, so the text has no link between the closure made and the one called. NOTATION.md has no line hiding a forwarder's context; lines 18 and 120 print or mark such operands. Caveat: the context travels in the swiftself register and is not a source formal, so whether decision 6's 'argument or receiver' covers it is the owner's definition call. If it is ruled bookkeeping this drops to decline-only and NOTATION.md needs a line saying so. Written up in <scratchpad>/prep/swiftsrc/verify/row-25.md

## Row 26: b24-03

A formal the callee never reads prints from a leftover register, and the listing and structured views disagree (-Osize)

Verdict: **confirmed-wrong**. Levels: -Osize

Fixture: b24-closures-contexts/p7.swift dis and aa, libP7.Osize.dylib. Occasional at -Osize (a callee that ignores a formal and is not specialized away); rare at -O.

Render:

```
dis closure: let r0 = P7.gpeek<A>(arg1)
return (P7.gpeek<A>(r0) + r0)
aa closure (structured/pseudo): P7.gpeek<A>()
aa closure (listing note at 908): args(type metadata for Swift.Array<Swift.Int>)
```

What the listing shows:

```
gpeek is 7ac: ldur x8, [x1, #-8]; 7b0: ldr x0, [x8, #0x40]; 7b4: ret, so it never reads x0. dis closure: 894-898 x1 = metadata for Int; 89c: bl gpeek; 8a0: mov x19, x0; 8a4-8a8 x1 = metadata for String; 8ac: bl gpeek. Nothing writes x0 before either call; the source passes the String c to the second call, not the first call's result. aa closure: 900: bl __swift_instantiateConcreteTypeFromMangledNameV2; 904: mov x1, x0; 908: bl gpeek: x0 is the leftover metadata, the source passes the array b.
```

Analysis (`swiftdc lab`):

```
dis: 89c call x0=arg1 x1=[0x4010]; 8ac call x0=r@0x89c x1=[0x4008] ; layout swift-signature(1). aa: 908 call x0=r@0x900 x1=r@0x900 v0=r@0x900 ; layout swift-signature(1)
```

Note: All three parts reproduce with the current binary; the extension-member fix did not touch them. (1) dis: the second call prints the first call's result as its argument; x0 does hold it, but only as a leftover the callee never reads. issues.md:384 unread-formal-stale-argument already classes this as soundness with the remedy 'render ?'. The first call's arg1 matches the source by accident: x0 is really the address of the Double (dis 868: sub x0, x29, #8, forwarded untouched by gtriple), seeded as arg1 from the printed type (row 10's mechanism). (2) aa structured prints a closed empty list for a one-formal named callee with no `…` or `?`, a silent omission by decision 6. (3) The listing note for the same call prints the stale metadata as the formal, so the two views disagree. Caveat: if a named call's list is read as register contents (NOTATION.md grants that only to indirect_call recovered_args), the dis half weakens to true-as-notation-defines; the aa empty list stands regardless. Written up in <scratchpad>/prep/swiftsrc/verify/row-26.md

## Row 27: b19-2

At -Osize LLVM removes a dead parameter of a private function under an unchanged name; swiftdc lays it out from the name (`foldedArg(arg1, arg1)`)

Verdict: **confirmed-wrong**. Levels: -Osize (not -O: there the name carries `<Arg[0] = Dead>` and the call prints `(…)`)

Fixture: b19-calling-convention/p8.swift, `foldedArg` called from `drive`, libP8.Osize.dylib; already fixture-sized. Rare shape: a private non-inlined function with a parameter dead after optimization, built at -Osize.

Render:

```
let r0 = P8.(foldedArg in _0A25…)(arg1, arg1)
let r1 = P8.(foldedArg in _0A25…)(arg0, ?)
foldedArg body: return P8.sink(arg0, 0)
```

What the listing shows:

```
foldedArg: adc: mov x1, #0 ; ae0: b sink  (x1 overwritten unread; one register taken, and the source passes `b` to sink's first parameter)
drive: b74: mov x0, x1 ; b78: bl 0xadc  (source foldedArg(a, b): only b is passed)
       b80: mov x0, x23 ; b84: bl 0xadc  (source foldedArg(41, a): only a is passed, no `mov w0, #41` exists)
```

Analysis (`swiftdc lab`):

```
b78 bl 0xadc ; call x0=arg1 x1=arg1 … ; layout swift-signature(2)
b84 bl 0xadc ; call x0=arg0 ; layout swift-signature(2)
foldedArg entry swift-function seeds: x0=arg0 x1=arg1
```

Note: Reproduced on the current binary. The two-Int layout comes from the unchanged symbol name; the compiled function takes only its second formal in x0. The render states the first argument as `b` where the source passes `a`, and as `a` where the source passes 41; the body names the first formal where the value is the second. Caveat: the binary alone proves only that x1 is not an argument (0xadc), so the two-entry closed list is false; which formal survived needs the source or the -O build. NOTATION.md line 44 says a named call's list is arguments as far as the signature or body proves them, and no `?` or `…` marks the doubt. In passing, same cause, not judged: `bigRead(?, 42)` at -Osize. Details: <scratchpad>/prep/swiftsrc/verify/row-27.md

## Row 28: b19-3

A getter of an imported value type is laid out by position and shows the caller's leftover registers as arguments

Verdict: **confirmed-wrong**. Levels: -Onone (Array.count.getter); -O and -Osize (_StringObject.sharedUTF8.getter)

Fixture: b19-calling-convention/p6.swift: `countOf` at -Onone and `parse` at -O/-Osize (also p4.swift `getters` at -Onone); already fixture-sized. Very common: `array.count` in any -Onone function with three or more parameters, `Int(string)` in optimized code.

Render:

```
-Onone getters: let r0 = Swift.Array.count.getter(arg0, type metadata for Swift.Int, arg2, arg3)
-Onone countOf: return (Swift.Array.count.getter(arg0, type metadata for Swift.String, arg2, arg3) + arg3)
-O/-Osize parse: Swift._StringObject.sharedUTF8.getter(?, ?, arg1, arg2)
```

What the listing shows:

```
getters -Onone: a74: str x2,[sp,#0x60] ; a78: str x3,[sp,#0x40] (spills only) ; aa0: adrp x1 ; aa4: ldr x1,[x1,#0x10] ; aac: bl 0xd68  (only x1 is set; x2, x3 are the caller's own s and k from entry)
parse -O: 9b8: mov x1, x21 ; 9bc: mov x19, x2 ; 9c0: bl 0x1460 ; 9c4: mov x2, x19  (caller saves and restores its own b around the call)
parse -Osize: 948: mov x0, x20 ; 94c: mov x1, x22 ; 950: bl 0x1398
```

Analysis (`swiftdc lab`):

```
aac bl 0xd68 ; → Swift.Array.count.getter ; call x0=arg0 x1=[0x4010] x2=arg2 x3=arg3 x8=arg0 ; layout positional(4)
9c0 bl 0x1460 ; → Swift._StringObject.sharedUTF8.getter ; call x2=arg1 x3=arg2 ; layout positional(4)
```

Note: Reproduced on the current binary at all three levels. Array.count.getter takes self and Element metadata; sharedUTF8.getter takes the two words of self. The extra entries are the caller's formals left in x2 and x3, printed as arguments of a named call with a closed list. NOTATION.md line 44 defines that list as arguments; only `indirect_call(?, recovered_args: …)` (line 56) is defined as register contents. Same defect class as the leftover-register fixes b75b2c0e and 97d92acb, on the positional(4) fallback for a getter of an imported struct. Other getters in the probe (Int/Double description, Character.isNumber, Collection.first/isEmpty, and the specialised copy's `sharedUTF8.getter(self: ?)`) print true declines. Details: <scratchpad>/prep/swiftsrc/verify/row-28.md

## Row 29: s02-name-03

A member of a function-local type prints its context after it; calls go positional and show a stale register as an argument (-Onone)

Verdict: **confirmed-wrong**. Levels: -Onone only, as the row claims. At -O and -Osize the local type is gone and loc renders `return P3.S.m(self: arg0, arg1, arg0)`, which the listing supports (mov x2, x0; mov x0, x1; mov x1, x2; b 0xd5c).

Fixture: <scratchpad>/prep/swiftsrc/s02-demangled-name-parsing/p3.swift, function loc, -Onone. Fixture-sized. Moderate in debug builds (types declared inside functions, tests, previews), absent at -O where they inline.

Render:

```
P3.loc(Swift.Int, Swift.Int) -> Swift.Int {
    init(q:)(arg0, arg1)
    return lm(arg1, arg0, arg0)
}
```

What the listing shows:

```
`2e2c: bl 0x2e4c ; → init(q: Swift.Int) -> L #1 in P3.loc(…)`: the callee's printed head has one parameter and its whole body is `2e4c: ret`. x1 is loc's incoming b, never written before the call (2e14 to 2e28 only store x0, x1 and xzr to the frame). The second argument does not exist. For lm: `2e30: ldr x1, [sp]; 2e34: mov x2, x0; 2e38: ldr x0, [sp, #8]; 2e3c: bl 0x2e50`, body `subs x8, x1, x0; adds x0, x8, x2`: the three values are right, but x2 is the receiver (self.q) and prints as an unlabeled third argument of a two-parameter method.
```

Analysis (`swiftdc lab`):

```
`2e2c bl 0x2e4c ; call x0=arg0 x1=arg1 … ; layout positional(2)`; `2e3c bl 0x2e50 ; call x0=arg1 x1=arg0 x2=arg0 ; layout positional(3)`; init: `entry swift-function seeds: x0=arg0`, `exit x0=arg0`.
```

Note: The false statement is the stale arg1 in `init(q:)(arg0, arg1)`: NOTATION.md gives `callee(a, b)` as a call with these arguments as far as the signature or body proves them, and neither proves a second one; the list carries no `…` or recovered_args. The lm line is weaker: values true, receiver mislabelled as a formal (the known extension-self-after-formal-unlabeled shape). Written up in <scratchpad>/prep/swiftsrc/verify/row-29.md, raw output in <scratchpad>/prep/swiftsrc/verify/s02/row29.out.

## Row 30: s01-3

A call to a default-argument generator is given a leftover register as its argument

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three re-rendered with bin/cur)

Fixture: Yes. s01-mangling-grammar/p2.swift, `label(_:_:loud:)` with `useDefaults` (a non-constant Bool default, called after another call). Common: Bool parameters with defaults are everywhere; at -Onone every such default is a generator call masked with `& 1`, and x0 nearly always holds a prior result or the caller's first argument.

Render:

```
let r1 = Swift.String.count.getter(P2.label(_:_:loud:)(arg0, 4, (default argument 2 of P2.label(_:_:loud:)(r0) & 1)), ?)
```

What the listing shows:

```
-O useDefaults:
  cdc: bl 0xa3c        ; P2.scale -> r0
  ce0: mov x21, x0     ; x0 is scale's leftover result
  ce4: bl 0xa90        ; default argument 2 of P2.label  args(r0)
  ce8: and w2, w0, #1
generator _$s2P25label__4loudSSSi_SiSbtFfA1_ (takes no parameters):
  aac: mov x0, x19     ; x0 overwritten before any read
  abc: ldr x8, [x19] ; ac0: cmp x8, #3 ; ac4: cset w0, gt
-Onone 12a4 and -Osize c78: the same `bl` with args(r0).
```

Analysis (`swiftdc lab`):

```
ce4  bl 0xa90  ; → default argument 2 of P2.label(_: Swift.Int, _: Swift.Int, loud: Swift.Bool) -> Swift.String  ; call x0=r@0xcdc  ; layout positional(1)
```

Note: A named call with a closed list `(r0)` states the generator is passed P2.scale's result. The generator takes nothing and never reads x0. NOTATION.md line 48 defines the intended form `callee(a, default argument 1)`, which the `bump` call in the same statement gets; the `label` one misses the fold because the Bool result goes through `and w2, w0, #1`. Only `indirect_call(?, recovered_args:)` and block calls (lines 56, 118) are defined as 'what the registers held', so notation does not cover this. The plain listing shows the same mechanism on the other two generators (`args(arg0, arg1)` for scale's at all levels, `default argument 1 of P2.C.bump(_:by:)(r0)` at -Onone), hidden in the structured view. No compile. Record: <scratchpad>/prep/swiftsrc/verify/row-30.md

## Row 31: r17-01

A static stored property addressor of another image prints with the caller's arguments and an invented self

Verdict: **confirmed-wrong**. Levels: -O and -Onone (no -Osize build of this two-module probe)

Fixture: Exists: r17-globals-lazy-init/p4/A.swift `free3` (and `C.poke`) with p4/B.swift `Cfg.level`/`Cfg.lazyLevel`; libA.O.dylib, libA.Onone.dylib, libB.dylib. Common shape: any use of another module's static stored property as the first call of a function that has parameters.

Render:

```
-O free3: `let r0 = B.Cfg.level.unsafeMutableAddressor(self: arg1, arg0, arg1, arg2)`; -O poke: `B.Cfg.lazyLevel.unsafeMutableAddressor(arg0, arg1)`; -Onone free3: `let r0 = B.Cfg.level.unsafeMutableAddressor(arg0, arg1, arg2)` and `B.Cfg.lazyLevel.unsafeMutableAddressor(…)`; -Onone pull: `B.Cfg.level.unsafeMutableAddressor(arg0)`
```

What the listing shows:

```
free3 -O: `b98: mov x20, x1` is a callee-saved copy of arg1 read later by `bd8: add x9, x19, x20`, not a receiver; `ba0: bl 0xc88` is the stub for `_$s1B3CfgV5levelSivau`. The callee in libB.dylib is `788: adrp x0, 0x8000; 78c: add x0, x0, #0; 790: ret` and reads no argument register or x20; lazyLevel's addressor (0x87c) reads none either. The tool prints the same callee as `B.Cfg.level.unsafeMutableAddressor()` in poke.
```

Analysis (`swiftdc lab`):

```
ba0  bl 0xc88 ; → B.Cfg.level.unsafeMutableAddressor : Swift.Int ; call x0=arg0 x1=arg1 x2=arg2 x20=arg1 ; layout positional(3)   |   adc  bl 0xc94 ; → B.Cfg.lazyLevel.unsafeMutableAddressor : Swift.Int ; call x0=arg0 x1=arg1 ; layout positional(2)
```

Note: Still reproduces on the current binary; the extension-member fix did not touch it. NOTATION.md line 46 says a named call's list is what the callee's signature or body proves and line 47 says `self: x` is the receiver; here the layout is positional and the callee provably takes nothing. Module-level globals of B (`B.shared`, `B.lazyShared`) print `()` correctly (layout c-arity(0)); only the type-qualified static form is wrong. The -Onone `(…)` is also off, since line 17 says it means the callee takes arguments. Details: <scratchpad>/prep/swiftsrc/verify/row-31.md

## Row 32: r17-03

The lazy var getter's result select re-reads a tag the taken branch just overwrote; the condition as written is false on both paths (-Onone, every lazy var)

Verdict: **confirmed-wrong**. Levels: -Onone only (-O prints separate returns with `return ?`; -Osize prints `return ?`)

Fixture: Exists: r17-globals-lazy-init/p3.swift `Holder.cached.getter` (libP3.Onone.dylib). Stronger one I built: verify/r17/v32.swift `H.pickStale` (libV32.Onone.dylib), where the same mechanism prints a wrong value. Common shape: every lazy var getter in a debug build.

Render:

```
`if ((self.$__lazy_storage_$_cached[8..<9] & 255) == 1) { let r0 = P3.make(11); self.$__lazy_storage_$_cached[0..<8] = r0; self.$__lazy_storage_$_cached[8..<9] = 0 }` then `return (((self.$__lazy_storage_$_cached[8..<9] & 255) == 1) ? r0 : self.$__lazy_storage_$_cached[0..<8])`. Sibling pickStale: `if ((self.tag & 255) == 1) { let r0 = V32.make(arg0); self.tag = 0 }` then `return (((self.tag & 255) != 1) ? 5 : r0)`
```

What the listing shows:

```
Lazy getter: `1384: ldrb w8, [x20, #0x18]` reads the tag once before `1398: b.eq 0x13b8`; the taken path does `13f8: strb wzr, [x8, #0x18]` then `1400: ldr x0, [sp, #0x10]` (make's result from the stack, no reload of the field). The printed condition stands after the store, so it is false on the path the code took as true. pickStale: `bdc: ldrb w8, [x20, #0x18]`, `bfc: b.ne`, `c08: bl make`, `c10: str x0, [sp, #0x10]`, `c3c: strb wzr, [x8, #0x18]`, `c44: ldr x0, [sp, #0x10]`: the code returns make(n) when the tag was 1, the render as written returns 5 on every path.
```

Analysis (`swiftdc lab`):

```
1418  ret ; exit x0=(((self[24] & 0xff) == 1) ? r@0x13c0 : self[16])   |   pickStale: c68  ret ; exit x0=(((self[24] & 0xff) != 1) ? 5 : r@0xc08)
```

Note: For the lazy getter itself the returned value as written is still right, because the fallback arm reads the payload the branch just stored; only the condition is false. So on that function alone a weaker reading (misleading, no false value) is defensible. I call it wrong because the condition is stated and contradicted, and because the identical mechanism prints a false return value in pickStale. A plain stale load declines correctly (`swapOld` prints `self.plain = arg0; return ?`), so the gap is that a select's condition and field-read arm are not killed by a store to the field they read. NOTATION.md has no row that makes a field read mean an earlier value. Details: <scratchpad>/prep/swiftsrc/verify/row-32.md

## Row 33: s07o-2 + b21-2

One call is printed twice: `swift_willThrow(X(...))` then `throw X(...)` for a single `bl`

Verdict: **confirmed-wrong**. Levels: -Onone and -O (throwMade); -Onone (NSError in Base.check). Not at -Osize: the call is spelled once and the exit is declined as machine_return().

Fixture: b21-errors/p5.swift `throwMade` (libP5.Onone.dylib, libP5.O.dylib); also s07-objc-interop-symbols/p1.swift `Base.check` at -Onone. `throw f(x)` / `throw SomeError(...)` through a non-inlined call is very common Swift.

Render:

```
swift_willThrow(P5.makeErr(arg0))
throw P5.makeErr(arg0)

(Base.check -Onone) swift_willThrow(__C.NSError.__allocating_init(domain:code:userInfo:)(Swift.String.init(...)("d", 1, 1), arg0, ?))
throw __C.NSError.__allocating_init(domain:code:userInfo:)(Swift.String.init(...)("d", 1, 1), arg0, ?)
```

What the listing shows:

```
-Onone: 1ec4: bl 0x1e18 (P5.makeErr, the only call); 1ec8: mov x21, x0; 1ed0: bl 0x2a70 (swift_willThrow); 1ee8: ret
-O: 1584: bl 0x152c (makeErr); 158c: mov x21, x0; 1590: bl 0x1c94 (swift_willThrow); 15a4: ret
Base.check -Onone: 2938: bl 0x2728 (NSError.__allocating_init, once); 2940: mov x21, x0; 2948: bl swift_willThrow; 295c: ret
```

Analysis (`swiftdc lab`):

```
1ec4 bl 0x1e18 ; → P5.makeErr ; call x0=arg0 ; layout swift-signature(1)
1ed0 bl 0x2a70 ; → swift_willThrow ; call x0=r@0x1ec4 ; layout will-throw(1)
1ee8 ret ; exit x21=r@0x1ec4
```

Note: Reproduced with the current binary. NOTATION.md:49 says a result read more than once is bound with `let r0 = callee(…)` "so the call is not spelled at every use", so two spellings read as two calls (two evaluations of makeErr, two NSError allocations, and a thrown object different from the one given to swift_willThrow). The listing has one `bl`, and lab shows both uses are the same result (r@0x1ec4). The tool binds correctly in the -O Base.check (`let r1 = [...]; swift_willThrow(r1); throw r1`), so the fault is the renderer inlining the call at the throw exit without counting it as a second use. Written up in <scratchpad>/prep/swiftsrc/verify/row-33.md

## Row 34: r15-01

One `outlined enum get tag` call is spelled twice inside one ternary return (-Onone)

Verdict: **confirmed-wrong**. Levels: -Onone (claimed level; reproduced). -O and -Osize checked for comparison: one spelling, not affected

Fixture: r15-value-witnesses/p2.swift `bigKind` (with Wide, Wide2, BigE), libP2.Onone.dylib. Fixture-sized. Uncommon shape: needs an enum whose tag read is outlined (payload schema over 15 elements), three or more switch arms, unoptimized build; the renderer behaviour (an unbound hidden-helper result read by two conditions) could recur with other hidden helpers

Render:

```
return (((outlined enum get tag of P2.BigE(local_a8) & 0xffffffff) == 0) ? 1 : (((outlined enum get tag of P2.BigE(local_a8) & 0xffffffff) == 1) ? 2 : 3))
```

What the listing shows:

```
1944: bl 0x199c ; → outlined enum get tag of P2.BigE args(local_a8)
1948: str w0, [sp, #0x1c]
194c: cbz w0, 0x1968
1954: ldr w8, [sp, #0x1c]
1958: subs w8, w8, #1
195c: b.eq 0x1974
The function has two `bl` in all (memcpy at 0x193c and this one); the second test reloads the saved result, there is no second call.
```

Analysis (`swiftdc lab`):

```
1944 bl 0x199c ; → outlined enum get tag of P2.BigE ; call x0=sp-0xa8 ; layout body-reads(1)
1998 ret ; exit x0=(((r@0x1944 & 0xffffffff) == 0) ? 1 : (((r@0x1944 & 0xffffffff) == 1) ? 2 : 3))
```

Note: Reproduced with the current binary in --structured and --pseudo. The analysis is right (both conditions name the single result r@0x1944); the renderer substitutes the call text at each use and emits no `let r0 =`. What is wrong is the call count: one `bl` reads as two calls. The returned value is correct, and the helper at 0x199c only loads from its argument, so a second call would be harmless. NOTATION.md line 49 gives `let r0 = callee(…)` as the form for a result read more than once ("so the call is not spelled at every use") and has no rule letting a call's text stand for a reused result, so the notation does not cover it. Project precedent classes this as soundness: fixed.md 2026-12-30 e3fd1ecd executor-call-printed-twice ("one `bl` read as two calls"). If the owner counts only value-changing errors as wrong, this is a diagnostics item instead. Record: <scratchpad>/prep/swiftsrc/verify/row-34.md

## Row 35: b21-4

`swift_willThrow()` prints an empty list when x21 is unknown

Verdict: **confirmed-silent-omission**. Levels: -Onone only. -O and -Osize print `swift_willThrow(self.last)`.

Fixture: b21-errors/p5.swift, Store.rethrowLast at -Onone. Rare: 1 site in the 17 b21 dylibs; needs an existing error value reloaded from a frame slot after intervening calls in a debug build.

Render:

```
swift_errorRetain(self.last)
swift_willThrow()
machine_return() /* unresolved Swift success/error exit */
```

What the listing shows:

```
libP5.Onone rethrowLast:
2124: ldr x0, [x8, #0x10]  ; self.last
2128: str x0, [sp, #0x18]
2138: ldr x21, [sp, #0x18]
213c: bl 0x2a70  ; → swift_willThrow
x21 holds the error (self.last) at the call; the list is closed and empty, with no `?` or `…`.
```

Analysis (`swiftdc lab`):

```
213c  bl 0x2a70  ; → swift_willThrow  ; layout will-throw(0)
```

Note: The tool's own convention prints the x21 error as swift_willThrow's argument (it does at -O and -Osize for this function). NOTATION.md gives an empty list no 'not proven' meaning (lines 16-17 reserve `?` and `…` for that), and the call is printed, so the hidden-bookkeeping rule (lines 59-60) does not apply. Decision 6 (STABLE-1.0.md line 100) counts it. Caveat: the operand travels in the error register, not an argument register. Details in <scratchpad>/prep/swiftsrc/verify/row-35.md

## Row 36: b23-1

A closure, defer body or local function inside a coroutine accessor renders `yield ?` at its ret and loses its return value (-Onone)

Verdict: **confirmed-wrong**. Levels: -Onone (at -O and -Osize the closure, defer and helper are inlined away)

Fixture: Reduction exists: b23-coroutines/p3.swift `helper #1 (Swift.Int) -> Swift.Int in P3.Message.total.read` (libP3.Onone.dylib), also p1.swift closure in `Counter.scaled.modify` and `$defer` in `Counter.value.modify` (libP1.Onone.dylib). Shape: any closure, defer or local function inside a _read/_modify accessor in a debug build; uncommon in app code, regular in library code.

Render:

```
closure #1 (Swift.Int) -> Swift.Int in P1.Counter.scaled.modify : Swift.Int {
    // reads at entry: x0, x1
    yield ?
}
helper #1 (Swift.Int) -> Swift.Int in P3.Message.total.read : Swift.Int {
    yield ?
}
$defer #1 () -> () in P1.Counter.value.modify : Swift.Int {
    let r0 = P1.blackHole(?)
    mem64[x9 + 0x18] = r0
    yield ?
}
```

What the listing shows:

```
closure (_$s2P17CounterC6scaledSivMS2iXEfU_): 117c mul x8, x8, x0 / 11bc adds x0, x8, x9 / 11c8 ret  -- a plain return of 3*arg0 + self.hits, no continuation in x0, no .resume funclet.
helper: 16ac bl 0x9d0 (P3.opaque) / 16b8 ret -- returns opaque's x0.
```

Analysis (`swiftdc lab`):

```
16b8  ret  ; exit x0=r@0x16ac   (helper: the analysis has the return value)
11c8  ret  ; exit (nothing known)   (closure)
```

Note: NOTATION.md lines 107-108 define `yield ?` as an accessor's first half handing its caller a value and suspending. These three are ordinary functions that return, so the line states a suspension the instructions contradict; in the helper it also replaces a return value lab shows as proven. The `?` claims no value: what is false is the statement kind. The partial apply forwarder for the closure prints `yield ?` after a tail call too. Files: <scratchpad>/prep/swiftsrc/verify/row-36.md

## Row 37: b23-2

Any function about a property or type named `read` or `modify` renders `yield ?` (all three levels)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduced)

Fixture: Reduction exists: b23-coroutines/p1.swift `variable initialization expression of P1.Counter.read` (libP1.{Onone,O,Osize}.dylib) and p3.swift `key path getter for P3.Message.read`. Shape: a property named `read` is ordinary (message and notification models), and its key path thunks and initializer expressions hit this; a type named `modify` is rare.

Render:

```
variable initialization expression of P1.Counter.read : Swift.Int {
    P1.blackHole(41)
    yield ?
}
type metadata accessor for P1.modify {
    yield ?
}
key path getter for P3.Message.read : Swift.Bool : P3.Message {
    mem8[&result] = w8
    yield ?
}
```

What the listing shows:

```
-Onone: bc8 mov x0, x8 / bcc bl 0x980 (P1.blackHole, args(41)) / bd4 ret -- returns the call's x0.
-O: ab0 mov w0, #0x29 / ab4 b 0x928 (P1.blackHole) -- a tail call, there is no ret at all (-Osize the same at a64/a68).
metadata accessor -O: 1974 adrp x0 / 1978 add x0, x0, #0x68 (type metadata for P1.modify) / 197c mov x1, #0 / 1980 ret.
```

Analysis (`swiftdc lab`):

```
bd4  ret  ; exit x0=r@0xbcc   (-Onone init expression)
1980  ret  ; exit x0=0x4068   (metadata accessor, -O)
10b8  ret  ; exit x0=r@0x10a4   (key path getter, -Osize)
```

Note: None of these is a coroutine: an initializer expression, key path getter and setter, a metadata accessor, an init and value witnesses. The render prints a suspension where the listing returns (or tail-calls), and lab shows the analysis had the exit value. Counted from the whole-image render: P1 has 9 such functions at -O and at -Osize (two init expressions, six value witnesses, the metadata accessor), 11 more at -Onone besides row 36's; P3 has the key path getter and setter at every level. The trigger is the printed name, not the code. Files: <scratchpad>/prep/swiftsrc/verify/row-37.md

## Row 38: b23-3

A call to a folded ramp prints a closed empty list though the ramp reads x20 (project fixture libCoroAccessors.opt)

Verdict: **confirmed-silent-omission**. Levels: -O (project fixture libCoroAccessors.opt.dylib, built with the experimental CoroutineAccessors feature)

Fixture: Already a project fixture: Fixtures/Sample/coroaccessors.swift, function `protocol witness for CoroAccessors.Slot.v.yielding_mutate ... in conformance CoroAccessors.Item`. Shape: needs CoroutineAccessors plus identical code folding at -O, so rare today; any call to an unnamed or folded callee that reads x20 takes the same body-reads path.

Render:

```
    _swift_coro_alloc_frame(…)
    mem64[x19 + 0x8] = x0
    sub_bbc()
    mem64[x19 + 0x10] = x0
    yield ?
```

What the listing shows:

```
caller: c30 stp x20, x19, [sp, #-0x20]! ... c5c bl 0xbbc (x20 never written before the call, so the witness's self is passed)
callee (objdump): bbc mov x1, x20 / bc0 adrp x0, 0 / bc4 add x0, x0, #0xa74 / bc8 ret
```

Analysis (`swiftdc lab`):

```
c5c  bl 0xbbc  ; → sub_bbc  ; call x0=r@0xc54 v0=r@0xc54  ; layout body-reads(0)
```

Note: The folded ramp (Item.v and Item.raw yielding_mutate at 0xbbc) reads x20 in its first instruction, and the call prints a closed empty list. NOTATION.md line 17 makes `…` the only mark that leaves a list open, so `sub_bbc()` says the callee takes nothing; STABLE-1.0.md decision 6 (line 294) counts that as a soundness defect. The sibling borrow witness prints `(self: ?)`. x0 (the frame) is live at the call but the callee overwrites it unread, so only x20 is a proven omission. The two fixes since the reviewers' binary did not change the line. It is an instance of the open class receiver-absent-without-marker (issues.md:840). Files: <scratchpad>/prep/swiftsrc/verify/row-38.md

## Row 39: r09-01

With reflection names off the empty string is rendered as a case and field name (`Nm.Color.`, `self.`), and `layout` shows a field with another field's type

Verdict: **confirmed-wrong**. Levels: -O (libNmNoNames.O.dylib, built -O -Xfrontend -disable-reflection-names); -Onone and -Osize not built, the mechanism is metadata reading and not lowering

Fixture: Yes: <scratchpad>/prep/swiftsrc/r09-reflection-captures/nm.swift, functions color, P.sum, and class LBase for layout. Only apps built with Reflection Metadata Level 'Without Names' are hit (a minority), but in such an app every named field access and enum tag is.

Render:

```
Nm.color: return ((arg0 > 3) ? Nm.Color. : Nm.Color.)
Nm.P.sum: return ((self. + Double((((self. & 0xffffffff) << 32) >>ˢ 32))) + Double((((self. & 0xffffffff) << 32) >>ˢ 32)))
layout: Nm.LBase  +0x10   1B  : Swift.Int   |  Nm.LMid  +0x20   1B  : Swift.Int64
```

What the listing shows:

```
color: 1050 cmp x0, #3; 1054 mov w8, #1; 1058 cinc w0, w8, gt; 105c ret (returns 2 or 1, the render gives both arms the same operand)
sum: 1084 scvtf d1, w0; 1088 fadd d0, d0, d1; 108c scvtf d1, w1; 1090 fadd d0, d0, d1 (w0 and w1 are different fields, rendered as one)
layout: the field at +0x10 is 1 byte (Int8; names-on control prints 'a: Swift.Int8'), printed with the next field's type Swift.Int
```

Analysis (`swiftdc lab`):

```
105c  ret  ; exit x0=((arg0 > 3) ? 2 : 1)   |   sum entry seeds: x0=self[0] x1=self[16] v0=float-result(self[8])
```

Note: Reproduced with the current binary in --structured, --pseudo, the listing annotations and layout. The analysis is right (lab shows tags 2 and 1 and offsets 8, 0, 16); the renderer maps each to a name that is the empty string because FieldRecord.FieldName is 0. NOTATION.md has no form for an empty name (line 67 says self.field is named from metadata), so nothing makes 'Nm.Color.' or 'self.' a non-claim. Also seen: isBlue 'return (arg0 == Nm.Color.)', mix '(self. << 48)', setAll 'self. = (arg0 & 0xffffffff)'. Names-on control libNm.O.dylib renders Nm.Color.blue : Nm.Color.green, self.b, self.a, self.c. Details: <scratchpad>/prep/swiftsrc/verify/row-39.md

## Row 40: r12-span-store-named-as-case

A single-register store over several enum fields is named as a case of the first field's enum (`self.{a, b} = Dir.e`, -O and -Osize)

Verdict: **confirmed-wrong**. Levels: -O and -Osize wrong; -Onone correct (self.a = P8.Dir.e / self.b = P8.Dir.n)

Fixture: Existing reduction: <scratchpad>/prep/swiftsrc/r12-enum-layout/p8.swift, function Two.setBoth (`a = .e; b = .n`, 3 instructions), dylibs libP8.O.dylib and libP8.Osize.dylib. No new compile needed. Shape is ordinary: setting adjacent one-byte enum stored properties of a struct in one method at -O, where the merged constant happens to equal a case tag of the first field.

Render:

```
P8.Two.setBoth() -> () {
    self.{a, b} = P8.Dir.e
}   (identical in --structured and --pseudo, at -O and -Osize)
```

What the listing shows:

```
-O: 1050: mov w8, #1 / 1054: strh w8, [x20] / 1058: ret. -Osize: eb4: mov w8, #1 / eb8: strh w8, [x20] / ebc: ret. The 16-bit store writes 0x0001: byte 0 (a) = 1 = Dir.e, byte 1 (b) = 0 = Dir.n. Source: `a = .e; b = .n`. The render gives b the value Dir.e; -Onone shows the truth with strb w8,[x20] and strb wzr,[x20,#1].
```

Analysis (`swiftdc lab`):

```
entry  swift-instance  self: Two  seeds: x20=self ; 1054  strh w8, [x20] ; 1058 ret ; exit (nothing known)
```

Note: Reproduced with the current binary; llvm-objdump agrees with the listing. NOTATION.md has no entry for `self.{a, b} = v` (that gap is row 264), so no documented reading makes it true, and the tool's other use of the form means one value for all listed fields (PRODUCTION-READINESS.md:23373). The tool's own intent is not to name span constants: Tests/SwiftDecompilerCoreTests/EnumStoreTests.swift:37 requires `self.{a, b, c, d} = 0` and no `Dir.north`, and the same image prints raw `self.{a, b, c, d} = 0` and `self.{a, o} = 1024`. Only a nonzero span constant equal to a case tag of the first field gets named. The same store through an inout pointer prints `mem16[arg0] = 1`, which is true. Cls.setTwo and Opt.clear were merged into a Tm function in this probe, so Two.setBoth is the one reproduction. Record: <scratchpad>/prep/swiftsrc/verify/row-40.md

## Row 41: r10-2

A struct method's first word is read as a class isa when a class shares the struct's simple name; a vtable method is named

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (reviewer named -Onone and -O; -Osize shows it too)

Fixture: <scratchpad>/prep/swiftsrc/r10-class-layout-vtables/p4.swift part 2: P4.Node.go (with NS.Node, Other) and P4.Item.peek (with Wide, NS2.Item), dylibs libP4.{Onone,O,Osize}.dylib. Fixture-sized. Needs a mutating struct method whose first field is a class reference or metatype plus a class with the struct's simple name in the image: uncommon in small modules, plausible in large apps (nested Item/Node/State); not measured on a real binary.

Render:

```
P4.Node.go() -> Swift.Int {
    self.p0 += 1
    return self.alpha(self: ?)            // -O, -Osize; -Onone: return self.alpha(self: self.kind)
}
P4.Item.peek() -> Swift.Int {
    self.p0 += 1
    return (P4.NS2.Item.__allocating_init() -> P4.NS2.Item + 1)   // all three levels
}
```

What the listing shows:

```
-O listing:
  123c:  ldp x8, x9, [x20]  ; self.{kind, p0}
  1248:  ldr x9, [x8, #0x58]
  124c:  mov x20, x8
  1250:  blr x9  ; → P4.NS.Node.alpha() -> Swift.Int  dispatch=self  self=?
x8 is the field kind (Other.Type). Fixups: Other metadata 0x8838, +0x58 = 0x8890 -> 0xBCC = static P4.Other.make (renders `return 77`); NS.Node.alpha is 0xBAC (renders `return 11`), reached only from NS.Node's metadata 0x8790+0x58.
  1308:  ldp x19, x8, [x20]  ; self.{box, p0}
  1328:  ldr x8, [x19, #0x50]
  132c:  add x0, x8, #1
x19 is the Wide object; `layout` gives P4.Wide +0x50 w8: Si. The value returned is box.w8 + 1, a stored Int, not a function address.
```

Analysis (`swiftdc lab`):

```
1250  blr x9   ; → P4.NS.Node.alpha() -> Swift.Int  ; call x20=self-isa-snapshot x8=self-isa-snapshot  ; layout swift-signature(0)
133c  ret      ; exit x0=(self-vtable-method(offset: 80) + 1)
(entry: swift-instance  self: Node / self: Item)
```

Note: Both lines are named, closed statements that the instructions contradict. go calls Other.make through Other's metadata; the render names NS.Node.alpha, a method of an unrelated class that shares only the struct's simple name, and spells it `self.alpha(...)`, which NOTATION.md line 47 defines as a dispatch through the function's own self. A struct has no vtable. peek prints a data field of Wide as the initializer of NS2.Item (slot 0x50 of NS2.Item's metadata, 0x8A18 -> 0x19B0) plus 1. The tool's own listing note at 123c/1308 already names the first word as the field kind/box, so two of its facts disagree and it picked the vtable one. Evidence is static (metadata fixups, layout); I did not execute these two methods, because a mutating method needs x20 set, but the slot contents leave no doubt. Not checked: whether a non-mutating struct method, or a struct with no same-named class, reaches the same path. Record: <scratchpad>/prep/swiftsrc/verify/row-41.md

## Row 42: r08-3

Stripped: an override accessor's metadata label parses as Type.property.accessor, so self becomes the enclosing type and its fields are named

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce, stripped with strip -x)

Fixture: r08-context-descriptors/probeE.swift, Shell / Shell.Inner, libPE.<level>.stripped.dylib, -f Inner.getter and -f Inner.setter. Uncommon shape: a class nested in a type that has stored fields, overriding a property, with no symbol; every such accessor is wrong when it occurs.

Render:

```
-O/-Osize: `PE.Shell.Inner.getter { return // x0 = (self.second + (self.first + (self.first << 1))) }`, `PE.Shell.Inner.setter { self.second = … }`. -Onone: `return // x0 = ((3 * self.first) + self.second)`
```

What the listing shows:

```
-O 0xa0c: `a30: ldr x8, [x20, #0x10]  ; self.first` / `a34: add x19, x8, x8, lsl #1` / `a4c: ldr x8, [x20, #0x18]  ; self.second`; setter `ac0: str x19, [x20, #0x18]  ; self.second = …`. x20 is an Inner (the heading says so). The tool's own `layout` of the same stripped image: `PE.Shell.Inner: +0x10 mine, +0x18 more`; `PE.Shell: +0x10 first, +0x18 second`. Source: `mine &* 3 &+ more`, `more = newValue &+ 5`. The unstripped build renders `self.more + (self.mine + (self.mine << 1))` and `self.more = …`.
```

Analysis (`swiftdc lab`):

```
PE.Shell.Inner.getter  @ 0xa0c   entry  swift-instance  self: Shell  seeds: x20=self   ...  exit x0=(self[24] + (self[16] + (self[16] << 1)))
```

Note: The instructions fit either class; what is wrong is the field names and the self type, and the image's own metadata contradicts them. The sibling `PE.Shell.Inner.method` renders `self.more` correctly, so only the accessor labels (`Type.getter`, `Type.setter`, `Type.modify`) pick the enclosing type. At -Onone the listing also prints `swift_beginAccess  args(&self.first, …)`. Details: <scratchpad>/prep/swiftsrc/verify/row-42.md

## Row 43: r08-4

Stripped: an override whose base method is in another image is seeded as an instance method (`__allocating_init` with instance self)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce, stripped); the new two-image probe at -Onone and -O

Fixture: r08-context-descriptors/probeG.swift, class Enc: JSONEncoder, libPG.<level>.stripped.dylib, -f Enc.override. Also the new <scratchpad>/prep/swiftsrc/verify/r08/VCli.swift (class VK over VBase.swift), which adds an `override class func`. One per class that overrides an init or class method of a Swift class from another image, in stripped binaries: common where apps subclass framework classes.

Render:

```
PG.Enc.override { swift_allocObject(self, (self[0x30] & 0xffffffff), (self[0x34] & 0xffff)) … }   (unstripped: `swift_allocObject(Self, …)`). New probe: `VCli.VK.override { swift_allocObject(self, 54, 7) … }` against unstripped `swift_allocObject(Self, 54, 7)`.
```

What the listing shows:

```
-O 0xe50: `e5c: mov x0, x20` / `e60: ldr w1, [x20, #0x30]` / `e64: ldrh w2, [x20, #0x34]` / `e68: bl swift_allocObject` / `e9c: mov x20, x0` / `ea0: bl Foundation.JSONEncoder.init`. x20 is passed as the metadata argument and its +0x30 (u32) and +0x34 (u16) are the InstanceSize and InstanceAlignMask header words: it is the metatype. No instance exists until the call returns.
```

Analysis (`swiftdc lab`):

```
PG.Enc.override  @ 0xe50   entry  swift-instance  self: Enc  seeds: x20=self   /   e68  bl 0x138c  ; → swift_allocObject  ; call x0=self x1=(self[48] & 0xffffffff) x2=(self[52] & 0xffff)
```

Note: Wrong but low harm. NOTATION.md line 67 defines `self` as the receiver and its stored properties, and the tool spells a metatype `Self`, as its own unstripped render of this code does. So `self` and `self[0x30]` claim an instance and a word of it. No field name is fabricated: in the new probe VK has an Int32 field at instance offset 0x30 and the render stays raw, because a layout under a superclass from another image is untrusted. The new probe also confirms what r08 only inferred: an `override class func` of a base in another image is seeded `swift-instance self: VK` too (its render, `return // x0 = 42`, shows no self). If NOTATION.md were changed to say `self` under a `Type.override` heading may be a metatype, this would drop to decline-only. Details: <scratchpad>/prep/swiftsrc/verify/row-43.md

## Row 44: r08-5 + b27-11

A generic metadata accessor's undef helper slots print as incoming formals the accessor does not have (`arg3, arg3`); the request prints `?`

Verdict: **confirmed-wrong**. Levels: -Onone: reproduced on both probes (PA.GenSub, MetaP.G1). -O and -Osize: not shown, prints `__swift_instantiateGenericMetadata(?, ?, ?, ?, type descriptor for GenSub)` and `return // x0 = ?`, which is decline-only.

Fixture: Yes: <scratchpad>/prep/swiftsrc/b27-casts-metadata-access/metap.swift, `public struct G1<A> { var a: A }` at -Onone, function `type metadata accessor for MetaP.G1` (also r08-context-descriptors/probeA.swift GenSub). One small function per generic type with one or two key arguments, debug builds only.

Render:

```
type metadata accessor for PA.GenSub {
    let r0 = __swift_instantiateGenericMetadata(?, arg1, arg3, arg3, type descriptor for GenSub)
    return // x0 = r0
}
```

What the listing shows:

```
2c14: mov x2, x3   (x3 is never written in the accessor; it is the undef helper slot, MetadataRequest.cpp:2721-2729)
2c20: bl ___swift_instantiateGenericMetadata
Caller MetaP.m1 sets only x0 and x1: 21d0: mov x8, x1 ... 21dc: mov x0, #0x0 / 21e0: bl _$s5MetaP2G1VMa
`cur dump`: class PA.GenSub<A>: one generic parameter, so the accessor takes (request, A) only (GenDecl.cpp:5112-5122).
NOTATION.md:66 defines `arg0, arg1, …` as "The function's parameters, in source order"; there is no fourth parameter.
```

Analysis (`swiftdc lab`):

```
entry  swift-function  seeds: x0=arg0 x1=arg1 x2=arg2 x3=arg3
2c20  bl 0x2c98  ; → __swift_instantiateGenericMetadata  ; call x0=arg0 x1=arg1 x2=arg3 x3=arg3 x4=0x2fd4  ; layout body-reads(5)
```

Note: The render names a parameter (`arg3`) the accessor does not have. The machine fact under it is right: both slots carry the entry value of x3, which is garbage. The accessor's own instructions do not contradict "x3 at entry"; the contradiction is with its arity, shown by the descriptor (one generic parameter), a caller that sets only x0 and x1, and IRGen. If the owner reads argN as "entry register xN" this drops to true-as-notation-defines, but NOTATION.md:66 does not say that. Low severity. Cause: the accessor is seeded as an ordinary swift-function with four argument registers, not bounded by the key-argument count. The `?` for the request (lab has x0=arg0) is a completeness gap only. Seen in passing, not checked: the helper `__swift_instantiateGenericMetadata` at -Onone renders only `mem64[local_28] = arg1` without the swift_getGenericMetadata call, and `MetaP.m1` renders `MetaP.sink()` with a closed empty list. Full record: <scratchpad>/prep/swiftsrc/verify/row-44.md

## Row 45: b27-1

A cast to another image's generic type prints the bare nominal (`as? Other.BoxC`)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (W.f4c and f8 at all three; f1, f2, W.f4 at -Onone and -O; User2.joinedS at -O and -Osize)

Fixture: Yes: b27-casts-metadata-access/user3.swift, `W.f4c` (class target) and `f1` (struct target), with other.swift as the second image; libUser3.{Onone,O,Osize}.dylib. Shape is uncommon in single-module apps and ordinary in apps split into frameworks: a cast to another module's generic type whose argument comes from the enclosing generic context.

Render:

```
User3.W.f4c(Swift.AnyObject) -> Swift.Optional<Other.BoxC<A>> {
  -Onone: let r0 = (arg0 as? Other.BoxC)
  -O:     (arg0 as? Other.BoxC)
  -Osize: (swift_unknownObjectRetain(…) as? Other.BoxC)
f1 -O: let r0 = ((local_50 as? Other.BoxS) != nil)
listing note: bl 0x159c ; → type metadata accessor for Other.BoxC  args(0)
```

What the listing shows:

```
libUser3.O.dylib W.f4c (objdump agrees):
108c: mov x1, x2
1094: mov x0, #0
1098: bl 0x159c  ; _$s5Other4BoxCCMa (type metadata accessor for Other.BoxC)
109c: mov x20, x0
10a8: mov x1, x20
10ac: bl 0x1668  ; swift_dynamicCastClass
-Onone: 16a8 str x2,[sp,#0x10]; 16c8 ldr x1,[sp,#0x10]; 16cc mov x0,#0; 16d0 bl accessor. -Osize: ee0 mov x1, x2; ee4 bl accessor.
The accessor gets a key argument in x1 (T's metadata): the target is BoxC<T>, as the printed signature itself says, not a non-generic `Other.BoxC`.
```

Analysis (`swiftdc lab`):

```
entry  swift-value-instance  self: W  seeds: x0=arg0 x1=self[0]
1098  bl 0x159c ; → type metadata accessor for Other.BoxC ; call x0=0 ; layout positional(1)
10ac  bl 0x1668 ; → swift_dynamicCastClass ; call x0=arg0 x1=r@0x1098 ; layout c-arity(2)
```

Note: Partly fixed in the current binary. The reviewer's headline probes (`direct`, `Holder.asBox` in libUser, `f6` in libUser3) now decline at all three levels: `swift_dynamicCastClass(arg0, type metadata accessor for Other.BoxC(0, …))`, with lab `x1=generic-metadata(parameter: B)`, layout metadata-accessor-request(1). It still prints the bare nominal where the entry does not seed the register the key comes from: a method of a generic struct (x2 unseeded) and functions lab enters with `seeds: none` (those taking `Any`). There the tracer has no x1, the site is laid out positional(1), the note is the closed list `args(0)` (also a decision-6 omission in the listing view), and the cast namer takes the request-only call as proof of a non-generic type. NOTATION.md has no entry for `as?`/`as!`, so nothing licenses a bare nominal standing for an unknown specialization; fixed.md:209 (90d98d45) already ruled the same render a soundness defect for SDK types. Record: <scratchpad>/prep/swiftsrc/verify/row-45.md

## Row 46: b27-2

A buffer-form accessor call is re-printed after its buffer's slot was reused (-O)

Verdict: **confirmed-wrong**. Levels: -O only (-Onone uses two slots and is true; -Osize is all OUTLINED_FUNCTION calls and claims nothing)

Fixture: Yes: b27-casts-metadata-access/user.swift `isG4` (`a is G4<T, Int, String, Bool>`), libUser.O.dylib; G4 is in-image so a one-file reduction works. Rare shape: needs an accessor with four or more key arguments (buffer form) whose buffer slot the optimizer reuses before the result is used.

Render:

```
mem64[local_50] = x2; mem64[local_50 + 0x8] = type metadata for Swift.Int
outlined init with copy of Any(?, local_50, …)
let r0 = swift_dynamicCast(buffer0, local_50, (type metadata for Any + 8), type metadata accessor for User.G4(0, local_50), 6)
```

What the listing shows:

```
1824: stp x2, x8, [x29, #-0x40]   ; keys T, Int
1838: stp x8, x9, [x29, #-0x30]   ; keys String, Bool
183c: sub x1, x29, #0x40
1840: mov x0, #0
1844: bl 0x1408   ; type metadata accessor for User.G4
1848: mov x19, x0
1874: sub x1, x29, #0x40
1878: mov x0, x21
187c: bl 0xabc    ; outlined init with copy of Any (writes its x1: ac8 mov x19,x1; ad4 str x2,[x19,#0x18]; ae0 mov x0,x19; ae4 blr x8)
1888: sub x1, x29, #0x40
1894: mov x3, x19
189c: bl swift_dynamicCast
The accessor ran at 0x1844, before 0x187c overwrote local_50 with the Any; the render spells the call after that write.
```

Analysis (`swiftdc lab`):

```
1844  bl 0x1408 ; → type metadata accessor for User.G4 ; call x0=0 x1=sp-0x50 sp+8=[0x8308] sp+16=[0x82f8] sp+24=[0x8300] ; layout metadata-accessor-keys(2)
187c  bl 0xabc ; → outlined init with copy of Any ; call x1=sp-0x50 ; layout body-reads(2)
189c  bl 0x39cc ; → swift_dynamicCast ; call x0=stack-buffer(site: 6256) x1=sp-0x50 x2=([0x8318] + 8) x3=r@0x1844 x4=6 ; layout c-arity(5)
```

Note: Reproduced with the current binary in --structured and --pseudo. The analysis is right (x3 = r@0x1844); the defect is rendering that result by respelling the call inside a statement printed after a write to the memory the call read. Read in printed order, the cast target is G4's accessor applied to the slot that now holds the Any being cast, and `local_50` is both the value cast and the key buffer. Caveat: each operand is exactly what the registers held at its own call (accessor x0=0, x1=&local_50; cast x1=&local_50, x3=accessor result), so the falsehood is evaluation order, not a wrong register. NOTATION.md does not cover it: line 59 only says accessors are hidden as bookkeeping, line 49 (`let r0 = callee(…)` ... "so the call is not spelled at every use") implies an inline call happens at its use, line 142 says the flat view is in address order. What would settle it the other way: an owner decision, written into NOTATION.md, that a nested call claims only its result whenever it ran; then this is misleading but true. Record: <scratchpad>/prep/swiftsrc/verify/row-46.md

## Row 47: b29-4

The isolated deallocating deinit is seeded x20 = self; the compiler passes self in x0. Reproduced symptom is a decline, the seed is the false fact

Verdict: **decline-only**. Levels: -O and -Onone both: render prints only ? where self belongs

Fixture: b29-actors-isolation/p2.swift `Dying` / `Owner` with libP2.O.dylib and libP2.Onone.dylib (fixture-sized). Shape: every type with `isolated deinit` (Swift 6.2), uncommon today.

Render:

```
-O: P2.sink(?, 2) ; swift_defaultActor_destroy(?) ; swift_defaultActor_deallocate(?) ; P2.sink(?, 1) ; swift_deallocClassInstance(?, 24, 7)
-Onone: swift_deallocClassInstance(P2.Owner.deinit(self: ?), 24, 7) ; swift_defaultActor_deallocate(P2.Dying.deinit(self: ?))
```

What the listing shows:

```
None in the render. The listing shows self in x0: -O Dying 1904: mov x19, x0 ; 1948: ldr x0, [x19, #0x70] ; bl sink ; 1954: mov x0, x19 ; bl swift_defaultActor_destroy. -Onone 26ac: mov x20, x0. Entry x20 is only saved as callee-saved or overwritten, never read. Only the lab seed is contradicted.
```

Analysis (`swiftdc lab`):

```
P2.Dying.__isolated_deallocating_deinit @ 0x18f4  entry swift-instance self: Dying seeds: x20=self (same for Owner, both levels)
```

Note: The false fact (x20=self seed) is real and shows in `lab`, but no render at either level states anything false: every self position is `?` (NOTATION.md line 18 for `self: ?`), constants match, and no closed list drops an argument. It is a completeness gap in the render, as the register row itself says. A stronger verdict would need a deallocating isolated deinit whose code reads entry x20 and renders it as self; swiftc has no reason to emit that and I did not build one. Record: <scratchpad>/prep/swiftsrc/verify/row-47.md

## Row 48: b20-10

A loadable struct's generic method is seeded x20 = self while self is in the argument registers. Seen in lab only, no wrong render

Verdict: **decline-only**. Levels: -Onone, -O, -Osize: the false seed shows in lab at all three; no render is wrong at any of them (structured and pseudo identical in all 12 function/level cases).

Fixture: b20-generic-arguments/pb.swift `S.gen<U: Q>` and `L<T: Q>.lq` (libGq), pe.swift `G.gen<U: Q>` (libZz, two-word self). Fixture-sized.

Render:

```
Gq.S.gen<A where A: Gq.Q>(A, Swift.Int) -> Swift.Int {
    /* unresolved call @ 0xd28 */ indirect_call(?, recovered_args: […])
    return ?
}
Callers: return Gq.S.gen<A where A: Gq.Q>(self: ?, ?, ?);  Zz.G.gen<A where A: Zz.Q>(self: ?, arg0, (arg2 + 97));  …lq(self: ?, …)
```

What the listing shows:

```
None in the render. The lab seed is contradicted: S.gen -Onone cdc stp x20, x19, [sp, #0x30]; ce8 mov x20, x0; cf4 str x2, [sp, #8]; d30 ldr x2, [sp, #8]; d38 adds x0, x8, x2 (self.v arrives in x2). G.gen: 1378 adds x8, x8, x2; 137c subs x0, x8, x3 (self in x2, x3). lq: 187c adds x8, x2, x8 (self.n in x2).
```

Analysis (`swiftdc lab`):

```
Gq.S.gen: entry  swift-instance  self: S  seeds: x0=arg0 x1=arg1 x20=self
Zz.G.gen: entry  swift-instance  self: G  seeds: x0=arg0 x1=arg1 x20=self
Gq.L.lq: entry  swift-instance  self: L  seeds: x20=self
(control, non-generic method: Gq.L.size  entry  swift-value-instance  self: L  seeds: x0=arg0 x1=self[0])
```

Note: The reviewer's own statement holds exactly: the entry convention is wrong (self is in x2/x3 after the formals, x20 is the caller's saved register), but the body only saves x20 and then overwrites it, so the false seed reaches no statement. The real self words are unseeded and the result declines to `return ?`; everything printed is `?`, `…` or a recovered_args list (NOTATION.md line 56). A latent soundness hazard, a completeness gap today. It would become a wrong render only in a body that reads x20 before writing it; compiler output for these shapes does not, and I built no probe that does. Shape: a generic method on a small non-generic struct, or a constrained-extension method of a struct whose layout does not depend on T; common. File: <scratchpad>/prep/swiftsrc/verify/row-48.md

## Row 49: s07o-1

A direct branch to another class's IMP (merged @objc thunk) is printed as a message send (-O)

Verdict: **confirmed-wrong**. Levels: -O only. -Onone has no merged thunk and renders `let r0 = P2.Alpha.alphaOnly(self: ?, arg0, arg1)`. No -Osize build of the probe exists; not checked there.

Fixture: s07-objc-interop-symbols/p2.swift `Alpha.alphaOnly` + `Beta.betaSum` (libP2.O.dylib). Needs two @objc methods with identical thunk bodies in one module; moderately common at -O in UIKit/AppKit code.

Render:

```
-[_TtC2P25Alpha alphaOnly::] {
    // - (long long)alphaOnly:(long long)arg0 :(long long)arg1;
    return [? betaSum:arg0 :arg1]
}
```

What the listing shows:

```
2124: b 0x1040 ; → -[_TtC2P24Beta betaSum::] (objdump: 2124: c7 fb ff 17 b _$s2P24BetaC7betaSumyS2i_SitFTo)
1040: add x0, x3, x2; 1044: ret
No objc_msgSend and no selector load: x1 still holds the incoming _cmd (alphaOnly::).
```

Analysis (`swiftdc lab`):

```
entry objc seeds: x0=self x2=arg0 x3=arg1
2124 b 0x1040 ; → -[_TtC2P24Beta betaSum::] ; layout body-reads(4)
```

Note: Reproduced with the current binary. NOTATION.md:53 defines `[receiver selector:arg]` as "An Objective-C send". The instruction is a direct tail branch to Beta's IMP. Read as a send, the line says `betaSum::` is dispatched on a receiver; the only object here is self, an Alpha, which does not respond to that selector (`cur objc` lists kind, alphaOnly::, init), so a real send would fail. The render also drops the proven class `_TtC2P24Beta`, which the plain listing keeps. The rewrite is deliberate (Sources/SwiftDecompilerCore/Pseudo.swift:728 directMethodSelector) but NOTATION.md has no line for it; if the owner documents the bracket form as also covering a direct IMP call this drops to true-as-notation-defines, with the lost class a completeness gap. The `?` receiver (x0 is self untouched) is a decline, nothing false. The Swift-level twin `return P2.Beta.betaSum(self: ?, arg0, arg1)` for `211c: b 0x1038` is true. Written up in <scratchpad>/prep/swiftsrc/verify/row-49.md

## Row 50: r13-01

An HFA parameter with an untrusted tail (Double, Double, CGFloat) is given two float registers; every later float shifts

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce with the current binary)

Fixture: r13-aggregate-layout/pb.swift: struct FT { x: Double, y: Double, z: CGFloat } and Vec.f(_ v: FT, _ z: Double) { v.z + z * x }; dylibs libPB.{Onone,O,Osize}.dylib. Fixture-sized (three lines). Shape is uncommon: a value-type method taking a Double struct that ends in a CGFloat or other foreign float field, followed by more float arguments or a float self.

Render:

```
PB.Vec.f(PB.FT, Swift.Double) -> Swift.Double {
    return (arg1 + (self.x * self.y))
}
```

What the listing shows:

```
-O 0x18c4: fmul d0, d3, d4 ; fadd d0, d2, d0 ; ret
-Onone 0x24bc spills six float registers: str d0,[sp,#0x18]; str d1,[sp,#0x20]; str d2,[sp,#0x28] (v.x v.y v.z); str d3,[sp,#0x10] (z); str d4,[sp]; str d5,[sp,#8] (self.x self.y)
caller callF -O 0x18d0: mov v2.16b, v4.16b (d2 = t.z); fmov d3, #2.5 (z); mov v4.16b, v0.16b (d4 = v.x); b Vec.f
So d2 = arg0.z, d3 = arg1, d4 = self.x: true value is v.z + z * self.x.
```

Analysis (`swiftdc lab`):

```
entry swift-value-instance self: Vec seeds: v0=float-result(argument-field(argument: 0, offset: 0)) v1=float-result(argument-field(argument: 0, offset: 8)) v2=float-result(arg1) v3=float-result(self[0]) v4=float-result(self[8]); exit v0=(arg1 + (self[0] * self[8]))
```

Note: All three operands are misattributed: printed arg1 is arg0.z, printed self.x is arg1, printed self.y is self.x. FT is given two float registers instead of three, so every later float register is shifted by one. NOTATION.md lines 66-67 define argN and self.field as the real parameter and stored property; no notation softens it. Details in <scratchpad>/prep/swiftsrc/verify/row-50.md

## Row 51: r13-03

A generic struct's type metadata register is seeded as its first field (`arg0 + self.a`)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduce with the current binary)

Fixture: r13-aggregate-layout/pd.swift: struct GG<T> { a: Int; t: T } with isType(_ o: Any.Type) { o == GG<T>.self } and addr(_ k: Int); dylibs libPD.{Onone,O,Osize}.dylib. Fixture-sized (GG.isType, two lines). Generic structs with a leading word field are common, but the wrong name shows only when the metadata register reaches an expression (metatype compare, metadata forwarded), which is uncommon.

Render:

```
PD.GG.isType(Any.Type) -> Swift.Bool {
    return (arg0 == self.a)
}
PD.GG.addr(Swift.Int) -> Swift.Int {
    return (arg0 + self.a)
}   (-Onone prints (self.a + arg0))
```

What the listing shows:

```
-O isType 0xe8c: cmp x0, x1 ; cset w0, eq ; ret
-O addr 0xea0: add x0, x0, x1 ; ret
-Onone isType 0x12b8: str x0,[sp,#0x18]; str x20,[sp,#0x10] (self by address in x20); ldr x8,[x1,#0x10] (generic argument T read out of the metadata in x1); subs x8, x0, x1; cset w0, eq
x1 is dereferenced at +0x10 as GG<T>'s type metadata; the source never reads self.a.
```

Analysis (`swiftdc lab`):

```
entry swift-value-instance self: GG seeds: x0=arg0 x1=self[0]; exit x0=(arg0 == self[0]) / x0=(arg0 + self[0])
```

Note: The register after the formals holds GG<T>'s type metadata and self travels by address in x20, but the tool names x1 as the stored property self.a. True results: o == GG<T>.self, and metadata address + k. No notation reading makes self.a true (NOTATION.md line 67). Not checked: whether a call that forwards x1 prints self.a in an argument list. Details in <scratchpad>/prep/swiftsrc/verify/row-51.md

## Row 52: r14-4 + b20-07

A protocol printed under `Swift.` is assumed not class-bound; an Actor-bound extension reads self as Self metadata

Verdict: **confirmed-wrong**. Levels: -Onone confirmed in both probes (Gs HA.same, P6 Box.viaActor). -O and -Osize print nothing false: HA.same is folded and renders as sub_1460 with raw args (true), Box.viaActor calls the dead-arg specialization at -O and at -Osize prints sinkObj(arg0), which is what x0 holds; returns are `return ?` at every level.

Fixture: <scratchpad>/prep/swiftsrc/b20-generic-arguments/libGs.Onone.dylib (pd.swift, `extension HA where T: Actor { func same(_ o: AnyObject, _ k: Int) -> Bool }`); second: <scratchpad>/prep/swiftsrc/r14-existentials/libP6.Onone.dylib (p6.swift, Box.viaActor). Both are fixture-sized reductions already.

Render:

```
--structured and --pseudo, -Onone: `let r0 = Swift.=== infix(type metadata for Self, arg0)` in (extension in Gs):Gs.HA<A where A: Swift.Actor>.same. Second probe, -Onone: `P6.sinkObj()` (closed empty list on a named one-argument call), listing note `bl 0xa8c ; → P6.sinkObj(Swift.AnyObject) -> ()  args(type metadata for Self)`.
```

What the listing shows:

```
Gs same, -Onone: `1ae0: mov x0, x2` / `1ae4: str x0, [sp, #0x28]` / `1afc: stur x4, [x29, #-8]` / `1b10: bl swift_unknownObjectRetain` (x0 = entry x2) / `1b1c: ldr x0, [sp, #0x28]` / `1b20: ldr x1, [sp, #0x20]` / `1b24: bl Swift.=== infix`. Entry x2 is self.t (an object, retained and released), the metadata is x4. The -O body of the same symbol is `cmp x2, x0; ccmp x1, x3, #0, eq; cset w0, eq` = (t === o) && (k == n). Caller callHA 0x1e84-0x1ea0 loads x1..x4, puts the Act: Swift.Actor witness table in x5 and a in x0. P6 viaActor, -Onone: `1350: mov x0, x1` / `1354: str x0, [sp, #8]` / `137c: bl swift_unknownObjectRetain` / `1380: ldr x0, [sp, #8]` / `1384: bl P6.sinkObj`; `1368: stur x3, [x29, #-8]` is the metadata, `1398: adds x0, x2, x0` is n + k, so x1 is self.t and it is passed to sinkObj.
```

Analysis (`swiftdc lab`):

```
Gs same: `entry  swift-instance  self: HA  seeds: x0=arg0 x1=arg1 x2=generic-metadata(parameter: Self) x3=generic-witness-table(requirement: 0) x20=self`; `1b24  bl 0x3454 ; → Swift.=== infix(...)  ; call x0=generic-metadata(parameter: Self) x1=arg0  ; layout swift-signature(2)`. P6 viaActor: `seeds: x0=arg0 x1=generic-metadata(parameter: Self) x2=generic-witness-table(requirement: 0) x20=self`; `1384  bl 0xa8c ; → P6.sinkObj(...)  ; call x0=generic-metadata(parameter: Self)  ; layout swift-signature(1)`.
```

Note: The claim holds on the current binary. T: Actor is class-bound, so the struct is loadable and self arrives split in registers after the formals (self.t, self.n, then T metadata, then the table), but the entry is seeded as if self were by address in x20 with metadata right after the formals. In HA.same the first operand of `===` is self.t and the render names it `type metadata for Self`, a stated value that NOTATION.md does not define as non-claiming. In Box.viaActor the wrong metadata value is then stripped as plumbing, leaving `P6.sinkObj()` with no `…`, which is also a silent omission under decision 6. The wrong seed only reaches a printed line when the value lands in a call operand; every return in these probes declines to `?`. Control: the same Box with T: CustomStringConvertible gets the same seeds, correctly. Shape is rare in ordinary Swift: a method of an extension of a generic struct constrained to Actor or an Executor protocol that passes the stored T to a call, visible at -Onone. Not checked: Executor-family constraints, and a generic function (not extension) with T: Actor. Write-up: <scratchpad>/prep/swiftsrc/verify/row-52.md

## Row 53: b21-3

A reabstraction thunk of a throwing function type (`@error` in its name) is treated as non-throwing; the direct-call half is code-read only

Verdict: **decline-only**. Levels: -Onone (separate thunk and forwarder), -O and -Osize (thunk merged into the forwarder). Symptom reproduces at all three.

Fixture: b21-errors/p4.swift, useGmap or boxIt (the thunk `_$sS2is5Error_pIgydzo_S2isAA_pIegnrzo_TR` and its forwarder). The thunks are very common (any throwing closure passed to a generic or boxed in Any); no site with a false value is known.

Render:

```
/* unresolved call @ 0x10fc */ indirect_call(?, recovered_args: […])
if (x21 != 0) {
    return ?
} else {
    mem64[&result] = x8
    return ?
}
(-O: `if (x21 == 0) { mem64[&result] = x0 }` then `return ?`)
```

What the listing shows:

```
None for a value, operand or condition. Listing agrees with each printed piece: 10fc: blr x1; 1110: cbnz x21, 0x1138; 1120: ldr x8, [sp, #0x10]; 1124: str x8, [x9] (x9 = saved x8 result pointer); 1138: ldr x21, [sp, #0x18]; 1148: ret ; return ?. The only mismatch is the exit label: the x21 != 0 path is the thrown exit and prints `return ?` instead of `throw ?`.
```

Analysis (`swiftdc lab`):

```
entry  none  seeds: none ... 1134  ret  ; exit x0=r@0x10fc v0=r@0x10fc x21=0 ... 1148  ret  ; exit x0=r@0x10fc v0=r@0x10fc
```

Note: The thunk is not recognised as throwing, but what prints is a raw x21 test, a raw store and `?`. `return ?` (NOTATION.md line 32: 'a value its signature declares') under-reports the exit on the thrown path and for an @out result; a ruling that a thrown exit printed as `return ?` is a false exit would raise this to confirmed-wrong. The direct-call half (hasNonThrowingLanguageContract, ValueTracking.swift:2498-2504, taking a direct call to a thunk as preserving x21) is not shown: the only direct calls to a TR symbol in the 17 b21 dylibs are six -Onone forwarders (`bl thunk; epilogue; ret`) with no x21 read after the call. A body with `bl <thunk>` followed by `cbz x21` would settle it; I found no source shape that yields one and compiled no probe. Details in <scratchpad>/prep/swiftsrc/verify/row-53.md

## Row 54: s01-2

A getter that throws a typed error renders its throw as `return <case value>` (accessor names carry no effects)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three re-rendered with bin/cur; the claim named -Onone and -O)

Fixture: Yes. s01-mangling-grammar/p4.swift, `Box.typed` getter (`get throws(E)`) with `useTyped`. Rare: throwing getters are uncommon and typed-throws ones need Swift 6; the untyped twin declines with `return ?` at -Onone and -O.

Render:

```
P4.Box.typed.getter : Swift.Int {
    if (self.n < 0) {
        mem8[local_11] = 1
        if (Swift._stdlib_isOSVersionAtLeastOrVariantVersionAtLeast(15, 0, 0, 18, 0, 0)) {
            swift_willThrowTypedImpl(local_11, type metadata for P4.E, ...)
        }
        return 1
    } else {
        return (self.n + (self.n << 3))
    }
}
(-Onone: `swift_willThrowTyped(local_19, ..., …)` then `return 1`)
```

What the listing shows:

```
-O getter:
  af4: bl swift_willThrowTypedImpl
  af8: mov w0, #1     ; typed error value E.worse
  afc: mov w21, #1    ; Swift error register set: this exit throws
  b08: ret            ; return 1
caller useTyped:
  c40: mov x21, #0
  c44: bl _$s2P43BoxV5typedSivg
  c48: cmp x21, #0
  c50: csinc x0, x8(-2), x0, ne   ; x21 != 0 takes the catch, -2
-Onone: cf8 mov x21, x8 (=1); cfc mov x0, x21; d08 ret. -Osize: a80 mov w0,#1; a84 mov w21,#1; a90 ret.
```

Analysis (`swiftdc lab`):

```
b08  ret  ; exit x0=1 x21=1   (-Onone d08: exit x0=1 v0=r@0xcf0 x21=1)
```

Note: NOTATION.md line 30: `return <value>` means the function returns this value, proven. Line 36 gives `throw <value>` / `throw ?` for a path that throws. The exit sets x21 nonzero and the caller branches to its catch on x21, so the path throws E.worse and no Int is returned; `return 1` is false. The tracer had x21=1 at the exit (lab) and the render dropped it. The 'Not written down yet' item about typed-throws exits (line 150) does not define `return <value>` as possibly a throw. Mechanism matches the reviewer: the accessor's mangled name (`...Sivg`) carries no effects. Not judged here: at -Osize the untyped `Box.checked.getter` prints `return ((self.n < 0) ? r0 : ...)` with r0 from an outlined call on its throw path, which looks like the same defect class and deserves its own check. No compile. Record: <scratchpad>/prep/swiftsrc/verify/row-54.md

## Row 55: s05-1

A folded resume funclet is titled after one parent when its other owner (dispatch thunk, forwarder) is outside the hint sections

Verdict: **confirmed-wrong**. Levels: -O with library evolution (libP2.evo.O), stripped; unstripped shows a self-contradicting header instead

Fixture: <scratchpad>/prep/swiftsrc/s05-local-private-names/p2.swift, Service.fetch + callFetch, dylib libP2.evo.O.stripped.dylib, function 0x1ae4. Already fixture-sized.

Render:

```
resume #1 of P2.callFetch(P2.Service) async -> Swift.Int {
    // resume #1 of the async function @0x1a74: entered when the await in 0x1a74 returns
    return ?
}
(listing header: // sub_1ae4  @ 0x1ae4  [titled from its async parent; boundary from LC_FUNCTION_STARTS])
```

What the listing shows:

```
dispatch thunk of P2.Service.fetch @0x1c34 stores the same resume address:
  1c80: adrp x8, 0x1000
  1c84: add x8, x8, #0xae4
  1c88: stp x22, x8, [x0]
  1ca4: br x1
callFetch @0x1a74 does too (1abc adrp, 1ac0 add #0xae4, 1ac4 stp x22, x8, [x0]).
Unstripped nm: 1ae4 t _$s2P27ServiceC5fetchyS2iYaFTjTQ0_ and 1ae4 t _$s2P29callFetchySiAA7ServiceCYaFTQ0_
```

Analysis (`swiftdc lab`):

```
resume #1 of P2.callFetch(P2.Service) async -> Swift.Int  @ 0x1ae4 / entry  async-funclet(none)  seeds: x22=async-callee-context
```

Note: Reproduced with the current binary. The funclet at 0x1ae4 has two owners, callFetch and the dispatch thunk of Service.fetch, and the stripped render titles it after callFetch alone and says it is entered from the await in 0x1a74. A run arriving from the thunk's await at 0x1ca4 contradicts both lines. The body (`return ?`) is true of both owners. NOTATION.md line 95 defines the form for a shared funclet (`shared by N async functions ...; it has no single parent`); it is not used because the thunk is not recognised as async and renders as synchronous code. Unstripped, the title declines (`2 symbols folded onto 0x1ae4 ...; none can be attributed`) and the next comment line still attributes it to 0x1a74 alone. Caveat: the statement is true for one of two owners, so it is wrong only as a single-parent attribution; if `resume #1 of X` is read as `X is an owner` this weakens to a completeness gap. Frequency: any resilient framework with an open or public async class method plus a small async caller of the same shape; merged trivial resume funclets are common at -O. Details: <scratchpad>/prep/swiftsrc/verify/row-55.md

## Row 56: s05-3

An LLVM-renamed funclet (`.40TQ0_`) is seeded as a forwarder entry (x20 = self). Reviewer: no wrong statement produced in the probe

Verdict: **decline-only**. Levels: -Onone only (libP1.Onone 0x56dc, libP2.Onone 0x33fc). At -O the renamed funclet is folded (libP2.O 0x1cfc, libP2.evo.O 0x1ddc) and lab shows async-funclet(none) with x22=async-callee-context

Fixture: <scratchpad>/prep/swiftsrc/s05-local-private-names/p1.swift, asyncLocals (Task and addTask closures), libP1.Onone.dylib, function 0x56dc shows the lab seed. No fixture shows a wrong render.

Render:

```
partial apply forwarder for reabstraction thunk helper <A, B where A: Swift.Sendable, B == Swift.Never> from ... to ... with unmangled suffix ".40TQ0_" {
    mem64[x9 + 0x10] = x8
    // set before the jump: x8, x22
    /* unresolved indirect branch @ 0x572c */ indirect_jump(?)
}
```

What the listing shows:

```
None in the render. The listing matches it: 570c: str x8, [x9, #0x10]; 572c: br x0. The body never reads x20, so the false seed reaches no statement. That 0x56dc is a resume funclet: the forwarder at 0x5628 stores it (56b8: adrp x10, 0x5000; 56bc: add x10, x10, #0x6dc), symbol _$s...lTRTA.40TQ0_.
```

Analysis (`swiftdc lab`):

```
entry  swift-instance  seeds: x20=self   (sibling funclet 0x5444 with an ordinary TATQ0_ name: entry  none  seeds: none)
```

Note: The lab claim reproduces with the current binary: a resume funclet whose symbol LLVM renamed is seeded x20=self as if it were the forwarder's entry. Nothing printed is false: raw-register store, declined jump, and a title that is the demangler's text with the suffix spelled out (NOTATION.md line 111 documents `with unmangled suffix` for .resume.0). The visible loss is completeness: no `// resume #K` header, the forwarder lists no resume funclet, and the context store prints raw. A stronger verdict needs a renamed TA.NNTQ0_ funclet whose body reads x20 and renders `self` or a capture; forwarder resume funclets only free the frame and return, none of the four s05 images has one, and I compiled no probe because I know no source shape that produces it. Frequency: renamed duplicate forwarders appear in any -Onone module with two Task or addTask closures; the wrong-render case is hypothetical. Details: <scratchpad>/prep/swiftsrc/verify/row-56.md

## Row 57: b29-2

An awaited async subscript getter from another image prints the isolation word as its index

Verdict: **confirmed-wrong**. Levels: -O (caller libPB.O.dylib; the only level the claim names). Free @concurrent caller is wrong; actor caller Reader.read declines with (self: ?, ?). -Onone not built.

Fixture: b29-actors-isolation/p4a.swift `Table.subscript` (libPA.dylib, NonisolatedNonsendingByDefault) plus p4b.swift `readFree` (libPB.O.dylib); two small images. Shape is rare: a nonsending async subscript or property getter in another image, awaited from a non-actor caller.

Render:

```
let awaited2 = await PA.Table.subscript.getter(self: ?, 0)
```

What the listing shows:

```
e78: ldr x20, [x22, #0x10]   ; receiver t
e80: mov x0, #0              ; isolation actor word (nil)
e84: mov x1, #0              ; isolation witness word
e88: mov w2, #5              ; the index
e98: b 0xf64 ; symbol stub for _$s2PA5TableCyS2icig
Callee in libPA reads the index from x2: bd8: mov x0, x2 ; c00: bl noteA. Source: await t[5].
```

Analysis (`swiftdc lab`):

```
e98 b 0xf64 ; → PA.Table.subscript.getter : (Swift.Int) -> Swift.Int ; layout swift-signature(1)
```

Note: Not refuted. The named call's closed list states the index is 0; the instructions pass 5 in x2 and x0 = 0 is the nil isolation word. The async method in the same image (`PA.Table.at(self: ?, ?)`) and the actor caller both decline, so the wrong value appears only when the isolation word is a provable constant. objdump and the bind table confirm the callee and its async function pointer. Seen in passing: readFree's resume #2 renders as a call to callFree's resume funclet (shared tail). Record: <scratchpad>/prep/swiftsrc/verify/row-57.md

## Row 58: s02-name-04

A non-ASCII argument label is replaced by `_`; initializers differing only by label render as one function

Verdict: **confirmed-wrong**. Levels: -Onone and -O on p7 (no -Osize build of p7 exists); -Onone and -Osize on p4. p4 at -O prints the specialization of init(größe:k:) as sub_13a8, which claims nothing.

Fixture: <scratchpad>/prep/swiftsrc/s02-demangled-name-parsing/p7.swift, U7 with mkU7 (-Onone shows it in two lines); p4.swift U with mkU for the two-label form. Fixture-sized. Rare in English-language code, ordinary where identifiers are German, Japanese or Chinese.

Render:

```
p7 -Onone: `let r0 = P7.U7.init(arg0)` and `return (r0.s + P7.U7.init(arg1).s)`. p7 -O: `let r0 = function signature specialization <Arg[1] = Dead> of P7.U7.init(arg0)` and `… of P7.U7.init(arg1) + r0`. p4 -Onone and -Osize: `P4.U.init(_:k:)(arg0, arg1)`.
```

What the listing shows:

```
p7 -Onone: `1654: bl 0x15f4 ; → P7.U7.init(größe: Swift.Int) -> P7.U7` (body `adds x0, x0, #1`) and `1664: bl 0x1614 ; → P7.U7.init(Swift.Int) -> P7.U7` (body `subs x0, x0, #1`): two different functions under one printed name, and the bare name is the tool's spelling for the all-unlabelled one at 0x1614. p7 -O: `1070: bl 0x1e00` (größe specialization, `add x0, x0, #1`) and `107c: bl 0x1e08` (`sub x0, x0, #1`). p4 -Onone: `15f0: bl 0x157c ; → P4.U.init(größe: Swift.Int, k: Swift.Int) -> P4.U`; the image has no init(_:k:).
```

Analysis (`swiftdc lab`):

```
p7 -Onone: `1654 bl 0x15f4 ; → P7.U7.init(größe: Swift.Int) -> P7.U7 ; call x0=arg0 x1=arg1 sp+0=arg1 ; layout swift-signature(1)` and `1664 bl 0x1614 ; → P7.U7.init(Swift.Int) -> P7.U7 ; call x0=arg1 … ; layout swift-signature(1)`.
```

Note: The wrong thing is the callee name; arguments and values are right. No NOTATION.md entry lets a label print as `_` or be dropped. The doc comment on argumentLabelSuffix in Sources/SwiftDecompilerCore/Pseudo.swift states the rule this breaks (two functions differing only in labels are different functions; a bare name means every parameter is unlabelled), and its scan accepts ASCII letters, digits and `_` only. Written up in <scratchpad>/prep/swiftsrc/verify/row-58.md, raw output in <scratchpad>/prep/swiftsrc/verify/s02/row58.out.

## Row 59: s01-4 + s02-name-05

A call to a raw-identifier function goes positional or misparses: a stale register shown, or the Double dropped. The two reviewers give different mechanisms (see Contradictions)

Verdict: **confirmed-wrong**. Levels: -Onone only (both shapes). At -O and -Osize the f callee is a nameless local rendered by body-reads (`sub_d6c(arg2, arg1)`, `sub_b78(arg0)`), which is true; the g and h calls stay positional(1) and are right.

Fixture: Yes. s02-demangled-name-parsing/p2.swift `callRaw` at -Onone (extra stale argument); s01-mangling-grammar/p5.swift `useRaw` at -Onone (Double dropped). Rare in ordinary Swift: raw identifiers (SE-0451) are mostly Swift Testing names with no arguments, and it needs a debug build.

Render:

```
P2 -Onone callRaw: `let r0 = P2.`f (x) -> y`(arg2, arg1, arg2)`
P5 -Onone useRaw: `let r0 = P5.`ratio -> scaled (by five)`(arg0)` (control on the next line: `P5.plainRatio(1.5, arg0)`)
```

What the listing shows:

```
P2: `ff8: mov x0, x2` then `1014: bl 0xf8c ; → P2.`f (x) -> y`(Swift.Int, Swift.Int) -> Swift.Int`. The callee takes two Ints (x0, x1); x2 is the caller's own third parameter, never written for the call, and is printed as a third argument.
P5: `a30: fmov d0, #1.50000000` then `a38: bl 0x9d0 ; → P5.`ratio -> scaled (by five)`(Swift.Double, Swift.Int) -> Swift.Int`; callee reads it (`9dc: str d0, [sp, #0x8]`). The closed list has no 1.5 and no `…`.
```

Analysis (`swiftdc lab`):

```
P2: `1014  bl 0xf8c  ; call x0=arg2 x1=arg1 x2=arg2 x8=arg0  ; layout positional(3)`
P5: `a38  bl 0x9d0  ; call x0=arg0 v0=0x3ff8000000000000 sp+0=0x3ff8000000000000 sp+8=arg0  ; layout positional(1)` against the control `a4c  bl 0x9f4 ... ; layout swift-signature(2)`
```

Note: Both reviewers' renders reproduce with the current binary; they are two shapes of one cause (the call to a raw-identifier name falls to positional layout, which counts live general registers and ignores v0). The P2 shape is a stated argument the callee does not take (wrong); the P5 shape is a silent omission under decision 6. NOTATION.md line 46 (`callee(a, b)`: these arguments as far as the signature or body proves) and line 17 (only `…` opens a list) give no cover. On the contradiction between reviewers: the rendered name carries U+00A0 (bytes c2 a0) in place of spaces in both probes, so the ASCII ` -> ` that s01-4 says the text scan finds is not in the name; s02-name-05's account of the bytes is right. I did not read the layout code, so which test rejects the name is not shown. P5 has no -Osize build; not compiled, since -O already shows the shape gone. Record: <scratchpad>/prep/swiftsrc/verify/row-59.md

## Row 60: r17-02

A closure in a global's initializer is named with the variable's type cut at its arrow

Verdict: **confirmed-wrong**. Levels: -Onone only (-O and -Osize inline the closure and print `return (arg0 + 1)`, which is true)

Fixture: Exists: r17-globals-lazy-init/p3.swift `callFn` with `fnGlobal` (libP3.Onone.dylib). Rare shape: a function-typed global initialized with a closure and called directly in a debug build; the cut would hit any call-site name whose trailing `: Type` contains an arrow.

Render:

```
`return closure #1 in variable initialization expression of P3.fnGlobal : (Swift.Int)(arg0)`
```

What the listing shows:

```
`1ac8: bl 0x127c ; → closure #1 (Swift.Int) -> Swift.Int in variable initialization expression of P3.fnGlobal : (Swift.Int) -> Swift.Int  args(arg0)`; objdump `1ac8: bl _$s2P38fnGlobalyS2icvpfiS2icfU_`, which swift-demangle gives the same full name. The variable's type is `(Swift.Int) -> Swift.Int`, not `(Swift.Int)`.
```

Analysis (`swiftdc lab`):

```
1ac8  bl 0x127c ; → closure #1 (Swift.Int) -> Swift.Int in variable initialization expression of P3.fnGlobal : (Swift.Int) -> Swift.Int ; call x0=arg0 ; layout body-reads(1)
```

Note: Low severity. The callee, its argument and the returned result are all correct; what is false is the type the name states for `fnGlobal`, cut at its arrow as if the arrow were the callee's own result. The printed name also matches no function header in the image (the header keeps the full type). No NOTATION.md row allows a truncated type in a call-site name. Details: <scratchpad>/prep/swiftsrc/verify/row-60.md

## Row 61: r13-02

A prefix field of self is given a register it shares with untrusted bytes (`self.lo` for bits of a ClosedRange<Int8>)

Verdict: **confirmed-wrong**. Levels: -O and -Osize confirmed wrong; -Onone prints `return ?` (declines, nothing false)

Fixture: r13-aggregate-layout/pf.swift: struct SS { lo: Int32; r: ClosedRange<Int8> } with h(_ k: Int) { Int(r.upperBound) &- k &* 79 }; dylibs libPF.{Onone,O,Osize}.dylib. Fixture-sized (SS.h, two lines, -O). Rare shape: a sub-word integer field sharing its 8 bytes with a type the layout cannot resolve, and code that reads the later bytes.

Render:

```
PF.SS.h(Swift.Int) -> Swift.Int {
    return ((arg0 * -79) + ((self.lo << 16) >>ˢ 56))
}
```

What the listing shows:

```
-O 0xef8: lsl x8, x1, #16 ; mov x9, #-0x4f ; mul x9, x0, x9 ; add x0, x9, x8, asr #56 ; ret  (sign-extended byte at bits 40..47 of x1)
-Onone 0x1610: str x1,[sp,#0x18]; ldr w10,[sp,#0x18] (lo, bytes 0-3); ldrb w9,[sp,#0x1c] (r.lowerBound); ldrsb x8,[sp,#0x1d] (r.upperBound, the returned term)
layout: +0x0 4B lo: Swift.Int32, offsets past 0x4 NOT trusted. An Int32 lo has no bits 40..47; the function never reads lo.
```

Analysis (`swiftdc lab`):

```
entry swift-value-instance self: SS seeds: x0=arg0 x1=self[0]; exit x0=((arg0 * 0xffffffffffffffb1) + ((self[0] << 0x10) >> 0x38))
```

Note: x1 holds lo | r.lowerBound << 32 | r.upperBound << 40, but the whole register is named self.lo, so the render says the result comes from lo when it is Int(self.r.upperBound) - 79*k. SS.f on the same struct renders true by value at all levels because it reads only the low 32 bits. NOTATION.md line 67 defines self.field as the stored property, with no provision for it standing for a shared register. Details in <scratchpad>/prep/swiftsrc/verify/row-61.md

## Row 62: r16-01

`swift_getAtPartialKeyPath` renders with a truncated or empty argument list

Verdict: **confirmed-silent-omission**. Levels: -Onone, -O, -Osize (probe A getPartial); -Onone, -O (probe B getPartialLive; no -Osize build of B exists)

Fixture: Yes: r16-keypaths/probeA.swift `getPartial` (all three levels) and probeB.swift `getPartialLive` (-Onone, -O), each a one-line function. Shape is uncommon in ordinary Swift (subscripting with a PartialKeyPath is rare next to typed KeyPath reads, which have a signature row), but every such read is affected.

Render:

```
PA -Onone: `swift_getAtPartialKeyPath(local_c8)`; PA -O: `swift_getAtPartialKeyPath(local_70)`; PA -Osize: `swift_getAtPartialKeyPath(local_80)`; PB -Onone and -O: `swift_getAtPartialKeyPath()`. Structured and pseudo agree. No `…` or `?` in any list.
```

What the listing shows:

```
PA -Onone: `1e58 ldr x0,[sp,#0x20]; 1e5c ldr x8,[sp,#0x10]; 1e60 ldr x1,[sp,#0x18]; 1e64 bl 0x352c ; stub for _swift_getAtPartialKeyPath` (sp+0x18 holds arg1 k, stored at 1e10). PA -O: `12ec add x0,sp,#0x50; 12f0 mov x8,x20; 12f4 mov x1,x19; 12f8 bl` (x19 = x1 at 12c4). PA -Osize: `1300 add x0,sp,#0x50; 1304 mov x8,x21; 1308 mov x1,x19; 130c bl`. PB -Onone: `1fdc ldr x0,[sp,#0x30]; 1fe0 ldr x1,[sp,#0x38]; 1fe4 sub x8,x29,#0x40; 1fec bl`. PB -O: `1804 add x8,sp,#0x10; 1808 bl` with x0 and x1 the function's untouched arguments. KeyPath.swift:2965-2970 declares `_getAtPartialKeyPath<Root>(root: Root, keyPath: PartialKeyPath<Root>) -> Any`: root address in x0, key path in x1, result through x8.
```

Analysis (`swiftdc lab`):

```
PA -Onone: `1e64 bl 0x352c ; → swift_getAtPartialKeyPath ; call x0=sp-0xc8 ; layout positional(1)`. PA -O: `12f8 ... ; call x0=sp-0x70 v0=r@0x12e8 ; layout positional(1)`. PA -Osize: `130c ... ; call x0=sp-0x80 v0=r@0x12fc ; layout positional(1)`.
```

Note: Reproduces unchanged on the current binary at all five builds; the two fixes since do not touch a runtime entry point. The key path (x1) is loaded in the instruction before the call and is absent from a closed list; in probe B the root (x0) is absent too, so the call reads as taking nothing. NOTATION.md line 17 gives `…` as the only mark for an unproven list and none is printed, so decision 6 (STABLE-1.0.md line 294) applies. Nothing printed is a false value: local_c8/local_70/local_80 are the true x0. Mechanism seen in source: SwiftIntrinsicSignatures.swift:28 has a row only for swift_getAtKeyPath, so this call falls to a positional layout trimmed to registers the tracer knows; IndirectResults.swift:190 also lacks it for the x8 result. Not checked: swift_getAtAnyKeyPath, which the reviewer says has the same gap. Record: <scratchpad>/prep/swiftsrc/verify/row-62.md

## Row 63: r18-01

Two integers at an untyped call site print as one quoted string (`local_two("H")`)

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three re-rendered, structured and pseudo agree)

Fixture: r18-stdlib-layouts/p4.swift pairLooksSmall (fixture-sized). Rare: needs a signatureless in-image callee given two adjacent constants, the second with 0xE_ in its top byte.

Render:

```
P4.pairLooksSmall() -> () {
    local_two("H")
}
```

What the listing shows:

```
1548: mov x0, #0x4748
154c: movk x0, #0x4546, lsl #16
1550: movk x0, #0x4344, lsl #32
1554: movk x0, #0x4142, lsl #48
1558: mov x1, #-0x1f00000000000000
155c: bl 0x10e8 ; → local_two args("H")
(-O at 0x1080 and -Osize at 0xecc: the same moves ending in `b`)
```

Analysis (`swiftdc lab`):

```
155c bl 0x10e8 ; → local_two ; call x0=0x4142434445464748 x1=0xe100000000000000 ; layout body-reads(2)
```

Note: Source passes two UInt64 values. x0 is 0x4142434445464748; "H" would be x0 = 0x48. The render drops seven nonzero bytes, so it is false even if the callee took a String: no small string has nonzero bytes past its count. The analysis knows the callee reads two words and still prints one quoted value. Also printed: `local_three(7, "hello")` and `local_three("hello", 9)` for three integers, and `local_two("H")` for (72, 0xE1<<56); those three are bit-identical to a real small string, so they are a guessed type rather than a contradicted value. pairLooksSmall is the contradicted case. NOTATION.md defines no quoted-string argument form. Details: <scratchpad>/prep/swiftsrc/verify/row-63.md

## Row 64: r18-02

A user function whose name contains `_finalizeUninitializedArray` vanishes and its result becomes its argument

Verdict: **confirmed-wrong**. Levels: -Onone and -O (no -Osize dylib was built for P6; not checked there)

Fixture: r18-stdlib-layouts/p6.swift callsLookalike2 (fixture-sized). Very rare: needs a user function whose demangled name contains `_finalizeUninitializedArray` or `_allocateUninitializedArray`.

Render:

```
P6.callsLookalike2(Swift.Int) -> Swift.Int {
    return (arg0 + 5)
}
P6.callsLookalike(Swift.Int) -> () {
    […]
    P6.use(?)
}
```

What the listing shows:

```
8bc: bl 0x7b8 ; → P6.log_finalizeUninitializedArrayCount(Swift.Int) -> Swift.Int args(arg0)
8c0: adds x0, x0, #5
8cc: ret ; return (arg0 + 5)
Callee: 804: str x8, [x9] ; mem64[r0] = x8 (writes gInt) … 810: adds x0, x0, #1 … 81c: ret ; return (arg0 + 1)
(-O: 7ec bl 0x738; 7f0 add x0, x0, #5; 7f8 ret)
```

Analysis (`swiftdc lab`):

```
8bc bl 0x7b8 ; → P6.log_finalizeUninitializedArrayCount… ; call x0=arg0 ; layout swift-signature(1)
8cc ret ; exit x0=(r@0x8bc + 5)
```

Note: The function returns arg0 + 6 and calls a function that writes a global. The render states `return (arg0 + 5)` and prints no call: x0 after the bl is the callee's result, not arg0. The tracer has it right (exit x0 = r@0x8bc + 5); the render substitutes the argument for the result, which is the stdlib intrinsic's contract applied by name substring. In callsLookalike the call `my_allocateUninitializedArrayPool(3)` (894: bl 0x748, args(3)) is replaced by `[…]` and lab shows `use` receiving `array-literal(count: 3, site: 0x894)` where a Pool struct is returned; `P6.use(?)` itself declines, so that half is weaker. Details: <scratchpad>/prep/swiftsrc/verify/row-64.md

## Row 65: r18-03

An array-literal element stored narrower than its register keeps the wide value (-Onone)

Verdict: **confirmed-wrong**. Levels: -Onone wrong; -O and -Osize correct (`mem8[r0 + 0x20] = (arg0 & 255)`)

Fixture: r18-stdlib-layouts/p3.swift `litTrunc` (libP3.Onone.dylib), already fixture-sized. Shape: array literal of sub-word integers with a non-constant truncated element; debug builds only, uncommon.

Render:

```
P3.sinkU8([(arg0 & 0xffffffff), 2])
```

What the listing shows:

```
1788: ldr x8, [sp, #8]   (x8 = arg0)
1794: strb w8, [x0, #0x20]   (one byte stored: element 0 = arg0 & 0xff)
179c: strb w8, [x0, #0x21]   (2)
17a8: bl P3.sinkU8
```

Analysis (`swiftdc lab`):

```
17a0 bl 0x1604 ; → Swift._finalizeUninitializedArray<A>(...) ; call x0=array-literal(count: 2, site: 0x1784) x1=[0x4110] x8=2 ; layout swift-signature(1)
```

Note: Source is `sinkU8([UInt8(truncatingIfNeeded: x), 2])`. The element is one byte (strb), but the render states it as arg0 & 0xffffffff (the w8 view, not the store width): x = 300 reads as 300 where the array holds 44. Structured and pseudo agree; llvm-objdump confirms the strb. NOTATION.md has no array-literal row, so no notation rule makes it a non-claim. Details: <scratchpad>/prep/swiftsrc/verify/row-65.md

## Row 66: r18-05

An array literal is accepted when the store count equals the element count, whatever the stores are

Verdict: **confirmed-wrong**. Levels: -Onone wrong; -O and -Osize print raw stores, `?`, raw x8 and `P4.sinkFives(r0)` (nothing false)

Fixture: r18-stdlib-layouts/p4.swift `litFives` (libP4.Onone.dylib), fixture-sized. Shape is rare: an N-word element built by inline stores (here a @_transparent init) in a literal of exactly N elements whose other elements arrive by memcpy; debug builds only.

Render:

```
memcpy(([arg0, 7, 8, 9, 10] + 72), local_c0, 40)
...
P4.sinkFives([arg0, 7, 8, 9, 10])
```

What the listing shows:

```
11f0: mov w8, #5 ; bl _allocateUninitializedArray   (5 elements of Five, 40 bytes each)
1214: str x8, [x0, #0x20] (arg0); 121c: str x8, [x0, #0x28] (7); 1224: [x0, #0x30] (8); 122c: [x0, #0x38] (9); 1234: [x0, #0x40] (10)   (the five fields of element 0)
1254: add x0, x0, #0x48 ; 1258: mov w8, #0x28 ; 1264: bl memcpy   (element 1)
1288: add x0, x0, #0x70 ; bl memcpy ; 12b0: add x0, x0, #0x98 ; bl memcpy ; 12d8: add x0, x0, #0xc0 ; bl memcpy   (elements 2 to 4)
12f0: bl P4.sinkFives
```

Analysis (`swiftdc lab`):

```
1264 bl 0x1970 ; → memcpy ; call x0=(array-literal(count: 5, site: 0x1208) + 0x48) x1=sp-0xc0 x2=0x28 x8=0x28 ; layout c-arity(3)
```

Note: The array passed has five 40-byte elements: Five(arg0, 7, 8, 9, 10) and four makeFive results copied in by memcpy. The render states a closed five-element list whose items are the five fields of element 0 (8-byte stride against a 40-byte element stride), and the four memcpy'd elements are absent. The five word stores equal the count by coincidence. The memcpy lines in the same render show writes into the buffer past those stores. NOTATION.md has no array-literal row. Details: <scratchpad>/prep/swiftsrc/verify/row-66.md

## Row 67: r09-02

A box's capture descriptor names the first type boxed with that shape, not the boxed type. Reviewer: soundness of a planned rule; swiftdc reads no descriptor today, so nothing renders wrong yet

Verdict: **decline-only**. Levels: -O (libBox.O.dylib); -Onone and -Osize not built, the sharing is in IRGen type info (GenHeap.cpp), not an optimizer pass

Fixture: Yes: <scratchpad>/prep/swiftsrc/r09-reflection-captures/box.swift, boxInt + boxDouble (POD 8/8) and boxA + boxB (single reference), -O. Very common: any two var captures of same-shaped POD types or of two class types in one module.

Render:

```
Box.boxInt:    let r0 = swift_allocObject(0x4010, 24, 7); mem64[r0 + 0x10] = arg0; return ?
Box.boxDouble: let r0 = swift_allocObject(0x4010, 24, 7); mem64[r0 + 0x10] = arg0; return ?
forwarder in boxDouble: mem64[context + 0x10] = (context[0x10] + 1.0); return ?
```

What the listing shows:

```
None. Listing for boxDouble: c0c adrp x0, 0x4000; c10 add x0, x0, #0x10; c14 mov w1, #0x18; c18 mov w2, #7; c1c bl swift_allocObject; c24 str d8, [x0, #0x10]. Every render line matches.
```

Analysis (`swiftdc lab`):

```
c1c  bl 0x10b4  ; → swift_allocObject  ; call x0=0x4010 x1=0x18 x2=7 v0=float-result(arg0)  ; layout c-arity(3)
```

Note: The compiler fact holds, checked from raw bytes with my own reader: the metadata at 0x4010 (words at 0x4000) points at capture descriptor 0x1148 whose typeref is 'Si', and boxInt, boxDouble and boxUInt all pass 0x4010; descriptors 0x1158 (Sd) and 0x1168 (Su) exist and are unreferenced. boxA and boxB share 0x4038, boxInt32 and boxFloat share 0x4088, boxString has its own 0x4060. swiftdc reads no capture descriptor, so no type from the shared descriptor reaches a render: the metadata is a raw address, the capture is untyped context[0x10] (NOTATION.md line 119: it does not claim the capture's name or type), returns are '?'. This is a negative control the sprint 46 (C03-a) card should carry, not a defect in the current binary. Details: <scratchpad>/prep/swiftsrc/verify/row-67.md

## Row 68: b26-03

Direct retain/release entries are unmodelled; with `-enable-direct-retain-release` a parameterless callee renders with an argument (flag off by default)

Verdict: **confirmed-wrong**. Levels: -O and -Osize (fabricated argument); -Onone has no such call in the probe. Only with -Xfrontend -enable-direct-retain-release

Fixture: <scratchpad>/prep/swiftsrc/b26-runtime-functions/p1.swift, function arr, built as module P3 with the flag (libP3.{Onone,O,Osize}.dylib); control libP1.O.dylib (flag off)

Render:

```
`generic pre-specialization <Swift.AnyObject> of Swift.Array._makeUniqueAndReserveCapacityIfNotUnique(self: local_38, (((arg0 & 0xc000000000000001) != 0) ? r1 : r0))` (flag off: `...(self: local_38)`)
```

What the listing shows:

```
`12e0: mov x0, x19`; `12e4: bl 0x1620` (sub_1620 = swift_retainDirect); `12e8: add x20, sp, #8`; `12ec: bl 0x16e0 ; → ...Array._makeUniqueAndReserveCapacityIfNotUnique() -> ()`. Nothing sets x0 for the call; it is the previous call's leftover, and the callee's own signature is `() -> ()` with self in x20.
```

Analysis (`swiftdc lab`):

```
12ec  bl 0x16e0 ; → ..._makeUniqueAndReserveCapacityIfNotUnique() -> () ; call x0=(((arg0 & 0xc000000000000001) != 0) ? r@0x1338 : r@0x12e4) x20=sp-0x38 ; layout positional(1)   (flag off, 129c: layout positional(0))
```

Note: A parameterless named callee is printed with an argument. This is the leftover-register class already fixed twice as soundness (b75b2c0e, 97d92acb; STABLE-1.0.md:247). The layout counts one positional argument when x0 is the result of the unmodelled sub_1620 and none when it is swift_retain's result; I did not trace the rule. The rest of the row is decline-only: `swift_releaseDirect(?, …)`, `sub_1620(?, …)` and `return sub_1620(?, …)` in Node.next.getter claim nothing false (lab exit x0=r@0xa94; RuntimeFunctions.def:300-304 marks the entry FirstParamReturned). The flag defaults off (IRGenOptions.h:702), so no shipping binary shows this today. Reduction exists: p1.swift arr with the flag at -O. The source shape (append after a retain) is very common, but only under that flag. Record: <scratchpad>/prep/swiftsrc/verify/row-68.md

## Row 69: b28-1

Signed division and remainder on proven UInt operands print the unsigned operator

Verdict: **confirmed-wrong**. Levels: -Onone, -O, -Osize (all three reproduced with the current binary)

Fixture: b28-arithmetic-traps-switch/pb.swift: sdivK (UInt, sdiv by 7) against udivK2 at -Onone (udiv by 7), and sdivOnUInts; ph.swift sremOnUInts for remainder. Dylibs libPB/libPH.{Onone,O,Osize}.dylib. Rare in ordinary Swift: needs Int(bitPattern:) round trips on UInt values (hashing, fixed-point, bit-twiddling).

Render:

```
PB.sdivOnUInts(Swift.UInt, Swift.UInt) -> Swift.UInt { ... return (arg0 / (arg1 | 1)) }
PB.sdivK(Swift.UInt) -> Swift.UInt { return (arg0 / 7) }
PH.sremOnUInts(Swift.UInt, Swift.UInt) -> Swift.UInt { ... return (arg0 % (arg1 | 1)) }
```

What the listing shows:

```
libPB.O: 5bc: sdiv x0, x0, x8 ; 5c0: ret
libPB.O sdivK: 604: smulh x8, x0, x8 ; 608: asr x9, x8, #1 ; 60c: add x0, x9, x8, lsr #63
libPB.Osize sdivK: 5f4: sdiv x0, x0, x8
libPB.Onone: 1a1c: sdiv x0, x8, x9
libPH.O: 5e8: sdiv x9, x0, x8 ; 5ec: msub x0, x9, x8, x0
Same text for the unsigned instruction: libPB.Onone udivK2 1b30: udiv x0, x0, x8 renders `return (arg0 / 7)`; libPA divU 50c: udiv renders `return (arg0 / arg1)`.
```

Analysis (`swiftdc lab`):

```
5bc  sdiv x0, x0, x8 / 5c0  ret  ; exit x0=(arg0 / (arg1 | 1))
```

Note: The tool's own convention is that the operator follows the operand type and a mark flags the machine operation when it differs: udiv on Int prints `/ᵁ` and `%ᵁ` (PB.udivOnInts, uremOnInts), sdiv on Int prints `/`. On UInt there is no signed mark, so sdiv and udiv print the same line and compute different values: sdivK and udivK2 both print `return (arg0 / 7)` on a Swift.UInt parameter, yet for arg0 = 0xFFFFFFFFFFFFFFFF sdiv gives 0 and udiv gives 0x2492492492492492. Cause: ValueTracking.swift `symbol` maps `.divide, .unsignedDivide` to "/" and `.remainder, .unsignedRemainder` to "%". NOTATION.md defines neither `/` nor `%` (only `+ - *`), so no documented rule rescues the line; under an 'always signed' reading divU's line would be the false one instead. The guards around the division (-Onone conditions, `if (?)` at -O) are fine. Record: <scratchpad>/prep/swiftsrc/verify/row-69.md

## Row 70: b28-2

A `-trap-function` build gives every failed check a successor (`my_trap(); goto`)

Verdict: **true-as-notation-defines**. Levels: -O and -Osize (the reviewer built no -Onone dylib; none compiled, the claim does not depend on it)

Fixture: b28-arithmetic-traps-switch/pg.swift, function `two` (also idxT), libPG.{O,Osize}.dylib; needs -Xfrontend -trap-function. Rare: only embedded or kernel-style builds pass that flag.

Render:

```
PG.two: `} else { my_trap()  goto loc_7a8 }` with `loc_7a8: if (x19 overflow x1) { my_trap() // no fall-through } else { loc_7b0: PG.mark(?) return arg0 }`
PG.idxT: `if (arg1 < 0) { my_trap()  loc_780: my_trap()  // no fall-through }`
```

What the listing shows:

```
None. Listing agrees: 7a0: b.vc 0x7b0 ; 7a4: bl _my_trap ; 7a8: subs x0, x19, x1 ; 7ac: b.vs 0x7c4 ; 7b0: bl PG.mark ; ... 7c4: bl _my_trap (last instruction). idxT: 77c: bl _my_trap ; 780: bl _my_trap. In this image _my_trap returns (5e8: bl print ... 5f8: b swift_release), so execution does continue at 7a8.
```

Analysis (`swiftdc lab`):

```
7a4  bl 0x580  ; → my_trap  ; call x0=(arg0 + arg1) x1=arg1  ; layout body-reads(0) / 7a8  subs x0, x19, x1
```

Note: The render reproduces but is not false. Nothing in the binary declares my_trap as not returning, and the probe's handler does return, so `my_trap(); goto loc_7a8` is what the CPU does. NOTATION.md line 40: `// no fall-through` is printed when 'the call is declared never to return, or it is the last instruction of the function's code' and does not claim 'that a callee nothing declares can never return'; the tool prints it only at the two last-instruction calls. Line 139 defines `loc_`/`goto` as an unfolded label and jump. The compiler's assumption that the handler never returns is not a fact in the image. What is lost is quality: the `// traps on overflow:` fold does not fire when the check's arm is a call, and the second check prints raw registers (`x19 overflow x1`), which claim nothing. It would become a soundness item only with evidence in the image that the callee cannot return. Record: <scratchpad>/prep/swiftsrc/verify/row-70.md

## Row 71: b22-2

A folded async entry prints `return // x0 = ?` after its await; nothing returns there

Verdict: **true-as-notation-defines**. Levels: -O (sub_1a0c). -Osize has a cousin, sub_17b4: `P2.leaf(?)` then `return // x0 = ?` with no await, also the documented tail-call form.

Fixture: b22-async/p2.swift: the two `{ await leaf(n) }` closures of `group` and `spawn`, folded to 0x1a0c in libP2.O.dylib. Rare: needs two byte-identical async closure bodies (1 of 21 async entries here).

Render:

```
sub_1a0c { ... `let awaited1 = await P2.leaf(?)` / `return // x0 = ?` } (structured and pseudo identical)
```

What the listing shows:

```
None. 1a40: stp x22, x8, [x0] (x8 = sub_1a5c, the ResumeParent); 1a48: mov x0, x20; 1a58: b _$s2P24leafyS2iYaF. The body ends in a tail call, which is what the line denotes.
```

Analysis (`swiftdc lab`):

```
1a58  b 0xda8 ; → P2.leaf(Swift.Int) async -> Swift.Int ; layout async-signature-consensus(1)   (entry async-funclet(swift-function), seeds x22=async-context)
```

Note: The render reproduces, but NOTATION.md:51 defines `callee(…)` then `return // x0 = ?` as a tail call whose result is not proven to be the function's, :35 says x0 is whatever the callee leaves, and :97 says an await line does not say the code after it is in this piece. No value, callee, argument or condition is misstated, and the source closure does return after the await. What is real is an inconsistency: the named twin (closure #1 in P2.spawnDetached, 0x1d98) prints the await alone. That is presentation, not soundness. A NOTATION rule that an await line is never followed by an exit line in the same piece would change the verdict. Side note: `lab -f sub_1a0c` and `disasm -f sub_1a0c` match nothing; the address 0x1a0c or a folded mangled name does. Details: <scratchpad>/prep/swiftsrc/verify/row-71.md
