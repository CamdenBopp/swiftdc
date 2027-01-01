# Register of findings: swiftdc against the Swift compiler source

Merged 2027-01-01 from thirty read-only reviews (swiftdc 815cc8dd). Nothing here is the merger's own finding, and no evidence level was changed.

Source caveat: only three REPORT.md files exist on disk (b24-closures-contexts, r09-reflection-captures, s06-stripped-recovery). They were read in full and agree with their index lines. The other 27 areas have no REPORT.md (seven said so; twenty list a path that is not there), so their rows come from the index text alone and their evidence directories were not re-read.

Tracked column: checked by searching docs/issues.md, docs/ABI-SPRINTS.md and docs/fixed.md. `none` means no id in those three files; a sprint number is the `#` column of ABI-SPRINTS.md. Flags: tracked, partly, class only (the defect class has an id, this instance does not), new.

Order: reproduced soundness, then code-read or inferred soundness, then completeness by the reviewers' frequency estimates (high, moderate, low), then diagnostics, then documentation. Where a merged row holds findings of different axis or level, each is listed and the row sorts by its strongest.

## 1. All findings

| # | merged id | area | axis | evidence | already tracked | statement | source report |
|---|---|---|---|---|---|---|---|
| 1 | s02-name-01 + s03-02 + b19-1 + b20-01 + b30-1 | symbol, behaviour | soundness | reproduced | new: none open. Fixed neighbours cover only a generic free function: sprints 82 (G02-c), 86 (G02-d), 101 (L05-b), 247 (G02-f, fixed.md f2dcd39e). Correction: s02 calls row 247 G02-c; row 247 is G02-f | A tuple result with an address-only element puts its buffer(s) in x0 (x1) ahead of the formals; swiftdc seeds the formals from x0 unless the name prints its own generic clause before the argument list. Members of generic types, protocol extensions, (Any, Int), (URL, Int), (some P, Int), specializations, closures; -Onone, -O, -Osize | s02, s03, b19, b20, b30 |
| 2 | b20-02 | behaviour | soundness | reproduced | new: none | A call to a function with leading result buffers prints the buffers as its formals and drops or shifts the real ones (`dateDate(buffer1, buffer0)`) | b20 |
| 3 | b20-03 | behaviour | soundness | reproduced | new: none (sprint 66 G01-d does not list it) | Self metadata and extension tables are placed without counting the leading result buffers; k is labelled a witness table | b20 |
| 4 | b20-04 | behaviour | soundness | reproduced | new: none | Witness thunks and protocol-extension members name result buffer 0 as the Int formal; k is never forwarded (-Osize) | b20 |
| 5 | r11-2 + r14-1 + r14-3 | recovery | soundness | reproduced | new: none. Neighbours: receiver-absent-without-marker (3) fixed.md 98ad25c7 (receiver only); setter-double-newvalue-dropped issues.md:248 (setter side) | A witness call named by index and kind prints a closed argument list that omits formals: opaque-existential path never adds `…`, `, static` kinds miss the generic shape, every getter (subscripts included) is assumed to take nothing | r11, r14 |
| 6 | r10-3 + b25-01 | recovery, behaviour | soundness | reproduced | new: none in the three files (r10-3 cites compiler-source-read-2026-11-13.md row 16; b25-01 says new) | A vtable-slot call on a non-self receiver prints exactly like a direct call to the base implementation, carries its address as branchTarget, and xrefs counts it as a direct caller while overrides show as uncalled | r10, b25 |
| 7 | s06r-1 + r08-2 + r11-3 | symbol, recovery | soundness | reproduced | new: none in the three files (PRODUCTION-READINESS.md 16842-16859 only). r11-3's witness case is inferred | In a stripped image a folded body is named after the one owner that has a metadata record; headings and every direct call take that name (free function called `Widget: Scorer.method`) | s06, r08, r11 |
| 8 | r11-1 | recovery | soundness | reproduced | new: none | genericMetadataRegisters miscounts the integer registers of aggregate and class-bound existential formals, so metadata and witness tables are seeded one register off and the wrong protocol is named | r11 |
| 9 | r18-04 | recovery | soundness | reproduced | new: none in the three files (abi-probe-2026-11-13.md flagged it) | Array-literal elements print without the element type: enum tags read as raw values, Int8 -1 as 255, Double as hex (-Onone) | r18 |
| 10 | b24-01 | behaviour | soundness | reproduced | partly: related: onone-closure-address-as-argument issues.md:818, which records it as a decline with no wrong value | A closure literal compiled at a generic abstraction pattern is laid out from its printed type: a capture prints as a formal (-Onone; `map`, `filter` closures) | b24 |
| 11 | b21-1 | behaviour | soundness | reproduced | new: none (sprint 14 E07-a fixed the named direct callee only) | On the thrown edge of a witness, vtable or unnamed callee with a typed error, x0 (the error) is named as the call's result: `report(r0)` | b21 |
| 12 | b22-1 | behaviour | soundness | reproduced | partly: partly: async-let-renders issues.md:771 lists `swift_asyncLet_finish()` under none wrong; outlined-read-arity issues.md:262 is the folded-funclet twin | `swift_continuation_await()` and `await swift_asyncLet_finish()` print an empty list though the listing sets their arguments; NOTATION says only `…` leaves a count open | b22 |
| 13 | b29-1 | behaviour | soundness | reproduced | new: none | A generic hop at entry is taken as proof there is no nonisolated(nonsending) prefix; after inlining that is false and formals and the isolation cast get wrong names. The frame-slot pass also decides separately from the entry pass | b29 |
| 14 | s01-1 + s02-name-02 | symbol | soundness | reproduced | new: none open; operator-name-angle fixed.md:238 (55394b88) covered only names that start with the angle | An operator with `<` or `>` after its first character (`\|>`, `~>`, `=>`, `&>>`) loses its signature: argN is a register number under a printed signature, and calls print the whole signature as callee | s01, s02 |
| 15 | s03-01 + r14-2 | symbol, recovery | soundness | reproduced | new: none (existential-spec-witness-unnamed issues.md:476 is a different symptom) | A generic specialization of an existential-to-generic clone is seeded from the printed existential signature; later formals shift (`arg2 < 101` for `k < 101`) | s03, r14 |
| 16 | r08-1 + r10-1 | recovery | soundness | reproduced | new: none | Under a resilient superclass the descriptor's vtable offset is relative but read as absolute, and a 32-bit load counts as a slot load: the InstanceSize read in `__allocating_init` / `__deallocating_deinit` is named as a method | r08, r10 |
| 17 | b26-01 + b29-3 | behaviour | soundness | reproduced | new: none | Runtime entries that take a SerialExecutorRef or TaskExecutorRef by value are declared one word short per executor (14 rows); `swift_job_run(?, self)` drops an argument | b26, b29 |
| 18 | b26-02 + r16-02 | behaviour, recovery | soundness | reproduced | new: none | A parameter IRGen passes as undef (swift_once context, swift_getKeyPath arguments, opaque-type generic arguments) prints as the stale register (`swift_getKeyPath(0x1e00, arg1)`) | b26, r16 |
| 19 | s04-1 | symbol | soundness | reproduced | new: none; nearest declines merged-tm-constant-arguments issues.md:283, merged-specialization-leading-arguments-dropped issues.md:752 | A call to a merged (Tm) body with float formals lists a stale x register and drops the floats with no marker | s04 |
| 20 | s04-2 | symbol | soundness | reproduced | class only: class: absent-argument-class-review issues.md:202 | A merge constant appended in a float register or on the stack is dropped with no marker; two functions with different behaviour render the same | s04 |
| 21 | s04-3 | symbol | soundness | reproduced | class only: class: absent-argument-class-review issues.md:202 | A merged forwarder of a parameterless closure is called with an empty list, losing the appended constant | s04 |
| 22 | s04-4 | symbol | soundness | reproduced | class only: class: receiver-absent-without-marker issues.md:840, receiver-absent-no-marker-leads issues.md:132; this site not listed | A dead-argument specialization of a class method is called with no receiver and no marker though the body reads x20 | s04 |
| 23 | b20-05 | behaviour | soundness | reproduced | class only: class: receiver-absent-without-marker issues.md:840; this cause not listed | Receiver absent when hidden polymorphic words or a buffer print as extra arguments | b20 |
| 24 | b20-06 | behaviour | soundness | reproduced | new: none (fixed.md b66e2c39 fixture has only consumed calls). Mechanism inferred | The `…` marker is lost on a statement call with an empty list: `cq(self: ?)` for a one-formal member (-Onone, seven sites) | b20 |
| 25 | b24-02 | behaviour | soundness | reproduced | new: none (forwarder-stale-x0 fixed.md:164, 52bd9183, made the list formals-only on purpose) | A direct call to a partial-apply forwarder drops the context with no marker (-Osize) | b24 |
| 26 | b24-03 | behaviour | soundness | reproduced | tracked: unread-formal-stale-argument issues.md:383; the empty-list form and the listing/structured disagreement are new | A formal the callee never reads prints from a leftover register, and the listing and structured views disagree (-Osize) | b24 |
| 27 | b19-2 | behaviour | soundness | reproduced | new: none | At -Osize LLVM removes a dead parameter of a private function under an unchanged name; swiftdc lays it out from the name (`foldedArg(arg1, arg1)`) | b19 |
| 28 | b19-3 | behaviour | soundness | reproduced | partly: related: TASKPRIO / s01-2 issues.md:48, s20-1 issues.md:50 (self by address in x20) | A getter of an imported value type is laid out by position and shows the caller's leftover registers as arguments | b19 |
| 29 | s02-name-03 | symbol | soundness | reproduced | class only: class: unread-formal-stale-argument issues.md:383, extension-self-after-formal-unlabeled issues.md:125; cause not listed | A member of a function-local type prints its context after it; calls go positional and show a stale register as an argument (-Onone) | s02 |
| 30 | s01-3 | symbol | soundness | reproduced | new: none; neighbour default-argument-dropped fixed.md:32 (7ed563c9) | A call to a default-argument generator is given a leftover register as its argument | s01 |
| 31 | r17-01 | recovery | soundness | reproduced | new: none in the three files (compiler-source-read-2026-11-13.md:72; PRODUCTION-READINESS.md 15649-15651) | A static stored property addressor of another image prints with the caller's arguments and an invented self | r17 |
| 32 | r17-03 | recovery | soundness | reproduced | new: none; related select-of-results-names-them-after-their-branch issues.md:152 | The lazy var getter's result select re-reads a tag the taken branch just overwrote; the condition as written is false on both paths (-Onone, every lazy var) | r17 |
| 33 | s07o-2 + b21-2 | symbol, behaviour | soundness | reproduced | new: none (consumed-call-leaves-no-trace issues.md:240 is a different thing) | One call is printed twice: `swift_willThrow(X(...))` then `throw X(...)` for a single `bl` | s07, b21 |
| 34 | r15-01 | recovery | soundness | reproduced | new: none | One `outlined enum get tag` call is spelled twice inside one ternary return (-Onone) | r15 |
| 35 | b21-4 | behaviour | soundness | reproduced | class only: class: absent-argument-class-review issues.md:202 (not one of its entries) | `swift_willThrow()` prints an empty list when x21 is unknown | b21 |
| 36 | b23-1 | behaviour | soundness | reproduced | new: none (single-yield-functions issues.md:207 names the same name test for another reason) | A closure, defer body or local function inside a coroutine accessor renders `yield ?` at its ret and loses its return value (-Onone) | b23 |
| 37 | b23-2 | behaviour | soundness | reproduced | new: none | Any function about a property or type named `read` or `modify` renders `yield ?` (all three levels) | b23 |
| 38 | b23-3 | behaviour | soundness | reproduced | class only: class: receiver-absent-without-marker issues.md:840; related outlined-read-arity 262, folded-coroutine-ramp-return 250 | A call to a folded ramp prints a closed empty list though the ramp reads x20 (project fixture libCoroAccessors.opt) | b23 |
| 39 | r09-01 | recovery | soundness | reproduced | new: none in the three files (layout half: PRODUCTION-READINESS.md near 15367) | With reflection names off the empty string is rendered as a case and field name (`Nm.Color.`, `self.`), and `layout` shows a field with another field's type | r09 |
| 40 | r12-span-store-named-as-case | recovery | soundness | reproduced | new: none | A single-register store over several enum fields is named as a case of the first field's enum (`self.{a, b} = Dir.e`, -O and -Osize) | r12 |
| 41 | r10-2 | recovery | soundness | reproduced | new: none | A struct method's first word is read as a class isa when a class shares the struct's simple name; a vtable method is named | r10 |
| 42 | r08-3 | recovery | soundness | reproduced | new: none | Stripped: an override accessor's metadata label parses as Type.property.accessor, so self becomes the enclosing type and its fields are named | r08 |
| 43 | r08-4 | recovery | soundness | reproduced | new: none | Stripped: an override whose base method is in another image is seeded as an instance method (`__allocating_init` with instance self) | r08 |
| 44 | r08-5 + b27-11 | recovery, behaviour | soundness / diagnostics | reproduced | new: none | A generic metadata accessor's undef helper slots print as incoming formals the accessor does not have (`arg3, arg3`); the request prints `?` | r08, b27 |
| 45 | b27-1 | behaviour | soundness | reproduced | new: none (same class as sprint 2 G06-a and generic-metatype-cast-loses-arguments, fixed.md:208, in-image and SDK only) | A cast to another image's generic type prints the bare nominal (`as? Other.BoxC`) | b27 |
| 46 | b27-2 | behaviour | soundness | reproduced | new: none; related s12-2 issues.md:41 | A buffer-form accessor call is re-printed after its buffer's slot was reused (-O) | b27 |
| 47 | b29-4 | behaviour | soundness | reproduced | new: none | The isolated deallocating deinit is seeded x20 = self; the compiler passes self in x0. Reproduced symptom is a decline, the seed is the false fact | b29 |
| 48 | b20-10 | behaviour | soundness | reproduced | new: none | A loadable struct's generic method is seeded x20 = self while self is in the argument registers. Seen in lab only, no wrong render | b20 |
| 49 | s07o-1 | symbol | soundness | reproduced | new: none | A direct branch to another class's IMP (merged @objc thunk) is printed as a message send (-O) | s07 |
| 50 | r13-01 | recovery | soundness | reproduced | new: none | An HFA parameter with an untrusted tail (Double, Double, CGFloat) is given two float registers; every later float shifts | r13 |
| 51 | r13-03 | recovery | soundness | reproduced | new: none (s11-5 issues.md:78 is the completeness side) | A generic struct's type metadata register is seeded as its first field (`arg0 + self.a`) | r13 |
| 52 | r14-4 + b20-07 | recovery, behaviour | soundness | reproduced | new: none | A protocol printed under `Swift.` is assumed not class-bound; an Actor-bound extension reads self as Self metadata | r14, b20 |
| 53 | b21-3 | behaviour | soundness | reproduced | new: none | A reabstraction thunk of a throwing function type (`@error` in its name) is treated as non-throwing; the direct-call half is code-read only | b21 |
| 54 | s01-2 | symbol | soundness | reproduced | new: none | A getter that throws a typed error renders its throw as `return <case value>` (accessor names carry no effects) | s01 |
| 55 | s05-1 | symbol | soundness | reproduced | partly: partly: folded-funclet-one-owner issues.md:264 (filed completeness, not reproduced) | A folded resume funclet is titled after one parent when its other owner (dispatch thunk, forwarder) is outside the hint sections | s05 |
| 56 | s05-3 | symbol | soundness | reproduced | new: none | An LLVM-renamed funclet (`.40TQ0_`) is seeded as a forwarder entry (x20 = self). Reviewer: no wrong statement produced in the probe | s05 |
| 57 | b29-2 | behaviour | soundness | reproduced | tracked: s02-5 issues.md:96 (open, not reproduced until now); this path is new | An awaited async subscript getter from another image prints the isolation word as its index | b29 |
| 58 | s02-name-04 | symbol | soundness | reproduced | new: none | A non-ASCII argument label is replaced by `_`; initializers differing only by label render as one function | s02 |
| 59 | s01-4 + s02-name-05 | symbol | soundness | reproduced | new: none | A call to a raw-identifier function goes positional or misparses: a stale register shown, or the Double dropped. The two reviewers give different mechanisms (see Contradictions) | s01, s02 |
| 60 | r17-02 | recovery | soundness | reproduced | new: none in the three files | A closure in a global's initializer is named with the variable's type cut at its arrow | r17 |
| 61 | r13-02 | recovery | soundness | reproduced | new: none | A prefix field of self is given a register it shares with untrusted bytes (`self.lo` for bits of a ClosedRange<Int8>) | r13 |
| 62 | r16-01 | recovery | soundness | reproduced | new: none | `swift_getAtPartialKeyPath` renders with a truncated or empty argument list | r16 |
| 63 | r18-01 | recovery | soundness | reproduced | new: none (s09-8 is the opposite case) | Two integers at an untyped call site print as one quoted string (`local_two("H")`) | r18 |
| 64 | r18-02 | recovery | soundness | reproduced | new: none | A user function whose name contains `_finalizeUninitializedArray` vanishes and its result becomes its argument | r18 |
| 65 | r18-03 | recovery | soundness | reproduced | new: none in the three files | An array-literal element stored narrower than its register keeps the wide value (-Onone) | r18 |
| 66 | r18-05 | recovery | soundness | reproduced | new: none | An array literal is accepted when the store count equals the element count, whatever the stores are | r18 |
| 67 | r09-02 | recovery | soundness | reproduced | new: none; bears on sprint 46 (C03-a), whose card does not list it as a negative control | A box's capture descriptor names the first type boxed with that shape, not the boxed type. Reviewer: soundness of a planned rule; swiftdc reads no descriptor today, so nothing renders wrong yet | r09 |
| 68 | b26-03 | behaviour | soundness | reproduced | new: none | Direct retain/release entries are unmodelled; with `-enable-direct-retain-release` a parameterless callee renders with an argument (flag off by default) | b26 |
| 69 | b28-1 | behaviour | soundness | reproduced | new: none | Signed division and remainder on proven UInt operands print the unsigned operator | b28 |
| 70 | b28-2 | behaviour | soundness | reproduced | new: none | A `-trap-function` build gives every failed check a successor (`my_trap(); goto`) | b28 |
| 71 | b22-2 | behaviour | soundness | reproduced | new: none (icf-tail-reads-as-call issues.md:568 is a different body) | A folded async entry prints `return // x0 = ?` after its await; nothing returns there | b22 |
| 72 | r16-09 | recovery | soundness | code-read | partly: bears on sprint 203 (C10-f) and the sprint 200 record; not recorded there | The packet at swift_getKeyPath has the generic environment first, the accessor's buffer has it last; a C10-f decoder built on row 200 would misread the call site | r16 |
| 73 | s01-7 | symbol | soundness | code-read | partly: remainder of local-type-witness-takes-enclosing-formals (fixed.md:91, 26fb6753); not listed open | About a dozen outlined helper kinds are missing from the tree's helper list and fall to the text parse, which reads the enclosing function's signature | s01 |
| 74 | r12-enum-field-load-width | recovery | soundness | code-read | new: none | An enum field compare is named without checking the load's width | r12 |
| 75 | r12-fixed-byte-list-drops-unresolved-cases | recovery | soundness | code-read | new: none | Tag-byte tests list cases from an index that silently drops unresolved cases | r12 |
| 76 | b23-4 | behaviour | soundness | code-read | partly: partly: s19-3 issues.md:45; read-yield-struct-self issues.md:218 wrongly says no seed is made | A `read` ramp on a loadable struct is seeded x20 = self though self arrives in the argument registers | b23 |
| 77 | r15-02 | recovery | soundness | inferred | new: none | `cbz w0` on a bound call result prints `!r0` with no width proof | r15 |
| 78 | s02-name-11 | symbol | soundness | code-read | new: none (s02-5 is a different thing) | isLocalFunctionName does not know `nonisolated(nonsending)` before a closure's parameters | s02 |
| 79 | s02-name-10 + r16-08 | symbol, recovery | soundness | code-read / inferred | new: none; same defect class as keypath-helper-subscript-signature (fixed.md:153, a3e63abf) | Key path method thunks and curry thunks fall to the text parse, which reads the method's signature; feature is experimental and not buildable | s02, r16 |
| 80 | s02-name-12 | symbol | soundness | inferred | new: none | withoutSpecializationClauses cuts at the first `> of `, which can sit inside a closure-propagated clause | s02 |
| 81 | s03-03 | symbol | soundness | inferred | new: none (sprint 94 C07-c fixed the ordinary thin clone) | signatureSpecializationRewritesSelf counts printed formals, but a `()` formal is no SIL argument | s03 |
| 82 | s06r-2 | symbol | soundness | inferred | new: none | A class method and its own witness are matched by simple type name | s06 |
| 83 | s07o-13 | symbol | soundness | inferred | new: none | The initializer family is decided by selector spelling | s07 |
| 84 | r11-4 | recovery | soundness | inferred | new: none | A dead coroutine witness slot points at a shared local stub that would be named as the witness | r11 |
| 85 | r15-13 | recovery | soundness | inferred | new: none | Proven enum metadata does not prove an enum value-witness table (@objc or caseless enum) | r15 |
| 86 | b19-4 | behaviour | soundness | inferred | new: none | A result with an oversized direct part and an address-only element uses x8 and x0 together | b19 |
| 87 | b22-3 | behaviour | soundness | inferred | new: none | A plain `ret` in an async funclet (Swift 5.5 inline continuation sequence) is taken as a return | b22 |
| 88 | r18-08 | recovery | completeness | reproduced | tracked: s09-6 issues.md:119 (not reproduced by the integrator; reproduced here); the Optional<String> nil test is new | A String parameter's two words are never seeded; every inlined test of one is `?` | r18 |
| 89 | r18-12 | recovery | completeness | reproduced | partly: array-count-remainder issues.md:191; element read and stored-property array not named there | Array element reads, the capacity word and an array in a stored property are unnamed | r18 |
| 90 | r13-07 | recovery | completeness | reproduced | partly: partly s08-1 issues.md:43; the field store pair is new | A store of nil or a case to an enum-typed field prints as two raw partial stores | r13 |
| 91 | r13-06 | recovery | completeness | reproduced | partly: tuple-setter-byte-range issues.md:789 is the tuple case; structs not listed | A field of a nested Swift struct prints as a byte range (`self.s[8..<16]`) | r13 |
| 92 | r13-04 + r10-4 + r09-10 | recovery | completeness | reproduced | new: none in the three files (PRODUCTION-READINESS.md 23112-23124 lists two table entries) | One field the static layout cannot size (CGFloat, Range, Substring, Result, SIMD4…) unnames every later field, though the image holds each offset (field-offset vector, Wvd globals, ivar list) | r13, r10, r09 |
| 93 | r08-6 + r09-08 + r10-6 + r13-05 | recovery | completeness | reproduced | new: none in the three files (ABI-INVARIANTS.md row 20; code comment) | A subclass does not name the stored properties it inherits from a same-image superclass | r08, r09, r10, r13 |
| 94 | r09-07 + r10-5 + s07o-11 | recovery, symbol | completeness | reproduced | tracked: s17-3 issues.md:92 (not reproduced by the integrator; reproduced here). Resilient-field and resilient-superclass cases and the ivar-list route are new | A field reached through its field-offset global (ObjC ancestry, resilient superclass, after a Date/URL field) is never named; `layout` says instance size unknown | r09, r10, s07 |
| 95 | b20-11 | behaviour | completeness | reproduced | tracked: s11-4/s15-7 issues.md:77, s15-6 issues.md:76 (reproduced here) | Entries that receive parameter metadata rather than Self's stay unseeded | b20 |
| 96 | r11-5 | recovery | completeness | reproduced | partly: partly s11-4 issues.md:77 (constrained extensions only) | Calls through Self's table in a protocol extension method are unnamed | r11 |
| 97 | b25-07 | behaviour | completeness | reproduced | new: none (sprint 140 F04-c is a different thing) | A protocol requirement is named by index though an in-image conformance's witness thunks name it | b25 |
| 98 | r10-10 + b25-02 | recovery, behaviour | completeness | reproduced | new: none (related vtable-call-on-field-receiver issues.md:370) | A vtable call on an ObjC-derived Swift class is named only when the receiver is self: the masked isa is not matched for arguments | r10, b25 |
| 99 | r10-8 + b25-05 | recovery, behaviour | completeness | reproduced | tracked: s15-4 issues.md:102, s11-7 issues.md:80 (reproduced here) | Inherited and overridden slots on a subclass receiver are unresolved; the override table is unused for dispatch | r10, b25 |
| 100 | b24-07 | behaviour | completeness | reproduced | partly: formal form: s07-5/s10-1 issues.md:82 (reproduced here); property and context-slot forms new | A call through a function value whose two words are tracked stays `indirect_call(?)` | b24 |
| 101 | b24-08 | behaviour | completeness | reproduced | partly: partly sprint 34 (C01-a) | A non-escaping closure's stack context is not modelled; its capture store counts as unexplained | b24 |
| 102 | r09-06 | recovery | completeness | reproduced | new: none (stripped-metric-unavoidable-declines issues.md:206 counts these as unavoidable) | In a stripped binary no forwarder gets its context, though the allocation site pairs code and context | r09 |
| 103 | r09-05 | recovery | completeness | reproduced | tracked: sprint 46 (C03-a) | The capture descriptor is not read: what it holds and where it is absent | r09 |
| 104 | b29-5 | behaviour | completeness | reproduced | new: none | A hop to a default actor, (actor, 0), prints `hop_to_executor(?)` with both words proven | b29 |
| 105 | b29-7 | behaviour | completeness | reproduced | new: none | A MainActor hop never prints `MainActor`, and NOTATION says it does | b29 |
| 106 | b22-9 + b29-6 | behaviour | completeness | reproduced | partly: raw operation address at -Osize only: async-let-renders issues.md:771 | swift_task_create keeps its flags, operation, option records and returned task unnamed; the option-record stores and their guard are not shown and not counted | b22, b29 |
| 107 | b22-4 | behaviour | completeness | reproduced | partly: note only in sprint 174 (M10-a), which says below macOS 15 where the reviewer measured below macOS 12 | In a back-deployed image (weak concurrency imports) no executor hop or runtime wait is claimed | b22 |
| 108 | b21-5 | behaviour | completeness | reproduced | new: none | In an unnamed (stripped) function a throw exit prints `return` | b21 |
| 109 | b21-6 | behaviour | completeness | reproduced | new: none (sprint 43 E10-c leaves the fresh box out by design) | An untyped throw of a concrete error is always `throw ?` | b21 |
| 110 | b27-3 + b26-09 + r09-11 | behaviour, recovery | completeness | reproduced | new: none (recorded design decline in SwiftRuntimeSignatures.swift) | The second word of a BoxPair result (swift_allocBox, swift_allocError), the value's address, is never bound | b27, b26, r09 |
| 111 | b27-5 + s07o-10 | behaviour, symbol | completeness | reproduced | new: none | Casts to Objective-C classes and protocols keep the runtime call; the protocol is a raw register | b27, s07 |
| 112 | b27-7 | behaviour | completeness | reproduced | new: none | An allocation's result is not typed by its metadata operand | b27 |
| 113 | r17-04 | recovery | completeness | reproduced | new: none | The swift_once guard is not read as lazy initialization; token unnamed, condition a raw register | r17 |
| 114 | r17-12 | recovery | completeness | reproduced | tracked: global-data-symbol-remainder issues.md:212, s16-7 / s19-5 issues.md:90 | The open remainder of global naming covers most Swift globals (12 of 12 readers `return ?`) | r17 |
| 115 | r17-08 + r18-06 + b28-8 | recovery, behaviour | completeness | reproduced | new: none (ObjC constant arrays: fixed.md 3493c303) | Static objects and constant array literals are bare addresses, including every String enum's case table passed to `_findStringSwitchCase` | r17, r18, b28 |
| 116 | r18-07 | recovery | completeness | reproduced | new: none | An array literal at -O and -Osize is an allocation and raw stores | r18 |
| 117 | r18-11 | recovery | completeness | reproduced | tracked: s09-8 issues.md:121 (reproduced here) | Small-string words outside a typed String slot stay raw | r18 |
| 118 | r12-private-and-local-enums-unindexed | recovery | completeness | reproduced | new: none | Private, local and constrained-extension enums get no case names and no register | r12 |
| 119 | r12-runtime-tag-index-unnamed | recovery | completeness | reproduced | new: none | Case indices passed to and returned by the runtime tag functions print as numbers | r12 |
| 120 | r12-resilient-case-global-unread + r15-03 | recovery | completeness | reproduced | new: none | A switch over a resilient SDK enum loses every case: the `enum case for` global is never named | r12, r15 |
| 121 | r15-04 | recovery | completeness | reproduced | new: none | A global of a resilient type: the value-buffer helpers' result is not used | r15 |
| 122 | b28-10 | behaviour | completeness | reproduced | new: none in the three files (PRODUCTION-READINESS.md 16476, 11218) | Every floating-point comparison declines, including the checks of Int(Double) | b28 |
| 123 | b28-11 | behaviour | completeness | reproduced | tracked: s18-4 issues.md:116 (reproduced here) | A switch lowered to a lookup table is `return ?` | b28 |
| 124 | b28-5 | behaviour | completeness | reproduced | tracked: jump-table-bounds-not-followed issues.md:169 (part fixed 3363b132, fixed.md:99); compiler cause and rates new | An exhaustive enum switch never has a jump table bound; every such switch is `indirect_jump(?)` | b28 |
| 125 | b28-12 | behaviour | completeness | reproduced | new: none in the three files (PRODUCTION-READINESS.md 18142) | A recovered switch has no subject and its case labels are table indices | b28 |
| 126 | s06r-6 | symbol | completeness | reproduced | new: none | Stripped: witnesses of a private or local type for another image's protocol are declined (ten per Codable type) | s06 |
| 127 | s06r-5 | symbol | completeness | reproduced | new: none | Stripped: associated type and base witness table accessors are never named | s06 |
| 128 | s06r-14 | symbol | completeness | reproduced | new: none | Stripped: lazy protocol witness table accessors have a fixed body and are not recognized | s06 |
| 129 | s06r-7 | symbol | completeness | reproduced | new: none in the three files (GAPS.md C-1) | Stripped: deinits and other heap destroyers reachable from metadata are not named | s06 |
| 130 | s06r-8 + r15-08 | symbol, recovery | completeness | reproduced | new: none | Stripped: functions reached from a generic type's pattern or a singleton initializer, and every value witness of a generic type, are not named | s06, r15 |
| 131 | s06r-3 | symbol | completeness | reproduced | new: none (stripped-direct-call-name issues.md:812 is strip -x) | Names in the export trie are not used for a standalone image; `-f` finds nothing though the trie has the symbol | s06 |
| 132 | s06r-9 | symbol | completeness | reproduced | partly: partly stripped-witness-named-method issues.md:258 | Stripped: in-image witness names drop or shorten the conforming type; two functions share one name | s06 |
| 133 | s06r-13 + r16-04 | symbol, recovery | completeness | reproduced | new: none in the three files (literature-2026-12.md) | Key path accessor thunks and pattern helpers have no name, role or caller; xrefs lists them as unreferenced | s06, r16 |
| 134 | r16-03 | recovery | completeness | reproduced | new: none (C10-b to C10-f cover thunks and the packet) | The key path pattern is never decoded | r16 |
| 135 | r08-8 | recovery | completeness | reproduced | new: none in the three files | Stripped: a nested class's vtable accessors lose their field names | r08 |
| 136 | s05-5 | symbol | completeness | reproduced | tracked: code path is OSIZEASYNC issues.md:46; the TQ/TY symbol as oracle is new | A symbol-named funclet says its parent was not recovered under a title that names the parent (-Osize) | s05 |
| 137 | s05-2 | symbol | completeness | reproduced | new: none | Async functions IRGen makes outside SIL (forwarders, dispatch thunks, distributed accessors) are not recognised as async | s05 |
| 138 | s05-8 | symbol | completeness | reproduced | partly: named case new; stripped closures counted in stripped-metric-unavoidable-declines issues.md:206 | The closure a call is handed prints `?` though its code address is materialised at the call | s05 |
| 139 | b25-03 | behaviour | completeness | reproduced | partly: family: outlined-read-arity 262, osize-outlined-field-store-hidden 374, osize-outlined-tail-no-return 790; vtable shape not listed | At -Osize a vtable call split across outlined fragments prints as two fragment calls | b25 |
| 140 | b22-6 | behaviour | completeness | reproduced | tracked: RESUMEPARENT, WRITEBACK issues.md:64-65; counts and header/body disagreement new | Async returns read as unresolved jumps; header and body of one function disagree | b22 |
| 141 | b22-5 | behaviour | completeness | reproduced | new: none as this cause (near folded-funclet-one-owner 264, closed-async-suspension-lost 305, async-tail-call-join-no-await 520). b29's note saw the same in passing | An await loses its `await` when its resume funclet is shared by another chain | b22 |
| 142 | b23-6 + r11-8 | behaviour, recovery | completeness | reproduced | partly: async: sprint 176 (A06-a); modify and read: none | Read, modify and async requirements (kinds 5, 6) are never named by index and kind; `t.n += 11` is two `indirect_call(?)` | b23, r11 |
| 143 | b30-4 | behaviour | completeness | reproduced | new: none | An opaque result type's underlying type and constraint are in the descriptor and not shown | b30 |
| 144 | b30-5 | behaviour | completeness | reproduced | new: none | An init accessor's operands have no roles; `&result` names a result it does not have | b30 |
| 145 | s01-6 | symbol | completeness | reproduced | new: none | A macro-expansion declaration keeps a mangled name inside its printed name (every `#Preview`) | s01 |
| 146 | r14-7 | recovery | completeness | reproduced | new: none (sprints 146, 155 are decline-only records) | Call sites place no existential formal though entries do | r14 |
| 147 | r14-5 | recovery | completeness | reproduced | partly: partly ENTRY family issues.md:99 | `Any`, `Any?` and imported-protocol existentials are not seeded at entry | r14 |
| 148 | r14-9 | recovery | completeness | reproduced | new: none | A class-bound existential has no layout as a result, struct field or Optional | r14 |
| 149 | r11-6 | recovery | completeness | reproduced | new: none | A generic type's own witness tables reached through Self's metadata are unnamed | r11 |
| 150 | r11-7 | recovery | completeness | reproduced | tracked: s11-6 issues.md:79 | Associated type and conformance lookups print raw descriptor addresses; the returned table is unused | r11 |
| 151 | s07o-5 | symbol | completeness | reproduced | new: none | A symbol-named @objc thunk gets no entry convention | s07 |
| 152 | r15-05 | recovery | completeness | reproduced | partly: partly weak-init-returned-destination issues.md:402 | `outlined destroy of T` is hidden even when it runs a user deinit; `outlined consume/release of` too | r15 |
| 153 | r15-07 | recovery | completeness | reproduced | partly: partly sprint 66 (G01-d) | Witnesses reached through a generic argument of another metadata stay unresolved | r15 |
| 154 | b26-04 | behaviour | completeness | reproduced | new: none | The returns-its-argument set has 7 of the 37 entries the compiler marks | b26 |
| 155 | r08-7 | recovery | completeness | reproduced | new: none | Imported types are keyed by their Swift name, not the ABI name; two types share `__C.Style` | r08 |
| 156 | b27-4 | behaviour | completeness | reproduced | partly: partly s14-5/s15-3 issues.md:105 | A cast to a final class is an isa compare and prints `if (x8 == x9)` | b27 |
| 157 | b27-6 | behaviour | completeness | reproduced | class only: class: catch-cast-target-unnamed issues.md:460 | Casts to protocol existentials have no model | b27 |
| 158 | b20-09 + b30-6 + r14-11 | behaviour, recovery | completeness | reproduced | class only: class: catch-cast-target-unnamed issues.md:460; metadata twin sprint 244 (G02-e), fixed.md cbc4d484 | An in-image protocol witness table address prints as a bare number and defeats the plumbing strip | b20, b30, r14 |
| 159 | s04-6 | symbol | completeness | reproduced | new: none | `__swift_mutable_project_boxed_opaque_existential_N` is not modelled | s04 |
| 160 | s02-name-08 | symbol | completeness | reproduced | new: none | willSet and didSet observers are not read as instance members | s02 |
| 161 | s02-name-09 + b19-6 + b29-8 | symbol, behaviour | completeness | reproduced / code-read | tracked: s05/s02-4 issues.md:98 (reproduced here); `sending` half not listed | An `isolated` or `sending` parameter declines the whole function and every call to it | s02, b19, b29 |
| 162 | s01-5 + s05-10 | symbol | completeness | reproduced | new: none (soundness half fixed 26fb6753) | Members of a function-local type get no self type and no field names | s01, s05 |
| 163 | s03-04 | symbol | completeness | code-read | new: none | Only the Tg kind is read; TB, Ts and TG specializations decline whole | s03 |
| 164 | s03-06 | symbol | completeness | reproduced | new: none (sprint 94 covers other kinds) | An existential-specialized method is always thin and its self is not placed | s03 |
| 165 | s03-07 | symbol | completeness | code-read | partly: partly merged-local-getter-bare-return issues.md:244 | Box promotions (Tf0 s, Tf2 i) decline the whole layout; no fixture has one | s03 |
| 166 | s04-7 | symbol | completeness | reproduced | new: none | A vtable thunk has no entry convention | s04 |
| 167 | s06r-4 | symbol | completeness | reproduced | new: none | No metadata name is applied unless over a quarter of function starts lack a symbol; nothing in the output says so | s06 |
| 168 | s06r-10 | symbol | completeness | reproduced | new: none | Stripped: async witnesses of another image's protocol are declined | s06 |
| 169 | s06r-11 | symbol | completeness | reproduced | new: none (deliberate decline in code) | Stripped: witnesses of a generic or retroactive conformance to another image's protocol are declined | s06 |
| 170 | s05-4 | symbol | completeness | reproduced | partly: related s04-5/s02-6, s05-5 issues.md:91-95 | A spawn operation prints as a bare address in a stripped image though the async function pointer record decodes | s05 |
| 171 | s05-6 | symbol | completeness | reproduced | new: none | A yield_once continuation is a bare `sub_` in a stripped image though its ramp returns its address | s05 |
| 172 | s05-9 | symbol | completeness | reproduced | new: none | A closure-propagated specialization title keeps the closure as a raw mangled symbol | s05 |
| 173 | s07o-3 | symbol | completeness | reproduced | new: none | Swift classes outside __objc_classlist (stublist) have no ObjC metadata in swiftdc | s07 |
| 174 | s07o-4 | symbol | completeness | reproduced | new: none | A generic Swift class's ObjC ro-data in the metadata pattern is not read | s07 |
| 175 | s07o-6 | symbol | completeness | reproduced | new: none | An @objc entry's super send is proven only for a two-part `_TtC` runtime name | s07 |
| 176 | s07o-7 + b25-13 | symbol, behaviour | completeness | reproduced | partly: sprint 132 (F07-d) fixed clang's metaclass superref only | A Swift class method's `super` send to ObjC prints the raw call and an unnamed metaclass address | s07, b25 |
| 177 | s07o-8 | symbol | completeness | reproduced | new: none | Protocol extended method types are not used | s07 |
| 178 | s07o-9 | symbol | completeness | reproduced | partly: layout half: layout-objc-field-types-mangled issues.md:379 | Runtime names `_TtC…`, `_TtP…_` are printed mangled in labels and headers | s07 |
| 179 | r09-09 + r12-direct-result-gate-is-bytes-not-registers | recovery | completeness | reproduced | partly: partly RESULTS family (s08-6) issues.md:100 | A payload enum of 17 to 32 bytes returned in three or four registers is never named | r09, r12 |
| 180 | r10-7 + b25-09 | recovery, behaviour | completeness | reproduced | new: none (s15-5 issues.md:101 is the library side) | Every vtable call of a class over a resilient superclass is unresolved | r10, b25 |
| 181 | r10-9 | recovery | completeness | reproduced | tracked: s11-8 issues.md:81, s11-7 issues.md:80; sprint 167 (G08-c) | A generic class's field read through the field offset vector is `(self + ?)` | r10 |
| 182 | r10-11 + b25-06 | recovery, behaviour | completeness | reproduced | tracked: s15-2 issues.md:39 (its decline-only remainder; cause not recorded) | `type(of: self).classMethod()` and `.init()` are unresolved: the isa is spelled two ways | r10, b25 |
| 183 | r11-9 | recovery | completeness | reproduced | partly: partly s11-6 issues.md:79 | The base protocol hop is followed for a generic parameter's table and not for an existential's | r11 |
| 184 | r11-10 | recovery | completeness | reproduced | new: none | A formal of an associated type turns off every witness table of the function | r11 |
| 185 | r12-enum-nested-in-generic-unmatched | recovery | completeness | reproduced | new: none | A no-payload enum nested in a generic type never matches its printed name | r12 |
| 186 | r12-objc-enum-formal-unseeded + b28-13 | recovery, behaviour | completeness | reproduced | new: none | A Swift @objc enum is not seeded as the integer it is | r12, b28 |
| 187 | r12-one-register-payload-enum-compare | recovery | completeness | reproduced | tracked: s08-5 issues.md:99, wordenum-constant issues.md:802 (compare side not mentioned) | An exact empty-case word is named on return but not in a compare | r12 |
| 188 | r12-optional-nil-result-prints-zero | recovery | completeness | reproduced | new: none | A nil reference Optional result prints 0 where the compare prints nil | r12 |
| 189 | r13-08 | recovery | completeness | reproduced | partly: family: s13-7 issues.md:108, s13-8 109, s11-5 78, RESULTS 100 | Several loadable field kinds end the struct explosion model (one-case payload enum, class existential, unowned, function value) | r13 |
| 190 | b19-7 | behaviour | completeness | reproduced | new: none (sprint 33 L02-a covers the no-payload one-case enum) | An enum with one payload case is its payload; swiftdc has no rule for it | b19 |
| 191 | r14-6 | recovery | completeness | reproduced | partly: partly ENTRY family (s10-3, s18-5) issues.md:99 | Optional of `any Error` or `Any.Type` is not one register | r14 |
| 192 | r14-8 + b25-08 | recovery, behaviour | completeness | reproduced | new: none | A marker protocol in a composition (`any P & Sendable`) declines the whole existential | r14, b25 |
| 193 | r14-10 | recovery | completeness | reproduced | new: none | An ObjC protocol existential is not one register | r14 |
| 194 | r15-06 + b26-05 | recovery, behaviour | completeness | reproduced | partly: body `br`: witness-tail-call-unresolved issues.md:538; the helper contract is new | `__swift_getEnumTagSinglePayload` / `__swift_storeEnumTagSinglePayload` have no arity or contract | r15, b26 |
| 195 | r15-10 | recovery | completeness | reproduced | new: none | The case index in outlined enum tag store and projection symbols is dropped | r15 |
| 196 | r16-05 | recovery | completeness | reproduced | partly: partly signatureless-helper-tail-call-return issues.md:246 | Folded key path index hash operators lose their name and result | r16 |
| 197 | r16-06 | recovery | completeness | reproduced | new: none | A closure specialized on a constant key path declines its whole signature | r16 |
| 198 | r16-07 | recovery | completeness | code-read | new: none | swift_readAtKeyPath and swift_modifyAt…KeyPath are declared as one-word results | r16 |
| 199 | r17-05 | recovery | completeness | reproduced | new: none | xrefs reports every one-time initializer as having no caller | r17 |
| 200 | r17-06 | recovery | completeness | reproduced | partly: general case: global-data-symbol-remainder issues.md:212 | xrefs --data shows no reader or writer for a global reached through its addressor | r17 |
| 201 | r17-07 | recovery | completeness | reproduced | new: none | At -O a private global's symbol ends in `.0` and its stores are not named | r17 |
| 202 | r17-10 | recovery | completeness | reproduced | new: none | The value stored to a named global is not read through the global's type | r17 |
| 203 | r18-09 | recovery | completeness | reproduced | new: none | `nil` for `String?` is two zero words and prints `?` | r18 |
| 204 | r18-10 | recovery | completeness | reproduced | partly: Character: s09-7 issues.md:120; Substring and the lost following arguments are new | `Character` and `Substring` have no register footprint; the arguments after them are lost | r18 |
| 205 | b19-5 | behaviour | completeness | code-read | new: none | A typed throw turns off every multi-register formal footprint | b19 |
| 206 | b19-8 | behaviour | completeness | reproduced | new: none (code comment only) | A thin metatype formal ends placement of the formals after it | b19 |
| 207 | b20-08 | behaviour | completeness | reproduced | partly: sprint 58 (G01-b) remainder | A marker protocol ahead of a real one shifts every witness table register; lab shows the wrong requirement index | b20 |
| 208 | b21-7 | behaviour | completeness | reproduced | new: none | swift_getErrorValue's out triple is not modelled | b21 |
| 209 | b21-8 | behaviour | completeness | reproduced | partly: sprint 71 (E04-a) lists other shapes as declines | The indirect typed-error buffer is found only beside a five-word result | b21 |
| 210 | b22-7 | behaviour | completeness | reproduced | partly: partly async-let-renders issues.md:771, sprint 131 | The error of a throwing runtime wait arrives in x20 and is not seeded | b22 |
| 211 | b22-8 | behaviour | completeness | reproduced | partly: result tracked as a decline (sprints 123, 127) | The suspension at swift_continuation_await has no `await`; no field of its context is named | b22 |
| 212 | b23-5 | behaviour | completeness | reproduced | partly: partly stripped-coroutine-label-reads-recursive issues.md:214, single-yield-functions 207 | Stripped: a callee-allocated accessor is labelled `.read`/`.modify`; its completion is lost and it is classed as legacy | b23 |
| 213 | b23-7 | behaviour | completeness | reproduced | new: none open (a sentence in fixed.md fd42f012) | At -O the merged normal and aborting completion with a selected flag stays `indirect_call` | b23 |
| 214 | b23-8 | behaviour | completeness | reproduced | partly: sprint 195 records it as a decline | A legacy continuation has no entry model | b23 |
| 215 | b23-9 | behaviour | completeness | reproduced | new: none | A `yielding` accessor's name does not prove the callee-allocated ABI | b23 |
| 216 | b25-04 | behaviour | completeness | reproduced | new: none | A slot whose implementation address has two symbols is unnamed, though its method descriptor symbol names it | b25 |
| 217 | b25-10 | behaviour | completeness | reproduced | new: none | An exact-class test prints raw registers | b25 |
| 218 | b25-14 | behaviour | completeness | reproduced | new: none | A vtable call on a superclass-constrained generic value is declined | b25 |
| 219 | b26-06 | behaviour | completeness | reproduced | partly: partly async-let-renders issues.md:771 | swiftasync runtime entries have no signature; their last argument is trimmed | b26 |
| 220 | b26-08 | behaviour | completeness | code-read | new: none | Narrow runtime results (bool, unsigned) are declared as a whole register | b26 |
| 221 | b27-8 | behaviour | completeness | reproduced | tracked: remainder of sprint 60 (F03-b) | A failable or throwing allocating initializer loses its metatype | b27 |
| 222 | b27-9 | behaviour | completeness | reproduced | class only: class: two-word-result-bare-return issues.md:846 | A metadata response's state is `?` and a completion function's dependency is a bare return | b27 |
| 223 | b27-10 | behaviour | completeness | reproduced | partly: metadata-address-not-named-stripped issues.md:157, metadata-accessor-bare-address issues.md:740 (adjacent) | Lazy metadata caches are bare addresses and the cached path returns `?` | b27 |
| 224 | b28-6 | behaviour | completeness | reproduced | partly: new shape of jump-table-bounds-not-followed issues.md:169 | A 32-bit guard over an index written by a 32-bit instruction is refused | b28 |
| 225 | b28-7 | behaviour | completeness | reproduced | new: none (not covered by overflow-check-other-forms issues.md:228) | An overflow check sharing its flags with an earlier branch prints `if (cond overflow)` | b28 |
| 226 | b28-9 | behaviour | completeness | reproduced | new: none in the three files (PRODUCTION-READINESS.md 16476) | ccmn is not modelled; the signed division overflow guard is `if (?)` | b28 |
| 227 | b30-2 | behaviour | completeness | reproduced | new: none | A noncopyable struct's deinit gets no self | b30 |
| 228 | b30-3 | behaviour | completeness | reproduced | new: none | A loadable InlineArray is passed exploded and nothing lays it out | b30 |
| 229 | b30-9 | behaviour | completeness | reproduced | new: none | `interface` prints `deinit` for an isolated deinit | b30 |
| 230 | s04-10 + b25-12 | symbol, behaviour | completeness | reproduced | partly: thunks: s15-5 issues.md:101; caller side fixed sprint 136 (F04-b, 3b1f0317); lookup body not tracked | A dispatch thunk's body is `indirect_jump(?)` and a method lookup function's own arguments print `?` | s04, b25 |
| 231 | b25-11 | behaviour | completeness | reproduced | partly: remainder of sprint 136 (F04-b), not in issues.md | A resilient super call is named only when the immediate superclass declares the method | b25 |
| 232 | s01-8 | symbol | completeness | code-read | new: none | Only `$s` names get a tree; `$e` is not treated as Swift | s01 |
| 233 | s01-9 | symbol | completeness | code-read | new: none | The linked demangler lacks three node kinds of this compiler revision | s01 |
| 234 | s04-11 | symbol | completeness | inferred | new: none | A forwarder for a dynamic function value (bare `TA`) is not recognised | s04 |
| 235 | s06r-12 | symbol | completeness | reproduced | new: none in the three files (literature-2026-12.md) | __swift5_acfuncs records are not read (distributed actors) | s06 |
| 236 | s06r-15 | symbol | completeness | reproduced | new: none | The -Onone `__swift_instantiateConcreteTypeFromMangledNameV2` body is not recognized (stripped debug builds) | s06 |
| 237 | s07o-12 | symbol | completeness | code-read | new: none | A category on a Swift class of another image is labelled with the metadata symbol | s07 |
| 238 | r08-10 | recovery | completeness | code-read | new: none | The default override table is not read | r08 |
| 239 | r15-14 | recovery | completeness | inferred | new: none | The bare `outlined ` prefix also covers the SIL outliner's bridged sends | r15 |
| 240 | b26-07 | behaviour | completeness | reproduced | new: none | The nonatomic reference-counting family is not hidden and mostly absent from the identity set | b26 |
| 241 | b29-9 | behaviour | completeness | reproduced | new: none | A `defer` body in a nonsending function takes the isolation words first; both sides decline today | b29 |
| 242 | s02-name-07 | symbol | diagnostics | reproduced | new: none | An init accessor call renders as a call through the property's type (`x.init : Swift.Int(arg1)`); four accessor keyword lists disagree | s02 |
| 243 | b24-05 | behaviour | diagnostics | reproduced | new: none (line landed in 7a9e8bf5, fixed.md:21) | The `// reads at entry` line counts parameters, not registers | b24 |
| 244 | b24-06 | behaviour | diagnostics | reproduced | new: none | A capture reloaded into x20 prints as a raw `x20` inside a forwarder | b24 |
| 245 | r15-09 | recovery | diagnostics | reproduced | new: none | Outlined enum tag reader and payload projection are hidden, leaving a bare register | r15 |
| 246 | s02-name-06 | symbol | diagnostics | reproduced | new: none | A typed `throws(E)` whose E prints with parentheses leaves the signature on the callee: `… throws(arg1, arg0)` | s02 |
| 247 | s05-7 | symbol | diagnostics | reproduced | new: none | One-time initializer titles drop the declaring type; two singletons share one name | s05 |
| 248 | s05-11 | symbol | diagnostics | reproduced | tracked: funclet-ordinal-mismatch issues.md:576 | Stripped title's `resume #N` is not the compiler's funclet index | s05 |
| 249 | s06r-16 + r08-9 | symbol, recovery | diagnostics | reproduced | class only: class: stripped-coroutine-label-reads-recursive issues.md:214 | Stripped: a vtable thunk and the method it calls get one label; reads as recursion | s06, r08 |
| 250 | s06r-17 | symbol | diagnostics | reproduced | new: none | A witness for an init requirement is spelled static | s06 |
| 251 | r09-03 | recovery | diagnostics | reproduced | new: none | dump and interface say every enum case is unavailable at run time when names are off (one message, two causes) | r09 |
| 252 | r09-13 + r13-10 | recovery | diagnostics | reproduced | new: none | `layout` silently omits zero-sized stored properties | r09, r13 |
| 253 | r15-11 | recovery | diagnostics | reproduced | partly: related signatureless-helper-tail-call-return issues.md:246 | Outlined copy and destroy helpers render a void `return` in their own body | r15 |
| 254 | r17-09 | recovery | diagnostics | reproduced | tracked: extends addressor-no-entry-convention issues.md:322 | A named addressor shows less than its stripped twin; its exit reads as a void return | r17 |
| 255 | b23-10 | behaviour | diagnostics | reproduced | tracked: folded-coroutine-ramp-return issues.md:250 (reproduced here) | A folded coroutine ramp prints `return // x0 = sub_…` with x1 unsaid | b23 |
| 256 | b28-4 | behaviour | diagnostics | reproduced | partly: related trap-line-operand-raw issues.md:842 | The overflow line for a narrow integer names zero-extended operands and no width | b28 |
| 257 | s07o-14 | symbol | diagnostics | reproduced | new: none | `objc` prints a protocol once per protolist entry | s07 |
| 258 | r08-11 + b30-8 | recovery, behaviour | diagnostics | reproduced | partly: value-generic-interface issues.md:203, fixed.md:161 (dada0198) fixed the function case only | dump and interface print a type's value generic parameter under two names; an extension header drops a parameter | r08, b30 |
| 259 | r14-13 | recovery | diagnostics | reproduced | new: none | `layout` prints Any and AnyObject fields as raw manglings | r14 |
| 260 | b30-7 | behaviour | diagnostics | reproduced | new: none | A merged outlined helper loses its type and reads as a name with arguments | b30 |
| 261 | s04-5 + s04-8 + r09-04 + b24-04 | symbol, recovery, behaviour | documentation | reproduced / code-read | partly: capability: sprint 46 (C03-a); the NOTATION.md:119 sentence is not tracked | NOTATION.md:119 says a capture's type is not recorded in the image (the capture descriptor records it) and calls `context[0x10]` a captured value (it can be a generic binding or a field of the adopted object) | s04, r09, b24 |
| 262 | r11-11 + r14-12 | recovery | documentation | code-read | new: none | NOTATION.md does not define `P requirement N (kind) witness for X` or what N counts | r11, r14 |
| 263 | r13-09 | recovery | documentation | reproduced | new: none | NOTATION.md does not define the field and slot forms the renderer prints (`self.o[0..<8]`, `self[0x38]`, `frame_<hex>`, `entry_self_8`) | r13 |
| 264 | r12-notation-span-store-undocumented | recovery | documentation | reproduced | new: none | `self.{a, b} = v` is not in NOTATION.md | r12 |
| 265 | r18-13 | recovery | documentation | code-read | new: none | NOTATION.md does not define the stdlib-literal forms (quoted string from two words, `[a, b]`, `[…]`, `.count`) | r18 |
| 266 | r17-11 | recovery | documentation | code-read | new: none | NOTATION.md has no row for a named global or for the flat view's unguarded swift_once | r17 |
| 267 | b28-3 | behaviour | documentation | reproduced | new: none | NOTATION.md says `<` is signed, but on a proven UInt it is unsigned; six printed operators are unlisted | b28 |
| 268 | b29-10 | behaviour | documentation | reproduced | new: none | `// reads at entry: x0` on an async closure is the result buffer or the isolation, not a capture as NOTATION.md:132 says | b29 |
| 269 | r09-12 | recovery | documentation | reproduced | new: none | dump and interface print enum cases in record order (payload cases first) without saying so | r09 |
| 270 | s03-05 | symbol | documentation | reproduced | new: none | A specialization keeps an indirect result for a struct of more than six fields; SpecializedSignature.swift:10-11 states the opposite | s03 |
| 271 | r16-10 | recovery | documentation | reproduced | new: none | Two comments give the key path getter thunk the setter's argument order | r16 |
| 272 | r15-12 | recovery | documentation | code-read | new: none | Three code comments contradict the compiler source | r15 |
| 273 | b21-9 + b22-10 | behaviour | documentation | code-read | new: none | async-coroutine-lowering.md is stale on the async error register (x20), the `ret` rule and the indirect result | b21, b22 |
| 274 | s04-9 | symbol | documentation | code-read | new: none | optimized-binary-lowering.md says nothing produces `Tm`; LLVMMergeFunctions does | s04 |
| 275 | r11-12 | recovery | documentation | code-read | new: none | optimized-binary-lowering.md says a dead witness slot is null; IRGen fills it with swift_deletedMethodError | r11 |
| 276 | r12-research-doc-stale | recovery | documentation | code-read | new: none | value-witness-enum-layout.md still says SwiftInspection is not a dependency | r12 |

### Totals

Raw findings: 335, in 276 merged rows. Five index entries are notes, not findings, and are not counted: s02-name-checked, r08-0-note, r13-00-checked, b25-ok, b29-0-note.

- By area (raw findings): recovery 132, behaviour 122, symbol 81
- By axis (raw findings): completeness 186, soundness 105, diagnostics 23, documentation 21
- By evidence level (raw findings): reproduced 294, code-read 29, inferred 12
- Merged rows by tier: reproduced soundness 71, code-read or inferred soundness 16, completeness 154, diagnostics 19, documentation 16
- Merged rows by tracking: tracked 22, partly 50, class only 11, new 193
- Soundness raw findings: 88 reproduced, 7 code-read, 10 inferred

## 2. Corrections to the reviewers' tracking claims

Checked against docs/issues.md, docs/ABI-SPRINTS.md and docs/fixed.md at the working tree.

- s02-name-01 cites "ABI-SPRINTS row 247 / G02-c". Sprint 247 is G02-f; G02-c is sprint 82. Both are fixed for a generic free function only, as the reviewer says.
- Several findings are called tracked by their reviewers but have no id in the three tracking files. They live only in PRODUCTION-READINESS.md, GAPS.md, ABI-INVARIANTS.md, research notes or code comments: s06r-1, s06r-7, s06r-12, s06r-13, r08-6, r09-01, r09-08, r10-3, r10-6, r13-04, r13-05, r17-01, r18-03, r18-04, b28-9, b28-10, b28-12. The table marks them new.
- b27-10 cites metadata-address-not-named as open. It is fixed (fixed.md:79, cbc4d484); the open remainder is metadata-address-not-named-stripped (issues.md:157).
- b28-5's jump-table-bounds-not-followed is open (issues.md:169) and part fixed (fixed.md:99, 3363b132).
- b22-4 cites sprint 174 (M10-a). The row exists; the nearer-sounding back-deployment entries (issues.md:312, sprint 166 M08-a) are about `…Twb` thunks, a different thing.
- b23-4 asks for a correction to read-yield-struct-self (issues.md:218). That is a claim about the tracker's text, not verified here against the code.
- Every other cited id was found where the reviewer said: operator-name-angle (fixed.md:238), default-argument-dropped (fixed.md:32), local-type-witness-takes-enclosing-formals (fixed.md:91), forwarder-stale-x0 (fixed.md:164), value-generic-interface (issues.md:203, fixed.md:161), and the issues.md ids at the lines given in the table.
- Searches that returned nothing in the three files, supporting "new": isa mask, export trie, swift_once, ccmn, fcmp, resilient superclass, mutable_project, vtable thunk, willset/didset, InlineArray, acfuncs, CodingKeys, PartialKeyPath, key path pattern, reflection names, raw identifier, trap-function, sdiv, nonatomic, retainDirect, getErrorValue, MainActor, task_create, continuation_await, allocBox, @objc enum, stublist, `_TtC`, dynamicCastObjC, init accessor, zero-sized, lazy var, default override, isolated deinit, SerialExecutorRef, option record, abstraction pattern, noescape.

## 3. Contradictions

Findings from different areas that disagree about what the compiler does, or cite different places for one rule.

1. Raw identifiers and the arrow. s01-4 says the text scan finds the ` -> ` inside the backticks, which is what breaks the call layout (no compiler citation in its index line). s02-name-05 says the compiler replaces U+0020 with U+00A0 inside a raw identifier (Mangler.cpp:214-233; printed as is, NodePrinter.cpp:1729-1731), so the arrow inside the name does not match and entries parse right; the layout fails because its identifier tests reject the name (Disassembler.swift:11416 onward). The renders also differ: s01-4 shows one argument with the Double dropped, s02-name-05 shows three with a stale x2. One of the two mechanisms is wrong, or they are two different shapes.
2. Whether the resilient-superclass vtable offset can produce a wrong name. r08-1 and r10-1 reproduce one at all three levels: the compiler emits `ldr w8, [x0, #0x30]` (the InstanceSize header field) and the misplaced slot names it as a method (Metadata.h:630-652; GenMeta.cpp:2285-2288). b25-09 reads the same rule defect (VTableIndex.swift:222-224) and says no wrong name can be built "because the compiler never emits a constant-offset load there" (Metadata.h:633-652; MetadataLayout.cpp:63, 169). The reproduction in r08-1 and r10-1 shows a constant-offset load of a header word does occur.
3. What a capture descriptor proves. s04-8 says the "box metadata" passed to swift_allocObject ends with a capture descriptor holding a type reference per capture (GenHeap.cpp:588-610; GenReflection.cpp:1624-1636), and b24-04 says the same of an escaping context (GenFunc.cpp:2681-2685; GenHeap.cpp:564-612). r09-02 shows that for a box the descriptor names the first type boxed with that shape, not the boxed type (GenHeap.cpp:1888-1908, 627-636), and is exact only for a closure context (GenFunc.cpp:2644). s04-8's wording is false for boxes.
4. Where the single adopted reference and the generic bindings are decided (same behaviour, different citations). Adopted reference: s04-5 GenFunc.cpp:2599-2625 and 2019-2021; b24-04 GenFunc.cpp:2603-2640; r09-04 GenFunc.cpp:2396 and 2565-2603. Generic bindings first: s04-5 GenFunc.cpp:1929-1944; b24-04 2484-2496 (restored 1940-1950); r09-04 2689-2693 and ReflectionContext.h:2331-2337.
5. The register of an untyped async error (same conclusion, x20; different citations). b21-9: GenCall.cpp:2187-2196 and 6789-6797. b22-10: GenCall.cpp:2390-2399 and 3564-3569. b22-7 adds ABI/Executor.h:309-311 for the runtime waits.
6. Whether an async function ever executes `ret`. b22-3 (inferred, IRGenFunction.cpp:818-872) says the Swift 5.5 inline continuation sequence ends a funclet in `ret`. b22-6 and the checks in b29-0-note treat every `br` after `ldr [x22, #0x8]` as the async return and never consider a `ret`. Same reviewer area for b22-3 and b22-6; the disagreement is with the earlier research note, and it is listed because b29 relies on the older rule.
7. The line ranges for the tuple-buffer rule differ slightly but agree in substance: GenCall.cpp:707-709 and 1113-1114 (s02-name-01, b19-1), 706-708 (b20-01), 1108-1115 (b30-1), 1114 with Generics.cpp:845-857 (s03-02).
8. What swiftdc prints for swift_once's third argument (a disagreement about the tool, not the compiler): s05-7 and r17-04 show `?`, b26-02 shows the stale `arg2`. All three cite the argument as undef (GenBuiltin.cpp:1169-1193).
9. Marker-protocol line ranges: TypeLowering.h:834-839 (b20-08), 834-838 (b25-08); r14-8 cites GenExistential.cpp:1766-1775 for the same fact.

No two areas were found to state opposite lowering rules for the same construct apart from items 1 to 3.

## 4. Weak findings

Kept in the table; marked here. Two tests: the finding gives no compiler file:line, or its claimed reproduction shows no listing line that contradicts the render. For the 27 areas without a REPORT.md both tests were applied to the index text, which is all there is; a full report might have had the missing citation or listing.

### No compiler file:line

- s01-4, s01-5, s01-9 (a node-kind count, no line)
- s05-3, s05-4, s05-6, s05-8, s05-10, s05-11
- s06r-15 (names MetadataRequest.cpp with no line)
- s07o-2, s07o-5
- r08-8
- r10-2, r10-3 (its merge partner b25-01 has citations), r10-11 (partner b25-06 has)
- r11-1, r11-2 (partners r14-1, r14-3 have), r11-5, r11-9
- r12-enum-field-load-width, r12-one-register-payload-enum-compare, r12-optional-nil-result-prints-zero, r12-notation-span-store-undocumented, r12-research-doc-stale
- r14-7, r14-12, r14-13
- r15-01
- r17-02
- b20-02 (leans on b20-01's citation), b20-06, b20-09
- b21-2
- b23-2 (leans on b23-1's), b23-3, b23-10
- b24-03 (the reviewer says so: the citation is the LLVM pipeline call only)
- b26-08
- b28-1, b28-3, b28-4, b28-6, b28-7, b28-11, b28-12
- b30-7

### Reproduced, but no contradicting listing line shown

From the three reports read in full: none. b24-01, b24-02, b24-03, r09-01, r09-02 and s06r-1 all show listing lines.

From the index text only (report absent, so not checkable):

- s01-3, s01-4
- s03-02 ("the compare is on x1" asserted, no line)
- s05-3 (the reviewer says no wrong statement was produced)
- r08-3, r08-4 (refer to a listing file, show no line)
- r10-2
- r11-1, r11-2 ("contradicted by the listing", "d0 live" asserted)
- r14-1, r14-2, r14-3, r14-4
- r17-01, r17-02, r17-03
- b19-1, b19-3
- b20-01, b20-02, b20-03, b20-04, b20-05, b20-07
- b20-10 (lab only, the reviewer says no wrong render)
- b21-1, b21-3, b21-4
- b23-1, b23-2 ("the listing returns the call's x0" asserted)
- b26-01, b26-02, b26-03
- b27-2
- b28-1, b28-2
- b29-4 (the reproduced symptom is a decline; the false fact is a seed seen in lab)
- b30-1

### Other marks the reviewers made themselves

- b20-06: symptom reproduced at seven sites, mechanism inferred.
- r11-3: the witness half is inferred; the class-member half is reproduced.
- b21-3: the direct-call half is code-read.
- r09-02: nothing renders wrong today; it is a trap for the planned C03-a reader.
- s02-name-10, r16-08: the compiler refuses the feature, so nothing reaches the defect today.
- All frequency estimates are estimates; no reviewer ran an app.

## 5. Not reported

All thirty areas returned findings. No area is missing.

Report files are missing for 27 of them. Said so by the reviewer (the Write tool refused the file): s02, r08, r13, r18, b22, b25, b29. Listed with a REPORT.md path that does not exist on disk: s01, s03, s04, s05, s07, r10, r11, r12, r14, r15, r16, r17, b19, b20, b21, b23, b26, b27, b28, b30. Present and read: s06, r09, b24. Each evidence directory still holds its probes, listings and renders.

## 6. The fifteen that most limit a 1.0 release

Measured against the four promises: no false claims, no silent omissions, deterministic output, bounded graceful failures. No reviewer reported a determinism defect or an unbounded failure, so all fifteen are false claims or silent omissions.

1. s02-name-01 + s03-02 + b19-1 + b20-01 + b30-1 (with b20-02, b20-03, b20-04): the leading tuple result buffer is read as the first formal. Five areas found it independently, at every optimization level, on ordinary shapes such as `(T, Int)` and `(Any, Int)`.
2. r11-2 + r14-1 + r14-3: witness calls print a closed argument list that omits formals. Every call through a protocol with a Double, String or subscript index.
3. r10-3 + b25-01: a vtable-slot call on a parameter or field prints as a direct call to the base implementation, and xrefs builds its caller lists on it.
4. s06r-1 + r08-2 + r11-3: in a stripped image a folded body takes the name of the one owner that has metadata. Stripped release builds are the main 1.0 input.
5. r11-1: generic metadata and witness table registers are miscounted for aggregate formals, so the wrong protocol is named.
6. b21-1: on the thrown edge of a witness, vtable or unnamed callee, the typed error is named as the call's result.
7. r08-1 + r10-1: under a resilient superclass a header word is named as a method in every `__allocating_init` and `__deallocating_deinit` of such a class.
8. b24-01: a closure literal passed to a generic parameter shows a capture as a formal at -Onone (`map`, `filter`, `reduce` closures).
9. r18-04 (with r18-03, r18-05): array-literal elements print without their type, so enum tags and signed values read as other values in debug builds.
10. b29-1: a generic hop at entry is taken as proof of no isolation prefix; the recommended Swift 6.2 idiom renders with shifted formals.
11. b26-01 + b29-3 and b26-02 + r16-02: the generated runtime signature table is wrong for two-word executor arguments and for undef parameters, so runtime calls drop an argument or show a stale one.
12. s01-1 + s02-name-02: an operator with an angle after its first character loses its signature; argN then names the wrong register.
13. r09-01: with reflection names off the empty string is printed as a name, in every named field access and enum tag of such an app.
14. s03-01 + r14-2: a generic specialization of an existential-specialized function is seeded from the wrong signature (-O and -Osize).
15. The silently absent operand, which decision 6 of STABLE-1.0.md counts as false: b22-1 (`swift_continuation_await()`, every withCheckedContinuation at -O), with the same defect at s04-2, s04-3, s04-4, b20-05, b20-06, b21-4, b23-3 and b24-02.

Next in line, as silent omissions: r15-05 (`outlined destroy` hidden even when it runs a user deinit), b29-6 + b22-9 (task option-record stores neither shown nor counted), s06r-4 (metadata names withheld below a 25% threshold with no note), b23-1 + b23-2 (`yield ?` replacing a return value by a name test).

