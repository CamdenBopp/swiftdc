# Fixed

What has landed, newest first: the date, the commit on `dev`, the id of
the issue or sprint it closes, one line on the behaviour, and the test
that guards it. A partial fix says what is left and keeps its remainder in
[issues.md](issues.md). The full record of each (mechanism, numbers,
blast radius, mutations) is the commit message and its entry in
[PRODUCTION-READINESS.md](PRODUCTION-READINESS.md). The procedure is in
[CLAUDE.md](../CLAUDE.md#tracking-files).

This file starts on 2026-12-03. Earlier fixes are in the readiness
document, [ABI-SPRINTS.md](ABI-SPRINTS.md)'s status column and `git log`.

| Date | Commit | Closes | Behaviour | Guarded by |
|---|---|---|---|---|
| 2026-12-05 | this commit | sprint #95 (E09-b), part 1 of 3 | An await of a callee that returns an Int and throws a typed error of more than four registers binds its result on the return edge: `let awaited1 = await largeAsync(?)`, `if (error == nil)`. Left: the buffered error's fields, the by-address result, -Osize | `anIndirectTypedErrorAwaitNamesItsResultOnTheReturnEdgeOnlyIfPresent`, `anAwaitWhoseResultIsNotX0AloneBindsNoNameIfPresent` |
| 2026-12-05 | `cbeca137` | c-callee-unproven-tail (NSLog only) | A helper whose body calls the Foundation `NSLog` import takes only the registers it reads: `consume(?, …)` reads `consume([super description])`. Other variadic imports stay open | `aFoundationNSLogCallDoesNotBorrowTheHelpersUnusedRegistersIfPresent`, `onlyTheFoundationNSLogImportHasOneSummaryRegisterInput`, `foundationNSLogSummaryAgreesAcrossWholeImageAndSelectedStreaming` |
| 2026-12-05 | `78f36bd8` | s17-4 | The float result of `[super sel]` is kept where the bound Super2 header proves the immediate superclass and every declaration of the selector there returns one float; the SDK aggregate hint no longer withholds it | `aProvenSuperScalarResultSurvivesSDKSelectorVetoIfPresent`, `superScalarProofRequiresBoundHeaderAndExactClassSlot`, `anAggregateOrUnindexedSuperclassDoesNotNameAWholeScalarIfPresent` |
| 2026-12-05 | `00f09eaf` | sprint #229 (U02-b) | The send of an imported-async Objective-C call reads `await [...]` where one continuation init, one send and the await on that context are proven on the path. -O only; -Onone and -Osize keep the plain send | `aProvenCompletionSendIsAnAwaitIfPresent`, `completionAwaitNeedsOneMatchingInitAndSend` |
| 2026-12-05 | `21f3d7ee` | sprint #228 (U02-a) | The completion block of an imported-async Objective-C send reads `block(invoke: <thunk>)` where the block, the bound send and the register are proven; otherwise `?`. Nothing at -Osize; the `await` itself is #229 | `ObjCAsyncCompletionTests.swift` (ten declarations) |
| 2026-12-05 | `535b4c66` | sprint #183 (F11-a) | The address of a global block literal reads `block(<invoke function>)` where the isa bind, the global flag, the invoke at a function start and the descriptor size are all proven; otherwise the address stays. Stack blocks stay open (#186) | `fixedGlobalBlockHeadersNameTheirInvokeIfPresent`, `globalBlockInvokeRequiresAFunctionStartIfPresent`, `anotherLibrarysBlockClassSymbolNamesNoBlockIfPresent` |
| 2026-12-05 | `efecd5db` | async-header-undercount | An async header states `N resume funclet(s)` only where every declared resume funclet of the image has a parent; otherwise `N resume funclet(s) recovered, more may exist`. The missed funclets themselves stay open (#228, #229, OSIZEASYNC) | `aStatedResumeFuncletCountIsTheSymbolTablesIfPresent`, `aChainThatStopsShortStatesNoTotalIfPresent` |
| 2026-12-05 | `b630af8f` | s08-1 (stores to a self field) | A tag stored to a field declared a no-payload enum reads as its case: `self.dir = EnumStore.Dir.south` for `self.dir = 2`. Argument fields, globals and compares stay open | `aTagStoredToAnEnumFieldIsItsCaseIfPresent` |
| 2026-12-05 | `55394b88` | operator-name-angle (found in passing) | A function named `<`, `>`, `<=`, `>=` or `..<` has a signature again: its angle is no nesting, so a call to it prints arguments instead of its printed type | `anOperatorNamesAngleIsNoNesting`, `treeAndTextAuditIfPresent` |
| 2026-12-05 | `c9683b93` | toward #228, #229 (1 of 3) | A pre-indexed store through a copy of the async context in x0 to x7 keeps the advanced address, so a completion block built in the frame is known at its send. No render changes yet | `preindexedBlockHeaderKeepsExactAsyncContextOffset`, `preindexedResultBufferKeepsAsyncReturnIfPresent`, `aPreindexedStoreBelowTheContextNamesNoAddress` |
| 2026-12-05 | `932ec681` | escaped-local-store (part, -O0), toward #245 | The same pair local at -O0, where the result is two `str` in a row: `let local_38 = r0` | `aPairStoredAsTwoWordsIntoAnEscapedLocalIsShownIfPresent`, `membersStoredApartOrNarrowedFillNoLocalIfPresent` |
| 2026-12-05 | `b15624f2` | escaped-local-store (part), toward #245 | A send's whole two-word result stored by one `stp` to a local the next call takes by address is printed: `let local_30 = r0`. -O0, one-word and computed values stay open | `aWholePairSendStoredIntoAnEscapedLocalIsShownIfPresent` |
| 2026-12-05 | `014cf0c0` | s17-5 (boxed BOOL arguments) | A direct load of the CoreFoundation boolean object reads `@YES` or `@NO`: `[? take:@YES]` for `[? take:__kCFBooleanTrue]`. Returned literals and the other constant classes stay open | `aBoxedBooleanArgumentUsesExactObjectBindIfPresent`, `aSameNamedBindFromAnotherLibraryIsNoBoxedBooleanIfPresent` |
| 2026-12-05 | `bdbebf51` | s06-1 | A by-value `self`'s whole-word integer fields keep their entry value across a call under a binding: `return (arg0 + (entry_self_8 * entry_self_0))` for `return ?` | `aConsumingMethodReturnsItsEntryFieldsIfPresent`, `consumingValueSelfSnapshotsSurviveDeinitWithoutClaimingCurrentFieldIfPresent`, `onlyASeededWordFieldKeepsItsEntryValue` |
| 2026-12-05 | `55f2441e` | #124, #120 (nullary) | A bound `objc_storeStrong` at an exact frame slot stores its value there: ARC -O0 `self = [super init]` is adopted, and values reloaded from strong locals are named | `aBoundStrongStoreAdoptsOnlyProvenSuperResultIfPresent`, `aSameNamedUnboundStrongStoreIsOpaque`, `aStrongStoreKeepsItsValueOnlyInAnUnreachedSlot`, `onlyAReloadThatDeliveredTheResultIsReplacementEvidence` |
| 2026-12-05 | `47c7ce3b` | super init 02 (toward #120) | MRC -O0 `self = [super init]` is adopted through a reload of the result from the self local | `aReloadOfTheSuperResultReplacesFormerSelfSlotIfPresent`, `onlyAReloadThatDeliveredTheResultIsReplacementEvidence` |
| 2026-12-05 | `88dea7e9` | super init 01 (toward #120, #124) | A bound `objc_msgSendSuper2` borrows its `objc_super` header: -O0 locals above it survive the send | `aBoundSuperHeaderKeepsUnaliasedFrameFactsIfPresent`, `anUnboundSuperSpellingStillEscapesItsHeader`, `aBoundSuperHeaderDoesNotBorrowAnotherFrameArgument` |
| 2026-12-05 | `697be608` | sprint #93, element names | A formal's register that is one tuple element is named: `arg0.pair.0`, `arg0.pair.a`, `arg0.nest.1.1` | `aTupleElementInItsOwnRegisterIsNamedIfPresent`, `aTupleElementIsNamedOnlyAtItsExactBytes` |
| 2026-12-05 | `ae1f61d6` | sprint #93, placement | A struct with a stored tuple field is placed in its registers, so the formal after it is read: `return (5 * arg1)` | `aStructWithATupleFieldPlacesTheFormalAfterItIfPresent`, `aTupleFieldIsPlacedOnlyWhereTheLayoutAgrees`, `aTupleOfFixedScalarsHasItsStorage` |
| 2026-12-05 | `d6db18e3` | s09-1 | An imported `String.hasPrefix` labels its receiver: `hasPrefix(self: "lit", ?)` | `anImportedStringReceiverIsLabelledIfPresent` |
| 2026-12-05 | `3ad66554` | OSIZEASYNC (soundness half) | "no suspension point" prints only when every exit is proven to be the ResumeParent return; otherwise "suspension points, if any, were not recovered" | `AsyncSuspensionAbsenceTests` |
| 2026-12-05 | `b84ab11d` | control-flow lab 06 | A rotated inner loop that ends at the outer exit leaves the outer loop | `rotatedInnerLoopLeavesEnclosingStop` in `ControlFlowTraceTests` |
| 2026-12-05 | `00945ded` | control-flow lab 05 | Detached code stays out of a loop body | `unreachablePredecessorStaysOutsideRotatedLoop` in `ControlFlowTraceTests` |
| 2026-12-05 | `2622f89c` | control-flow lab 04 | A switch arm that leaves its loop says so | `switchMergeStillLeavesItsLoop` in `ControlFlowTraceTests` |
| 2026-12-05 | `5ec12143` | control-flow lab 03 | A jump table is not a loop test | `jumpTableHeaderIsNotABooleanLoopTest` in `ControlFlowTraceTests` |
| 2026-12-05 | `43305f94` | control-flow lab 02 | A loop label is defined once at the depth fallback | `depthFallbackKeepsLoopLabelsUnique` in `ControlFlowTraceTests` |
| 2026-12-05 | `a8ddcf48` | control-flow lab 01 | A side-entry cycle is not folded into a loop | `sideEntryCycleDoesNotInventLoop` in `ControlFlowTraceTests` |
| 2026-12-05 | `b53d65a4` | sprint #92 (F05-c) | A struct of two longs passed by value to a typed send prints its two members: `[self take:(3, 4) tail:9]` | `ObjCPairArgumentTests` |
| 2026-12-04 | 5e31d9ba | sprint #245 remainder | A two-long message result stored through a pointer is one named store (`mem128[arg1] = r0`), not two raw register stores | ObjCPairForwardTests |
| 2026-12-04 | 5ec81188 | sprint #245 remainder | A two-long message result stored into an ivar at -O0, moved as one vector, names the send (`self->_kept = r0`) | ObjCPairForwardTests |
| 2026-12-04 | 459287d8 | sprint #245, F08-e | A method that hands on a two-long message result whole returns the send (`return [self pairFrom:(arg0 + 6)]`), and a paired store of it into a two-long ivar names it at -O1 and -Os. Left: stores through a pointer, -O0 stores, local structs | ObjCPairForwardTests |
| 2026-12-04 | 22586876 | found by the sprint #245 agent | A two-word send followed by a selector-stub send is printed; it was dropped at -O1 and -Os (`dropThenOne:`) | ObjCPairForwardTests |
| 2026-12-04 | 585e8219 | s16-1 | A call to an in-image C variadic ends in `…` instead of printing complete with its named arguments (`vsum(3)`). 105 outlined -Osize calls gain the `…` too. Left: naming the stacked values | VaStartCalleeTests |
| 2026-12-04 | bb53f307 | s03-2 | An await issued from its own resume funclet (a rotated loop at -O) prints `await`, not a plain call. Left: the entry's await loses its `awaited1` name when two awaits share the funclet | AwaitSelfResumeTests |
| 2026-12-04 | 8d5e1d96 | sprint #91, E09-a (no-hop shape) | A typed-throws await names its result on the return edge of the resume's `x20` test and nowhere on the thrown edge. Left: the error's word (E03-c), the hop case, -Osize | TypedAwaitEdgeTests |
| 2026-12-04 | a55c8620 | LAZYWT at -Onone | A hidden call's result copied before it is stored (`mov x8, x0; stlr x8`) reads `?`, not the register just tested as zero. 271 accessors and 47 type instantiation helpers in the fixtures | LazyWitnessCacheTests |
| 2026-12-04 | e034006e | found in passing (ENTRY family, enum self) | A nonmutating method or getter of a no-payload enum reads its tag from the register after its formals, instead of `return ?` | EnumSelfTests |
| 2026-12-04 | 8b3a460f | follow-up of s08-2 | A call places a one-word payload enum argument and the Int after it, instead of `(?, ?)` | WordEnumTests |
| 2026-12-04 | 28c48728 | s08-1, part 2 of 4 | A returned select of enum tags names its cases. Left: stores and ordered compares | EnumArgumentTests |
| 2026-12-04 | e2d9ba6b | s08-1, part 1 of 4 | A no-payload enum constant argument is named by its case, not its tag | EnumArgumentTests |
| 2026-12-04 | 1f11f616 | s16-3 | A jump table indexed by a copy of the guarded 32-bit subject is recovered | WordSwitchTests |
| 2026-12-04 | caf1fb43 | found while fixing s09-2 | A literal keeps its leading byte order mark | LiteralEscapeTests |
| 2026-12-04 | 338e6d6f | s09-2 | Invisible and bidirectional scalars in a literal are escaped | LiteralEscapeTests |
| 2026-12-04 | 0871885a | s08-2, and the enum part of s08-5 | A one-word payload enum formal is seeded as one integer register | WordEnumTests |
| 2026-12-04 | bc9316f1 | owner request: memory of the printed-name bridge | The bridge keeps two strings a name: libSwiftSyntax structured 227 to 219 MB, xrefs 228.5 to 209.1 MB | EntitySignatureTests |
| 2026-12-04 | c088c63e | s12-1 | A parenthesised metadata value survives where a call's arguments are stripped | AnyMetadataTests |
| 2026-12-04 | f8e027cd | s07-1, TAILRET | A tail-called function's result is returned when its tree declares one | EntitySignatureTests |
| 2026-12-03 | 55a2ac4a | s01-1 | Whether a getter takes arguments is decided from the mangled tree | EntitySignatureTests |
| 2026-12-03 | 9eac4af9 | LAZYWT at -O | A stored register a hidden runtime call last wrote reads `?`. Left: the -Onone copy, in flight | LazyWitnessCacheTests |
| 2026-12-03 | 17214319 | LEAFADJ | A leaf whose ResumeParent load is interleaved with its result is accepted | AsyncLeafAwaitTests |
