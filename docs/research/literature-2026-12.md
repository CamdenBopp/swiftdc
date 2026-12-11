# Literature and reference sources for the open gaps (2026-12)

Written 2026-12-11 for [../GAPS.md](../GAPS.md), which maps each gap to
the sources here. Part 1 covers decompiler research in general. Part 2
covers Swift and Objective-C: what the ABI keeps after stripping, what
other tools recover, and where the compiler defines each convention.

Each part says how its entries were checked and lists what could not be
verified. Nine entries were checked a second time, independently, against
the publisher or registry page: the ICSME 2025 switch-recovery paper, the
AArch64 translation-validation paper, arXiv 2609.05370, TRex, Bin2Wrong,
arXiv 2501.04811, Lift-off, SE-0474 and SE-0507, and the IDA 9.4 release
notes. All nine exist as cited. Two labels were not on the pages fetched
and stay unchecked: the tool names "arm-tv" and "ASLp".

Paths under `swift/` are in a checkout of swiftlang/swift at
`1b7bd8eaf46` (2026-09-07).

---

# Part 1: decompiler research


Written 2026-12-11. Scope: decompiler correctness measurement, control-flow
structuring and switch recovery, type and layout recovery, sound analysis of
machine code, learned naming, and LLM decompilation.

## How each entry was checked

Every entry below was confirmed to exist with the stated title, authors, venue
and year during this session, by one of two means:

- **[CR]** the DOI was looked up in the Crossref registry and the returned
  title, authors, venue and year match what is written here;
- **[PG]** the publisher, conference or arXiv page was fetched or returned by a
  search, and its metadata matches.

What was *not* done: I did not read the full PDFs. Numbers quoted are from the
abstracts or the conference pages. Where a sentence describes a paper's
mechanism in more detail than its abstract gives, it is marked "(from the
paper's method, not rechecked here)". Check those against the PDF before a
commit message leans on them.

The three project docs were read first. `decompiler-comparison.md` already
studied Ghidra's source in depth and cites SAILR once.
`goto-structuring.md` and `phase1-type-lattice.md` cite no literature. So
nearly everything below is new to the project record, except Ghidra's own
structuring and SAILR's headline.

---

## 1. Decompiler correctness and how to measure it

### A Taxonomy of C Decompiler Fidelity Issues
Dramko, Lacomis, Schwartz, Vasilescu, Le Goues. USENIX Security 2024,
pp. 379-396. [PG] https://www.usenix.org/conference/usenixsecurity24/presentation/dramko
(artifact: https://zenodo.org/records/8419614)

Open coding of decompiled functions against their sources across four
decompilers gives 15 top-level categories and 52 issue types. The useful split
for swiftdc is between issues that make output *unfaithful* (the code says
something the binary does not do) and issues that only make it *unlike the
source* (lost names, expanded macros, different but equivalent structure).
swiftdc's rule already treats the first class as the only real defect. Take
the codebook as the label set for the Ghidra-comparison rubric: every WRONG row
in `scores/<date>/` gets one taxonomy code, so the re-score reports a defect
distribution and not just a count. That shows which defect class a sprint
actually moved. The taxonomy is C-specific, so Swift needs added codes
(existential and enum payload projection, async funclet stitching, witness and
vtable dispatch); the paper does not cover those.

### How Far We Have Come: Testing Decompilation Correctness of C Decompilers
Liu, Wang. ISSTA 2020, pp. 475-487. [CR] https://doi.org/10.1145/3395363.3397370

This is the EMI-style recompilation test (the tool later papers call
DecFuzzer). Generate a C program, compile, decompile, patch the decompiled
function back into the program, recompile, and compare the output with the
original's. It found 1,423 error-triggering inputs across four decompilers and
13 bugs in two open-source ones. It cannot be applied to swiftdc as built: the
method needs output that recompiles, and swiftdc emits pseudocode with `?`
holes, not compilable Swift. The idea that transfers is the generator half:
random well-defined source programs as fixtures, with the *source* as ground
truth, instead of hand-written reductions only.

### Bin2Wrong: a Unified Fuzzing Framework for Uncovering Semantic Errors in Binary-to-C Decompilers
Yang, Nagy. USENIX ATC 2025, pp. 1161-1179. [PG] https://www.usenix.org/conference/atc25/presentation/yang-zao

This is the "Yang et al." decompiler bug-finding work I could confirm. It
mutates source, compiler, optimization flags and executable format together as
one test case (six C compilers, three formats, 5,183 optimizations), and found
48 new bugs in seven decompilers, 30 confirmed. Its lesson for swiftdc is that
compiler options are a mutation axis. CLAUDE.md already says a fix proven at
one of -Onone, -O, -Osize is not proven at the others; Bin2Wrong says to fuzz
that axis and not enumerate three points. A cheap version: build every fixture
source under a randomized set of `swiftc` flags (`-O`, `-Osize`,
`-enforce-exclusivity`, `-cross-module-optimization`, WMO on and off, outlining
on and off) and assert the invariants below, without needing a recompilable
output.

### Evaluating the Effectiveness of Decompilers
Cao, Zhang, Liang, Chen. ISSTA 2024, pp. 491-502. [CR] https://doi.org/10.1145/3650212.3652144

Measures semantic consistency and readability of mainstream decompilers and
reports Hex-Rays at about 55% accuracy at almost every optimization level. The
number matters as context for swiftdc's own graded scores: a 36 to 52% score on
a hard graded set is not out of family for the field, and the best commercial
tool is wrong on close to half of functions under a strict equivalence check.
The paper's recommended direction is speculate, verify, correct with
recompilation as the verifier. That direction conflicts with decline-first
unless the speculation is never shown unverified, which is exactly the
position swiftdc already takes. Adopt the measurement split (consistency
scored separately from readability) and keep refusing the method.

### D-Helix: A Generic Decompiler Testing Framework Using Symbolic Differentiation
Zou, Khan, Wu, Gao, Bianchi, Tian. USENIX Security 2024, pp. 397-414. [PG]
https://www.usenix.org/conference/usenixsecurity24/presentation/zou
(code: https://github.com/purseclab/D-helix)

Recompiles each decompiled function, builds symbolic models of the original
and the recompiled function, and compares them; a tuner then toggles
decompiler heuristics to localize the rule responsible. On 2,004 binaries and
93K functions from Ghidra and angr it flagged 4,515 wrong functions, reproduced
8 known bugs, found 17 new ones and fixed 7 automatically. The recompile step
does not transfer (see above). Two parts do. First, symbolic comparison at
function level, which swiftdc could run between *its own claims* and the
machine code: each rendered `return e`, `cond: c` and call-argument expression
is a claim with a program point, and a symbolic executor over the same
instructions can check it. Second, the tuner: swiftdc's `Tools/mutate.py`
already toggles code, and pointing it at heuristics with an equivalence oracle
would localize the rule behind a WRONG row automatically.

### Fast, Fine-Grained Equivalence Checking for Neural Decompilers (codealign)
Dramko, Le Goues, Schwartz. arXiv 2501.04811, January 2025. [PG] https://arxiv.org/abs/2501.04811
No peer-reviewed venue is listed on the arXiv page.

Instead of one similarity score, codealign produces an instruction-level
alignment saying which operations in a predicted function are equivalent to
which in the reference, and scores variable names against that alignment. This
is the closest published analogue to what swiftdc needs for partial credit: a
render with `?` holes is mostly right or mostly wrong per statement, not per
function. Take the scoring shape: grade each rendered statement as proven
equal, declined, or wrong, and report the three rates separately. A decline
then costs completeness and never counts as a soundness failure.

### DecompileBench: A Comprehensive Benchmark for Evaluating Decompilers in Real-World Scenarios
Gao, Cui, Wang, Qin, Wang, Zhang, Zhang. Findings of ACL 2025. [PG] https://arxiv.org/abs/2505.11340

23,400 functions from 130 real programs, with "runtime-aware validation" of
functional correctness and an LLM judge for readability. Six LLM decompilers
beat six industrial ones on understandability and had 52.2% lower functional
correctness. C only, and its validation again needs recompilable output. Use
it as the citation for "readable and wrong", not as a benchmark to run.

### ExeBench: an ML-scale dataset of executable C functions
Armengol-Estapé, Woodruff, Brauckmann, Magalhães, O'Boyle. MAPS 2022. [CR] https://doi.org/10.1145/3520312.3534867

Functions paired with input/output examples so that a candidate can be
executed and compared. Not usable directly (C). The design is the point: a
fixture carries its own I/O vectors. swiftdc's emulator oracle
(`Fixtures/Sample/emu-oracle`, Unicorn) is the same idea one level down, and
this is the precedent for growing it: for each fixture function, record
concrete input states and the emulated exit state, then check every rendered
`return` and field write by evaluating the rendered expression on those
inputs.

### Decomperson: How Humans Decompile and What We Can Learn From It
Burk, Pagani, Kruegel, Vigna. USENIX Security 2022. [PG] https://www.usenix.org/conference/usenixsecurity22/presentation/burk

Defines "perfect decompilation" as source that compiles back to the identical
binary, and collected 35,000 submissions from over 150 people. It gives the
strictest objective oracle in the literature: byte-identical recompilation.
For Swift that oracle is not practical at whole-function level (the compiler
is not stable across versions and flags), but it is practical for the fixture
suite, where swiftdc controls compiler and flags and already has the source.

### Sound C Code Decompilation for a Subset of x86-64 Binaries (FoxDec)
Verbeek, Olivier, Ravindran. SEFM 2020, LNCS 12310, pp. 247-264. [CR] https://doi.org/10.1007/978-3-030-58768-0_14

### Formally Verified Lifting of C-Compiled x86-64 Binaries
Verbeek, Bockenek, Fu, Ravindran. PLDI 2022, pp. 934-949. [CR] https://doi.org/10.1145/3519939.3523702

These two are the nearest published neighbours of swiftdc's philosophy. The
lifter is *overapproximative*: it either produces a representation that
provably covers the binary's behaviour or it reports the proof obligations it
could not discharge (return-address integrity, calling-convention adherence,
bounded control flow). The 2022 paper states the properties as checkable
"sanity" conditions per function and exports a Hoare graph to Isabelle/HOL.
Take the framing: swiftdc's declines are informal versions of these
obligations. Naming them (return address not overwritten, callee-saved
registers restored, stack pointer restored, no write through an unresolved
pointer into the frame) and recording which one failed, as a probe decline
reason, turns "rendered `?`" into "declined because obligation X failed",
which is what the Diagnostics priority asks for. x86-64 and C only; none of
the artefacts transfer.

### DeCompCert: A Verified Decompiler for CompCert-Generated AArch64
arXiv 2611.18055, November 2026. [PG] https://arxiv.org/abs/2611.18055
(Preprint. I confirmed the title and abstract; I did not record the author
list, so read it off the page before citing.)

A Rocq-verified decompiler for AArch64 assembly that CompCert produced, in
nine stages mixing direct verification with translation validation. It
reconstructs and recompiles all 3,173 eligible contexts from about 2.16M lines
of C, given exact function and call signatures. It is AArch64, which is rare
in this literature. It does not apply to Swift binaries: it relies on knowing
the exact compiler and its verified passes, and LLVM is neither. What it shows
is where the boundary of "provable decompilation" currently sits: one known
compiler, signatures supplied. That is a fair thing to cite when explaining
why swiftdc declines.

---

## 2. Control-flow structuring and switch recovery

### Native x86 Decompilation Using Semantics-Preserving Structural Analysis and Iterative Control-Flow Structuring (Phoenix)
Schwartz, Lee, Woo, Brumley. USENIX Security 2013, pp. 353-368. [PG]
https://www.usenix.org/conference/usenixsecurity13/technical-sessions/presentation/schwartz

Phoenix makes two points. Structuring must be semantics-preserving, and a
structural-analysis schema that does not match should not abort the whole
function: remove one edge, emit a goto for it, and continue ("iterative
refinement"). On 107 coreutils programs it recovered far more structure than
prior algorithms. For swiftdc the second point is the concrete one. A
structurer that hits an unmatched region should degrade that region only, and
the degraded form (goto to a labelled block) is still a true statement about
the binary. That is a decline that keeps soundness, and it matches the
"multi-exit loop rendered honestly" result already recorded in
`goto-structuring.md`. The paper's correctness metric (do coreutils tests pass
after recompilation) does not transfer.

### No More Gotos: Decompilation Using Pattern-Independent Control-Flow Structuring and Semantics-Preserving Transformations (DREAM)
Yakdan, Eschweiler, Gerhards-Padilla, Smith. NDSS 2015. [CR] https://doi.org/10.14722/ndss.2015.23185

DREAM structures any region with a single entry by computing, for each node,
the *reaching condition* from the region head and emitting nodes guarded by
those conditions, then simplifying; cyclic regions are first transformed to
single-entry single-successor form (mechanism from the paper's method, not
rechecked here). It is goto-free by construction. The reaching-condition idea
is directly usable in a decline-first tool, with one caveat. A reaching
condition is a boolean formula over branch conditions, and swiftdc declines
some branch conditions to `?`. A formula with an unknown atom cannot be
simplified or negated safely, so any region whose reaching conditions mention
a declined branch must fall back to Phoenix-style gotos. Adopt DREAM's
condition-based structuring only for regions where every branch fact is
proven, and say so in the render. The loop transformations that add a
synthetic state variable should not be adopted: they introduce a variable the
binary does not have.

### Helping Johnny to Analyze Malware: A Usability-Optimized Decompiler and Malware Analysis User Study (DREAM++)
Yakdan, Dechand, Gerhards-Padilla, Smith. IEEE S&P 2016, pp. 158-177. [CR] https://doi.org/10.1109/SP.2016.18

Adds readability transformations to DREAM and runs a user study (21 students,
9 professional analysts, 6 malware tasks) against Hex-Rays. Analysts solved
more tasks with DREAM++. It is the standard evidence that structure and naming
transformations change task success, not only taste. For swiftdc the takeaway
is the evaluation: a small task-based study (answer a question about a
function, timed, graded) is the only published way to measure whether a
reconstruction-quality change helped, and reconstruction quality is the last
priority. Low urgency.

### A Comb for Decompiled C Code
Gussoni, Di Federico, Fezzardi, Agosta. ASIA CCS 2020, pp. 637-651. [CR] https://doi.org/10.1145/3320269.3384766
Venue check: the task brief said AsiaCCS 2020 and that is correct (15th ACM
Asia Conference on Computer and Communications Security, October 2020).

rev.ng's "combing" makes the CFG structured by *duplicating* code until every
region is a clean diamond or loop, then matching, and measures the result by
cyclomatic complexity. Honest negative for swiftdc: duplication prints the
same instruction range more than once. In a tool whose reader is meant to
trust output without checking the listing, a statement rendered twice reads as
two events, and any address annotation then maps many to one. Do not adopt
duplication as a default. One narrow use is safe: duplicating a block that is
a single `return` or a single tail call, which several compilers themselves
merged (tail merging), and marking it as shared.

### Ahoy SAILR! There is No Need to DREAM of C: A Compiler-Aware Structuring Algorithm for Binary Decompilation
Basque, Bajaj, Gibbs, O'Kain, Miao, Bao, Doupé, Shoshitaishvili, Wang.
USENIX Security 2024, pp. 361-378. [PG] https://www.usenix.org/conference/usenixsecurity24/presentation/basque
(evaluation code: https://github.com/mahaloz/sailr-eval)

Already cited once in `decompiler-comparison.md`. The claim is that gotos in
decompiled output are mostly caused by compiler optimizations that the
structurer does not undo, at every optimization level (17% of spurious gotos
even unoptimized), and that the right target is structure close to the source,
not zero gotos. SAILR inverts specific GCC transformations before structuring
and introduces a graph-edit-distance metric between source and decompiled
control flow. Two things to take. First, the metric: swiftdc has the source
for every fixture, so a control-flow edit distance between the source CFG
(from SIL or the AST) and the structured render gives the oracle that
"structuring: 36%" currently lacks. Second, the method, retargeted: Swift goes
through LLVM, so the transformations to invert are LLVM's (jump threading,
tail merging, SimplifyCFG's switch-to-lookup-table and switch-to-compare
chains, loop rotation) plus Swift-specific outlining. Each inversion must be
semantics-preserving and proven on the CFG, or it is a guess. SAILR's
deoptimizations are stated as CFG rewrites with preconditions, which fits.

### A Jump-Table-Agnostic Switch Recovery on ASTs
Enders, Behner, Padilla (Fraunhofer FKIE). ICSME 2025, Research Papers Track. [PG]
https://conf.researchr.org/details/icsme-2025/icsme-2025-papers/13/A-Jump-Table-Agnostic-Switch-Recovery-on-ASTs

Recovers switches after structuring by finding clusters of comparisons of the
same expression against different constants in the AST, with no dependence on
whether the compiler emitted a jump table. On coreutils 9.3 it recovers more
than twice as many switches as Ghidra and Hex-Rays. This is the most directly
applicable recent paper for swiftdc's weakest graded area. Swift enum switches
are lowered to jump tables, to compare chains, to range checks plus a bit
test, or to a lookup table, depending on density and `-Osize`. A recovery that
works from proven branch conditions (`cond:` facts) covers all of those with
one mechanism and inherits the soundness of the conditions: the switch is a
re-presentation of already-proven comparisons on one value, so it can be
rendered only when every arm's condition is a proven fact about the same
tracked value. swiftdc already has `EnumCaseIndex` to name the constants.

### Recovery of Jump Table Case Statements from Binary Code
Cifuentes, Van Emmerik. IWPC 1999, pp. 192-199 [CR] https://doi.org/10.1109/WPC.1999.777758;
journal version Science of Computer Programming 40(2-3), 2001, pp. 171-188 [CR]
https://doi.org/10.1016/S0167-6423(01)00014-4

The original technique: backward slice from the indirect jump, substitute
expressions until the target has a normal form (table base plus scaled index,
or offset table plus base), and read the bound from the dominating comparison.
Machine and compiler independent, tested on SPARC and Pentium. The decline
rule comes for free: if the slice does not reach a normal form, or no bounding
comparison dominates the jump, there is no switch. swiftdc's `JumpTables.swift`
should be checked against the normal forms listed in the paper, and the arm64
forms added (`adr`/`adrp` base, `ldrb`/`ldrh`/`ldrsw` entry width, entries
relative to the table or to an anchor label, `br`).

### Binary Code Is Not Easy
Meng, Miller. ISSTA 2016, pp. 24-35. [CR] https://doi.org/10.1145/2931037.2931047

Catalogues the constructs that break CFG construction (non-returning calls,
tail calls, functions sharing code, jump tables) and gives a jump-table model
based on slicing plus a symbolic form of the target, with a check on the
index bound. Its most useful contribution for swiftdc is the list of failure
modes and their effect: a missed bound over-approximates the table and adds
false edges into data or into a neighbouring function; a missed non-returning
call adds a false fall-through edge. Both are soundness defects by swiftdc's
definition. Adopt as tests: for every recovered table, assert each target is
an instruction boundary inside the function, the table does not overlap
another table or code, and the entry count equals the proven bound. For
non-returning callees, `swift_unexpectedError`, `fatalError` lowering, `brk`
traps and `__stack_chk_fail` are the Swift list.

### What I did not find
There is no dedicated peer-reviewed paper on jump-table recovery in angr or in
Ghidra. angr's approach is described inside the S&P 2016 SoK (section 4) and
in its source; Ghidra's is in its source, which the project already read.

---

## 3. Type, variable and layout recovery

### TIE: Principled Reverse Engineering of Types in Binary Programs
Lee, Avgerinos, Brumley. NDSS 2011. [PG] https://www.ndss-symposium.org/wp-content/uploads/2017/09/lee.pdf
(author copy: https://users.ece.cmu.edu/~aavgerin/papers/tie-ndss-2011.pdf)

TIE generates subtype constraints from instruction usage and solves them over
a type lattice, reporting for each variable an *interval* (upper and lower
bound) and not a single type. It introduced two measures: conservativeness
(does the interval contain the true type) and distance (how wide it is). Both
transfer directly. `phase1-type-lattice.md` already has a lattice with a meet;
TIE supplies the evaluation that the project says it lacks. With fixtures
compiled with debug info, the DWARF type is the ground truth, the render is
conservative if the true type is at or below the rendered one, and `?` is the
top element with maximum distance. That gives swiftdc a soundness number
(conservativeness must be 100%) and a completeness number (distance) for
types.

### Polymorphic Type Inference for Machine Code (Retypd)
Noonan, Loginov, Cok. PLDI 2016, pp. 27-41. [CR] https://doi.org/10.1145/2908080.2908119

Subtype constraints over *derived type variables* (`x.load.σ32@4`: the 32-bit
field at offset 4 of what x points to), solved per call-graph SCC with
polymorphic procedure summaries, recursive types, and contravariant pointer
stores, without needing points-to information. The derived-type-variable
notation is the takeaway for the 41% stack and aggregate layout gap: it lets
an analysis accumulate *evidence about a layout* (this base register was read
at +8 as 64 bits and written at +16 as 8 bits) separately from *deciding* the
layout. swiftdc can store those capabilities as facts and render a field only
when the metadata (`FieldMap`) agrees with every observed access, declining
when they conflict. Full Retypd solving is heavier than swiftdc needs, because
Swift metadata already supplies most nominal layouts.

### BinSub: The Simple Essence of Polymorphic Type Inference for Machine Code
Smith. SAS 2024, LNCS, pp. 425-450. [CR] https://doi.org/10.1007/978-3-031-74776-2_17 (arXiv 2409.01841)

Recasts Retypd's system as algebraic subtyping, implemented in angr, with
similar precision and a 63x average runtime improvement over 1,568 functions.
If swiftdc ever needs constraint-based inference for the non-metadata cases
(closure contexts, boxes, tuples in stack slots, outlined copies), this is the
formulation to implement, since it is the simple one and has a formal
soundness argument. Until then it is reference only.

### OSPREY: Recovery of Variable and Data Structure via Probabilistic Analysis for Stripped Binary
Zhang, Ye, You, Tao, Lee, Kwon, Aafer, Zhang. IEEE S&P 2021, pp. 813-832. [CR] https://doi.org/10.1109/SP40001.2021.00051

Assigns each abstract memory location random variables for its possible types
and structural roles and resolves them by probabilistic inference over many
weak hints. It beats Ghidra and IDA on tree difference of recovered
structures. Honest negative: the output is a most-likely layout, which is a
guess by construction, so the inference cannot feed swiftdc's render. The hint
catalogue is still worth reading, because each hint is a deterministic
observation (two accesses share a base, a region is copied as a unit, a loop
strides by a constant). swiftdc can use the same observations as *necessary
conditions* that veto a metadata-derived layout, never as sufficient ones.

### TRex: Practical Type Reconstruction for Binary Code
Bosamiya, Woo, Parno. USENIX Security 2025, pp. 6897-6915. [PG]
https://www.usenix.org/conference/usenixsecurity25/presentation/bosamiya
(artifact: https://zenodo.org/records/16755808)

TRex is deductive and starts from the position that the original source types
cannot be recovered, so the goal is types that capture the observed behaviour.
It improves on Ghidra's type quality on 123 of 125 binaries and beats a
learned baseline. This is the closest stance to swiftdc's in the type
literature and worth citing for it. The practical point is the separation
between *structural* types (sizes, offsets, pointer-to relationships that the
code proves) and *nominal* ones (the name the programmer used). swiftdc has an
advantage TRex does not: Swift metadata gives nominal types for free. So the
design that follows is structural inference from code, nominal labels from
metadata, and a render only where they agree. The abstract does not define the
quality metric; read the paper's evaluation section before copying it.

### DIVINE: DIscovering Variables IN Executables
Balakrishnan, Reps. VMCAI 2007, LNCS 4349, pp. 1-28. [PG, DOI confirmed in search] https://doi.org/10.1007/978-3-540-69738-1_1

Iterates value-set analysis with aggregate structure identification (ASI): VSA
gives the addresses each instruction may touch, ASI splits memory regions into
the smallest pieces consistent with every access, and the finer variables feed
the next VSA round. It recovered 88% of locals and 89% of heap object fields
against 83% and 0% for the earlier semi-naive approach. This is the reference
algorithm for the stack-frame gap. ASI's rule is conservative by design: a
region is split only where an access proves a boundary, and an access of
unknown extent merges everything it might touch. swiftdc's stack-slot model
should take two things from it: slot boundaries come from the union of all
accesses in the function (not from each access alone), and an escaping address
(`add x0, sp, #off` passed to a call) invalidates the slots it may reach from
that offset to the next proven boundary, or to the frame end if none is
proven.

### Related structural work, verified and briefly
- **Using Logic Programming to Recover C++ Classes and Methods from Compiled
  Executables (OOAnalyzer).** Schwartz, Cohen, Duggan, Gennari, Havrilla,
  Hines. CCS 2018. [CR] https://doi.org/10.1145/3243734.3243793. Facts plus
  Prolog rules with explicit hypothesize-and-backtrack. The rule/fact split
  matches swiftdc's typed facts; the guessing step does not.
- **Recovery of Class Hierarchies and Composition Relationships from Machine
  Code.** Srinivasan, Reps. CC 2014. [CR] https://doi.org/10.1007/978-3-642-54807-9_4.
  Dynamic traces; not applicable to a static tool, listed for completeness.

---

## 4. Sound static analysis of machine code

### Analyzing Memory Accesses in x86 Executables
Balakrishnan, Reps. CC 2004, LNCS 2985, pp. 5-23. [CR] https://doi.org/10.1007/978-3-540-24723-4_2

### WYSINWYX: What You See Is Not What You eXecute
Balakrishnan, Reps. ACM TOPLAS 32(6), 2010, 84 pages. [CR] https://doi.org/10.1145/1749608.1749612

Value-set analysis: a combined numeric and pointer analysis whose abstract
value is a tuple of strided intervals, one per memory region (global, each
procedure's activation record, each allocation site). The TOPLAS article is
the full treatment, including a-locs, the handling of indirect jumps and
calls, and affine relations between registers. swiftdc's forward interpreter
is a simpler relative. Three specific things to take. The strided interval
(`stride[lo, hi]`) is the right domain for jump-table indices and loop
inductions, and it gives the table entry set directly. Region-relative values
(`sp₀ + k`) make stack-slot identity exact without knowing the stack address.
And the papers are explicit about what VSA assumes (no writes to code, the
standard calling convention holds, frames do not overlap), which is the list
of assumptions swiftdc should state and, where possible, check per function.
VSA's weak updates and widening lose precision fast on real code, and angr's
SoK reports the same. swiftdc does not need whole-program VSA; per-function
with declared assumptions is enough.

### Jakstab: A Static Analysis Platform for Binaries
Kinder, Veith. CAV 2008, LNCS 5123, pp. 423-427. [CR] https://doi.org/10.1007/978-3-540-70545-1_40

### An Abstract Interpretation-Based Framework for Control Flow Reconstruction from Binaries
Kinder, Zuleger, Veith. VMCAI 2009, LNCS 5403, pp. 214-228. [CR] https://doi.org/10.1007/978-3-540-93900-9_19

The 2009 paper is the theory: control-flow reconstruction and data-flow
analysis are one fixpoint, parameterized by an abstract domain, and the result
is the most precise sound over-approximation of the CFG for that domain. An
indirect branch whose target the domain cannot bound resolves to "unknown",
and the paper is precise about what that does to soundness. This is the formal
statement of swiftdc's empty-result and bound rules. The concrete adoption is
the *unresolved-edge marker*: a function containing an indirect branch with an
unbounded target has an incomplete CFG, and every analysis result downstream
of that branch (dominators, post-dominators, liveness, structuring) is
conditional on it. swiftdc should carry that as a per-function fact and have
the structurer refuse to claim a region closed when it contains such a branch.

### BAP: A Binary Analysis Platform
Brumley, Jager, Avgerinos, Schwartz. CAV 2011, LNCS 6806, pp. 463-469. [CR] https://doi.org/10.1007/978-3-642-22110-1_37

A tool paper. The contribution that matters here is the IL design rule: every
side effect of an instruction, flags included, is explicit in the IL, so no
analysis has to know an instruction's implicit behaviour. swiftdc reads flags
"from the last instruction that set them" using Capstone's `updatesFlags`,
which is the same rule applied by hand. No change needed; cite as precedent.

### SoK: (State of) The Art of War: Offensive Techniques in Binary Analysis
Shoshitaishvili, Wang, Salls, Stephens, Polino, Dutcher, Grosen, Feng, Hauser, Kruegel, Vigna.
IEEE S&P 2016, pp. 138-157. [CR] https://doi.org/10.1109/SP.2016.17

The angr paper. It describes CFG recovery in two forms (fast, heuristic; and
accurate, by forced and symbolic execution), VSA, and symbolic execution, and
measures them on the DARPA CGC binaries. Its candid result is the trade-off
table: the precise techniques do not scale and the scalable ones are not
sound. For swiftdc the practical use of angr is as a tool, not a design: angr
has an AArch64 lifter (VEX) and a symbolic executor, so it can serve as the
function-level equivalence oracle in the D-Helix style, run offline over
fixtures.

### B2R2: Building an Efficient Front-End for Binary Analysis
Jung, Kim, Han, Choi, Cha. NDSS Workshop on Binary Analysis Research (BAR) 2019. [PG]
https://softsec.kaist.ac.kr/~sangkilc/papers/jung-bar19.pdf (listing: https://ndss-symposium.org/ndss-paper/auto-draft-33)

A workshop paper, not the main NDSS track. It is about front-end speed: fast
parallel lifting and an IR designed for cheap evaluation. Low relevance.
swiftdc's decode cost is Capstone's, and its measured problems are not in the
front end. Listed because the brief asked.

### ISA Semantics for ARMv8-A, RISC-V, and CHERI-MIPS (Sail)
Armstrong, Bauereiss, Campbell, Reid, Gray, Norton, Mundkur, Wassell, French, Pulte, Flur, Stark, Krishnaswami, Sewell.
POPL 2019, PACMPL 3(POPL), article 71. [CR] https://doi.org/10.1145/3290384

### Trustworthy Specifications of ARM v8-A and v8-M System Level Architecture
Reid. FMCAD 2016, pp. 161-168. [CR] https://doi.org/10.1109/FMCAD.2016.7886675

Arm publishes a machine-readable specification in ASL, validated against
Arm's own conformance suite (Reid 2016). The Sail ARMv8-A model is translated
mechanically from it and is complete enough to boot Linux. This is the
authoritative instruction semantics for AArch64, and it is free. It is the
answer to "no oracle for instruction semantics". The Sail model generates a C
emulator, so a per-instruction differential test is direct: for each
instruction form swiftdc's `ValueTracer` models, generate random register
states, step the Sail (or ASLp) semantics, and assert swiftdc's abstract
transfer function contains the concrete result. An instruction swiftdc models
wrongly is then found without a fixture.

### Lift-off: Trustworthy ARMv8 Semantics from Formal Specifications (ASLp)
Lam, Coughlin. FMCAD 2023, pp. 274-283. [PG] https://repositum.tuwien.at/handle/20.500.12708/188857
(DOI as listed there: 10.34727/2023/isbn.978-3-85448-060-0_36. Crossref did not return this DOI, so use the repository URL.)

ASLp partially evaluates Arm's ASL for a given opcode and emits a small
straight-line semantics over bitvector primitives. The authors used it to find
bugs in the Remill and RetDec lifters. It won FMCAD 2023 best paper. This is
the most practical form of the oracle for swiftdc: per-opcode, no system
state, bitvector operations that map to an SMT solver or a tiny evaluator.
Use it to check the tracer's handling of exactly the instructions that have
bitten the project (writeback addressing, `ccmp`/`csel` families, flag-setting
variants, bitfield moves, `ldp`/`stp` pairs).

### Translation Validation for LLVM's AArch64 Backend (arm-tv)
Berger, Briles, Boushehrinejad Moradi, Coughlin, Lam, Lopes, Mada, Tirpankar, Regehr.
OOPSLA 2025, PACMPL. [CR] https://doi.org/10.1145/3763147

Lifts LLVM's AArch64 output back to LLVM IR with an ASL-derived lifter and
checks it against the pre-backend IR with Alive2, finding 45 bugs in the
backend. This is a working, published pipeline for "machine code refines IR"
on the exact backend Swift uses. For fixtures, swiftdc can get the LLVM IR
(`swiftc -emit-ir`) and the binary from the same build. arm-tv then shows that
per-function equivalence between AArch64 and a higher-level form is tractable
with bounded SMT. The realistic adoption is narrower than running arm-tv:
reuse its lifter to turn a fixture function into IR, and compare swiftdc's
rendered expressions against that IR symbolically.

### Isla, and Islaris: Verification of Machine Code Against Authoritative ISA Semantics
Isla: Armstrong, Campbell, Simner, Pulte, Sewell. CAV 2021, pp. 303-316. [CR] https://doi.org/10.1007/978-3-030-81685-8_14
Islaris: Sammler, Hammond, Lepigre, Campbell, Pichon-Pharabod, Dreyer, Garg, Sewell. PLDI 2022. [CR] https://doi.org/10.1145/3519939.3523434

Isla symbolically executes the Sail Arm model for an opcode and returns SMT
traces; Islaris builds a separation logic in Coq/Iris on those traces and
verifies machine code. Islaris is interactive proof and far too heavy for a
decompiler's test suite. Isla alone is the alternative to ASLp for getting
per-opcode symbolic semantics from the authoritative model. Prefer ASLp for
simplicity; note Isla as the fallback when system-register behaviour matters
(pointer authentication, which arm64e Swift binaries use).

### Disassembly ground truth
- **An In-Depth Analysis of Disassembly on Full-Scale x86/x64 Binaries.**
  Andriesse, Chen, van der Veen, Slowinska, Bos. USENIX Security 2016,
  pp. 583-600. [PG] https://www.usenix.org/conference/usenixsecurity16/technical-sessions/presentation/andriesse
- **SoK: All You Ever Wanted to Know About x86/x64 Binary Disassembly But
  Were Afraid to Ask.** Pang, Yu, Chen, Koskinen, Portokalidis, Mao, Xu.
  IEEE S&P 2021, pp. 833-851. [CR] https://doi.org/10.1109/SP40001.2021.00012

Both are x86 and both measure disassemblers against compiler-emitted ground
truth. arm64's fixed-width encoding removes the instruction-boundary problem,
so the findings on overlapping code and inline data mostly do not apply. The
method does: get function starts, jump tables and non-returning calls from the
compiler (for Swift, `-emit-assembly`, the linker map and `LC_FUNCTION_STARTS`)
and score the tool against that. The S&P SoK's distinction between algorithms
and heuristics inside each tool is the useful vocabulary for swiftdc's own
audit: every segmentation and naming step should be labelled one or the other.

### iOS and Swift binary analysis
I found no peer-reviewed paper on decompiling Swift or on recovering Swift
semantics from metadata. The nearest is **liOS: Lifting iOS apps for fun and
profit**, Schütte and Titze, arXiv 2003.12901 (2020) [PG]
https://arxiv.org/abs/2003.12901, a static analysis framework that models the
Objective-C and Swift runtimes for vulnerability queries. It is a preprint
with no venue on its arXiv page and its focus is taint queries, not
reconstruction. So swiftdc has no academic baseline in its own niche. That is
a finding, and it means the oracles have to be built from the compiler side.

---

## 5. Naming for stripped binaries

All of the systems in this section are statistical. Each predicts the name or
type a programmer *probably* used, from a training distribution. None can be a
proof source: a predicted name carries no evidence that the binary has that
meaning, and a confident wrong name is the exact failure swiftdc exists to
avoid. Reported accuracies also drop on functions not seen in training.

| Paper | Venue, check, URL | Headline number |
|---|---|---|
| **Debin: Predicting Debug Information in Stripped Binaries.** He, Ivanov, Tsankov, Raychev, Vechev | CCS 2018 [CR] https://doi.org/10.1145/3243734.3243866 | not rechecked here |
| **DIRE: A Neural Approach to Decompiled Identifier Naming.** Lacomis, Yin, Schwartz, Allamanis, Le Goues, Neubig, Vasilescu | ASE 2019, pp. 628-639 [CR] https://doi.org/10.1109/ASE.2019.00064 | original name up to 74.3% |
| **Neural Reverse Engineering of Stripped Binaries using Augmented Control Flow Graphs (Nero).** David, Alon, Yahav | OOPSLA 2020, PACMPL 4 [CR] https://doi.org/10.1145/3428293 | function names from call-site sequences |
| **Augmenting Decompiler Output with Learned Variable Names and Types (DIRTY).** Chen, Lacomis, Schwartz, Le Goues, Neubig, Vasilescu | USENIX Security 2022 [PG] https://www.usenix.org/conference/usenixsecurity22/presentation/chen-qibin | names 66.4%, types up to 75.8% |
| **SymLM: Predicting Function Names in Stripped Binaries via Context-Sensitive Execution-Aware Code Embeddings.** Jin, Pei, Won, Lin | CCS 2022, pp. 1631-1645 [CR] https://doi.org/10.1145/3548606.3560612 | not rechecked here |
| **XFL: Naming Functions in Binaries with Extreme Multi-label Learning.** Patrick-Evans, Dannehl, Kinder | IEEE S&P 2023, pp. 2375-2390 [CR] https://doi.org/10.1109/SP46215.2023.10179439 | 83.5% precision on name tokens, 10,047 Debian binaries |
| **"Len or index or count, anything but v1": Predicting Variable Names in Decompilation Output with Transfer Learning (VarBERT).** Pal, Bajaj, Banerjee, Dutcher, Nakamura, Basque, Gupta, Sawant, Anantheswaran, Shoshitaishvili, Doupé, Baral, Wang | IEEE S&P 2024, pp. 4069-4087 [CR] https://doi.org/10.1109/SP54263.2024.00152 | 54.43% (IDA) and 54.49% (Ghidra) at O2; reports DIRE and DIRTY generalize poorly to unseen functions |

The DIRTY author list beyond the first author comes from the project's own
citation, not from a page I fetched; confirm on the USENIX page.

What a decline-first tool can still do with them:

1. **A separate suggestion channel.** If names are ever offered, they go in a
   distinct output (a sidecar file or a `--suggest` view), typographically
   unlike proven names, each with its model and score, and never in the
   default render or in JSON fields that hold proven names. The DREAM++ and
   VarBERT user-facing results say suggested names help readers; nothing says
   they are right.
2. **A yardstick for metadata naming.** swiftdc's names come from symbols,
   metadata and reflection, so they are exact where present. The learned-naming
   literature gives the measure for coverage: on a fixture built with and
   without stripping, what fraction of locals and fields does swiftdc name at
   all, and of those, how many exactly match. Exact-match rate must be 100%;
   coverage is the number to grow.
3. **Honest negative on applicability.** Every model above was trained on C
   from GitHub decompiled by Hex-Rays or Ghidra. None was trained on Swift,
   Swift's mangled names carry far more structure than C identifiers, and
   swiftdc's input is not Hex-Rays output. Using any of them would need a new
   corpus and retraining. That is a research project with no soundness payoff.
   I recommend not building it.

XFL's observation that most function names occur exactly once is worth
keeping in mind: it is why name prediction plateaus, and why Swift's metadata
route is the better one.

---

## 6. LLM-based decompilation and its reliability

### LLM4Decompile: Decompiling Binary Code with Large Language Models
Tan, Luo, Li, Zhang. EMNLP 2024, pp. 3473-3487. [CR] https://doi.org/10.18653/v1/2024.emnlp-main.203 (arXiv 2403.05286)

Fine-tuned models that map assembly to C (End) or refine Ghidra output (Ref).
The metric is *re-executability*: the output compiles and passes the
benchmark's tests. The 6.7B End model reaches 45.4% on HumanEval-Decompile and
18.0% on ExeBench; Ref adds about 16 points. Read the other way, more than
half of outputs on small self-contained functions, and more than four in five
on real-project functions, do not even pass the shipped tests. These figures
come from the arXiv abstract across versions; the proceedings tables were not
rechecked.

### DeGPT: Optimizing Decompiler Output with LLM
Hu, Liang, Chen. NDSS 2024. [CR] https://doi.org/10.14722/ndss.2024.24401

Uses an LLM in three roles (referee, advisor, operator) to rename, simplify
and comment Ghidra output, and reports a 24.4% reduction in cognitive burden.
The part worth noting is that the authors did not trust the model: a check
step (micro snippet semantic calculation, per the paper's method, not
rechecked here) tests that each rewrite preserves the function's behaviour on
sampled inputs before accepting it. That is testing, not proof, so it bounds
the error and does not remove it.

### ReSym: Harnessing LLMs to Recover Variable and Data Structure Symbols from Stripped Binaries
Xie, Zhang, Jiang, Xu, Tan, Zhang. CCS 2024, pp. 4554-4568. [CR] https://doi.org/10.1145/3658644.3670340

LLM predictions of names, types and field layouts per function, then a
Prolog-style program-analysis pass that aggregates and cross-checks them
across functions. Structure recovery precision is 72.9% (from the search
summary of the paper). The architecture (statistical proposals, deterministic
filter) is the right shape, and the number shows the filter still passes more
than a quarter wrong.

### When LLM Decompilers Recompile More and Preserve Less
Liu, Raff, Micinski. arXiv 2609.05370, September 2026. [PG] https://arxiv.org/abs/2609.05370 (preprint)

The most direct measurement of the failure swiftdc is built to avoid. Eight
systems in nine configurations on 300 GitHub library functions and 287
CVE-grounded functions. Of candidates that pass every shipped test, 4.9%
still diverge from the original on a wider input corpus, and 13% for one
system. The strongest LLM refinement raises Ghidra's build rate from 75% to
90% while the matched rate falls from 74% to 62%. About a tenth of disclosed
vulnerabilities disappear from the output with no visible sign. The paper's
framing matches swiftdc's: traditional decompilers expose what they could not
resolve as placeholders, and LLM output hides it. Cite this for the claim that
a passing test suite is not equivalence, and take its method: evaluate on
inputs beyond the shipped tests.

### DecompileBench (section 1) adds the aggregate: LLM methods read better and have 52.2% lower functional correctness than industrial decompilers.

### Position for swiftdc
An LLM cannot be a source of rendered facts, for the same reason as section 5,
with measured wrong-but-plausible rates between roughly 5% (after passing
tests) and well over 50% (raw). Two uses stay compatible with decline-first.
One is as a proposer whose every proposal must be discharged by the existing
analysis or by an equivalence oracle before it is shown, in which case the
LLM only saves search time and the soundness argument does not mention it. The
other is offline: generating fixture source programs that exercise a named
lowering, which a human then reviews. No LLM paper I found evaluates Swift.

---

## Could not verify, or corrected

- **"Yang et al. on finding decompiler bugs"**: the brief gave no title. The
  work I could confirm is Bin2Wrong (Yang and Nagy, USENIX ATC 2025). If a
  different Yang paper was meant, it is not covered.
- **Cornucopia** (a decompiler fuzzer Bin2Wrong compares against): I saw it
  named only in Bin2Wrong's abstract and did not confirm its own citation.
  Not cited as a source.
- **"A Memorization Floor for LLM Refinement of Decompiled Code"** (arXiv
  2609.17236) and **"SoK: Are LLMs Reliable at Source Code Recovery?"** (arXiv
  2610.11556): both appeared in search results. The second resolves and its
  abstract describes a taxonomy and seven metrics, but I could not get its
  results, so it is not used. The first I could not open at all.
- **Necula's translation validation paper**: named in a search summary as the
  foundation for equivalence checking of compiler output. Not verified here
  and not cited.
- **Jump-table recovery in angr and Ghidra**: no dedicated paper found; see
  the end of section 2.
- **arXiv 2509.14646**: a search result suggested this was the switch-recovery
  paper. It is not. It is "ALT4Decompile", an LLM loop-structure paper. The
  switch paper is the ICSME 2025 one, cited from the conference page.
- **Lift-off DOI**: listed by the TU Wien repository but not returned by
  Crossref. The repository URL is given instead.
- **TIE**: NDSS 2011 has no DOI; the NDSS-hosted PDF is given. Page numbers
  (251-268) appear only in later citations and are omitted above.
- **Phoenix author order**: USENIX's BibTeX lists Brumley first; the paper
  itself lists Schwartz, Lee, Woo, Brumley. The paper's order is used.
- **Semantic equivalence of decompiler output by emulation**: I found no
  paper that checks a *non-recompilable* decompiler's output against the
  binary. Every published checker (Liu and Wang, D-Helix, Bin2Wrong,
  DecompileBench, LLM4Decompile) recompiles. swiftdc's case, pseudocode with
  holes checked claim by claim, appears to be unpublished territory;
  codealign is the nearest in spirit.

## What does not apply, in one place

- Recompilation-based testing as published: swiftdc's output does not compile.
- Goto elimination as a goal (DREAM's synthetic variables, rev.ng's
  duplication): both add things the binary does not contain.
- Probabilistic layout recovery (OSPREY) and all learned naming and LLM
  output as render sources: guesses by construction.
- x86 disassembly-boundary research: arm64 is fixed width.
- Front-end speed work (B2R2): not where swiftdc's measured problems are.
- Interactive machine-code verification (Islaris): too heavy for a test
  suite; the underlying semantics (Sail, ASLp) are what to use.

---

## Summary table

| Gap area | Most applicable sources | The specific thing to adopt |
|---|---|---|
| Switch recovery (part of the 36%) | Enders, Behner, Padilla (ICSME 2025); Cifuentes and Van Emmerik (IWPC 1999 / SCP 2001); Meng and Miller (ISSTA 2016) | Recover switches from clusters of proven `cond:` facts on one tracked value, independent of jump tables. Check `JumpTables.swift` against the published normal forms plus arm64 entry widths. Assert per table: every target is in the function, entry count equals the proven bound, no overlap. |
| Structuring (rest of the 36%) | SAILR (USENIX Sec 2024); Phoenix (USENIX Sec 2013); DREAM (NDSS 2015) | Score structure by control-flow edit distance against the fixture's source CFG. Invert named LLVM transformations (tail merge, jump threading, loop rotation) as CFG rewrites with proven preconditions. Use reaching-condition structuring only where every branch fact is proven; fall back to a labelled goto for the one unmatched region. |
| Stack frame and aggregate layout (41%) | DIVINE (VMCAI 2007); Retypd (PLDI 2016); TRex (USENIX Sec 2025) | Derive slot boundaries from the union of all accesses (ASI), with escaped addresses invalidating to the next proven boundary. Record access capabilities (`base.load.σN@k`) as facts. Render a field only when metadata layout and every observed access agree. |
| Types with no oracle | TIE (NDSS 2011); TRex; BinSub (SAS 2024) | Use DWARF from debug-info fixture builds as ground truth and report TIE's two numbers: conservativeness (must be 100%) and distance (`?` is maximum). |
| Collections and Swift behaviour (37-52%), no equivalence oracle | arm-tv (OOPSLA 2025); D-Helix (USENIX Sec 2024); ExeBench (MAPS 2022); Liu, Raff, Micinski (arXiv 2609.05370) | Check each rendered claim (`return e`, condition, argument, field write) against the machine code: concretely by evaluating it on recorded emulator input/exit states, symbolically by comparing with the function lifted by an ASL-derived lifter. Test on inputs beyond the hand-picked ones. |
| Instruction semantics with no oracle | ASLp / Lift-off (FMCAD 2023); Sail ARMv8-A (POPL 2019); Reid (FMCAD 2016) | Differential-test `ValueTracer`'s transfer function per opcode against Arm's ASL-derived semantics on random states: the abstract result must contain the concrete one. |
| Soundness accounting and diagnostics | Kinder, Zuleger, Veith (VMCAI 2009); Verbeek et al. (PLDI 2022); Balakrishnan and Reps (TOPLAS 2010) | Name the per-function obligations (return address intact, callee-saved restored, sp restored, no unresolved indirect branch, no unbounded frame write). Record the failed one as the decline reason. Mark a CFG with an unresolved indirect branch as incomplete and stop the structurer from closing regions over it. |
| Measuring correctness overall | Dramko et al. (USENIX Sec 2024); codealign (arXiv 2501.04811); Cao et al. (ISSTA 2024); Bin2Wrong (USENIX ATC 2025) | Tag every WRONG row in the Ghidra-comparison scores with a taxonomy code, extended for Swift. Score per statement as proven, declined or wrong. Randomize `swiftc` flags over fixture sources as a mutation axis. |
| Naming | VarBERT (S&P 2024); DIRTY (USENIX Sec 2022); XFL (S&P 2023) | Do not use as a name source. Borrow the metric: exact-match rate (must be 100%) and coverage of metadata-derived names on stripped versus unstripped fixture builds. Any suggestions go in a separately labelled channel. |
| LLM assistance | Liu, Raff, Micinski (arXiv 2609.05370); DecompileBench (ACL Findings 2025); ReSym (CCS 2024) | Do not render LLM output. Cite the measured rates (4.9% divergence overall (13% for one system) after passing tests; 52.2% lower functional correctness) as the reason. If used at all, only as a proposer whose output the existing analysis must prove. |

---

# Part 2: Swift and Objective-C sources


Written 2026-12-11. Local compiler checkout: the Swift checkout at `1b7bd8eaf46` (2026-09-07).

How each item was checked:

- **local**: the file was listed and the cited lines were read in the Swift checkout.
- **read**: the page was fetched and its content read on 2026-12-11.
- **resolves**: the URL returned HTTP 200 and the page title matched; the body was not read in full.
- **Crossref**: title, authors, venue and year came from `api.crossref.org`. ACM's own pages return 403 to scripts, so the DOI link itself was not opened.

Anything weaker than that is in "Could not verify" near the end. swiftdc's three research docs (`decompiler-comparison.md`, `ghidra-comparison-2026-11-13.md`, `compiler-source-read-2026-11-13.md`) already cover Ghidra's decompiler core, Malimite, LittleSwift and a 30-area compiler read. This file does not repeat them; it points at them where they overlap.

Two paths in the brief are stale in this checkout. `docs/ARCOptimization.md` is now `docs/SIL/ARCOptimization.md`. `include/swift/Reflection/Records.h` is now `include/swift/RemoteInspection/Records.h`.

---

## 1. Naming stripped Swift code from metadata that survives stripping

### 1.1 What the ABI keeps, with the file that defines it

All paths are under the Swift checkout (local).

| Record | Mach-O location | Defined in | Carries a name? |
|---|---|---|---|
| Type context descriptors (struct, enum, class) | `__TEXT,__swift5_types` (and `__swift5_types2`) point into `__TEXT,__const` | `lib/IRGen/GenDecl.cpp:4716-4717`; `include/swift/ABI/Metadata.h:4117-4123` (`AccessFunctionPtr`, `Fields`); `docs/ABI/TypeMetadata.rst:346` | Type name and parent chain: yes. Also the address of the type's metadata accessor. |
| Field descriptors | `__swift5_fieldmd`, names in `__swift5_reflstr` | `include/swift/RemoteInspection/Records.h:90-91` (`MangledTypeName`, `FieldName`), `:154` (`FieldDescriptorKind`) | Stored property and enum case names and types. Absent with `-disable-reflection-metadata`; names absent with `-disable-reflection-names` (`include/swift/Option/FrontendOptions.td:749-755`). |
| Class vtable | trailing the class descriptor | `Metadata.h:596-609` (`TargetMethodDescriptor`), `:626` (`TargetVTableDescriptorHeader`); flags in `include/swift/ABI/MetadataValues.h:389-407` | **No.** Flags plus an implementation pointer. The header says `// TODO: add method types or anything else needed for reflection.` The flags give kind (Method, Init, Getter, Setter, ModifyCoroutine, ReadCoroutine), instance, dynamic, async and a ptrauth discriminator. |
| Method override table | trailing the class descriptor | `Metadata.h:727-750` (`TargetMethodOverrideDescriptor`: `Class`, `Method`, `Impl`) | Indirectly. `Method` points at the base class's method descriptor. If that descriptor has a symbol (see 1.2), the override is named. |
| Default override table | trailing the class descriptor | `Metadata.h:682-718` | Same shape, for coroutine accessor defaults. |
| Protocol descriptors | `__swift5_protos` | `GenDecl.cpp:4483`; `Metadata.h:3426-3436`; `docs/ABI/TypeMetadata.rst:427-460` | Protocol name and the space-separated **associated type names**. Requirements: no. `Metadata.h:1863-1865` reads `ProtocolRequirementFlags Flags; // TODO: name, type`. |
| Protocol requirement flags | in the protocol descriptor | `MetadataValues.h:631-648` | Kind only: BaseProtocol, Method, Init, Getter, Setter, ReadCoroutine, ModifyCoroutine, AssociatedTypeAccessFunction, AssociatedConformanceAccessFunction; plus instance and async bits. |
| Protocol conformance descriptors | `__swift5_proto` | `GenDecl.cpp:4630`; `Metadata.h:2875-2916` (`WitnessTablePattern`); `docs/ABI/TypeMetadata.rst:462` | Conforming type and protocol: yes. Each witness: by slot, or by requirement pointer in the resilient form. |
| Resilient witnesses | trailing the conformance descriptor | `Metadata.h:2660-2685` (`TargetResilientWitness`: `Requirement`, `Impl`) | `Requirement` is an indirectable relative pointer to the requirement descriptor in the protocol's module. Across images that pointer goes through a bound slot, and a bind has a symbol name. |
| Associated type records | `__swift5_assocty` | `Records.h:298` | Associated type name and the mangled witness type, per conformance. |
| Capture descriptors | `__swift5_capture` | `Records.h:539-642`; `lib/IRGen/GenReflection.cpp:1359-1380` | Types of each captured slot of a closure context. No closure name (`GenReflection.cpp:838`: "Others, such as capture descriptors, do not have a name."). |
| Builtin and multi-payload enum records | `__swift5_builtin`, `__swift5_mpenum` | `Records.h:396`, `:427` | Layout only. |
| Accessible functions | `__swift5_acfuncs` | `GenDecl.cpp:4906`; `Metadata.h:5440-5461`; `MetadataValues.h:3108` | **Yes, a full mangled name**, the mangled function type and the function pointer. Emitted only for runtime-accessible functions: distributed actor targets (`lib/IRGen/GenDistributed.cpp:466`, `lib/IRGen/IRGenSIL.cpp:2704`). |
| Async function pointers | `__TEXT,__const` | `include/swift/ABI/Executor.h:405-414` (`Function`, `ExpectedContextSize`) | No name. Proves the target is an async entry and gives its initial context size. |
| Anonymous contexts | parent chain of private types | `MetadataValues.h:2179-2191` (`HasMangledName`) | The private discriminator's mangled name when present. |
| Entry point | `__swift5_entry` | `GenDecl.cpp:2271` | Identifies `main`. |
| Dynamic replacement records | `__swift5_replace`, `__swift5_replac2` | `GenDecl.cpp:1837`, `:1861` | Links a replacement to the replaced function's key. |
| Heap metadata header | before each class metadata | `Metadata.h:536-542` (`destroy`) | Identifies the class's deallocating deinit by position. |
| Relative pointers | everywhere above | `include/swift/ABI/CompactFunctionPointer.h`, `include/swift/Basic/RelativePointer.h` | Direct, or indirect through a GOT-like slot when the low bit is set. |
| Mangling of thunk kinds | symbol names when present | `docs/ABI/Mangling.rst:183-186` (`TA`, `TQ`, `TY`), `:244-258` (`Tj`, `Tq`, `TO`, `To`, `TE`, `TF`, `Tu`, `TX`, `Twc`), `:263` (`TW`), `:268` (`Tm`), `:270` (`TR`), `:275-276` (`TK`, `Tk`), `:346-357` (outlined copies), `:386` (`fA`), `:223` (`WZ`) | The closed set of symbol kinds; `test/Demangle/Inputs/manglings.txt` and `include/swift/Demangling/DemangleNodes.def` are the oracle. |

Section-name list in one place: `include/swift/RemoteInspection/RuntimeHeaders/llvm/BinaryFormat/Swift.def:21-33` and `include/swift/ABI/ObjectFile.h:41-64`. The reader that consumes them is `include/swift/RemoteInspection/ReflectionContext.h:946-953`, and the offline tool is `tools/swift-reflection-dump/swift-reflection-dump.cpp`.

Not Swift-specific but part of the same evidence: `LC_FUNCTION_STARTS` gives boundaries with no names, the export trie keeps every exported symbol after `strip`, bind and chained-fixup records keep every imported symbol's name, and ObjC method lists keep selector names for `@objc` members (section 4). A release app has no DWARF in the binary; it lives in the dSYM.

### 1.2 Which function kinds can be named, from which record

"Named" below means a name the binary proves. "Structural" means a true description that is not the source name.

| Function kind | Evidence | Result |
|---|---|---|
| Type metadata accessor | `AccessFunctionPtr` in the type descriptor | Named: `type metadata accessor for T`. |
| Class deallocating deinit | `destroy` slot before the class metadata | Named: `T.__deallocating_deinit`. |
| Class method, vtable entry, defining module | Method descriptor: kind and flags only | Structural: `T.<vtable slot 7: instance getter>`. Source name provably absent. |
| Stored-property accessor in a vtable | The slot's kind is Getter, Setter or Modify, **and** the body is proven to load or store one field whose name the field descriptor gives | Named by proof: `T.count.getter`. Without the body proof, decline: computed properties take slots too. |
| Override of a method from another image | Override descriptor's `Method` pointer resolves through a bind to `…Tq` (method descriptor symbol), which library-evolution modules export | Named: the full base method name. This covers subclasses of resilient framework classes. |
| Override of a same-image method | `Method` points at an unnamed local descriptor | Structural: `Sub.<override of Base slot 7: getter>`. |
| Protocol witness, protocol from a resilient module (stdlib, Foundation, SwiftUI) | `TargetResilientWitness.Requirement` binds to the requirement's `…Tq` symbol | Named: `protocol witness for P.req in conformance T: P`. Expect this to be the largest single source of new names in app binaries, since most conformances are to system protocols. **Needs a fixture to confirm** the bind is always present after stripping. |
| Protocol witness, same-image protocol | Witness table pattern slot index equals requirement index (`Metadata.h:1858-1861`) | Structural: `witness for P.<requirement 3: instance method> in T: P`. |
| Associated type and associated conformance accessors | Requirement kind flags | Named by the associated type name from the protocol descriptor's `AssociatedTypeNames`. |
| Default witness in a resilient protocol | `DefaultImplementation` in the requirement | Named when the requirement has an exported symbol; structural otherwise. |
| `@objc` member | ObjC method list gives selector and IMP; the IMP is the `To` thunk; the thunk's single Swift callee is the native body | Named for the thunk. The native body gets `T.<native body of -[T sel:]>`, a proven relation, not a spelled Swift name. |
| Distributed actor target | `__swift5_acfuncs` record | Named: full mangled name and type. |
| Exported function of a framework | Export trie | Named. |
| Call to an imported function, dispatch thunk (`Tj`) or method descriptor (`Tq`) | Bind name | The callee is named; the caller is not. |
| Async entry | Async function pointer record | Structural: `async entry, context N bytes`. Funclets follow from the entry (swiftdc's `AsyncFuncletIndex`). |
| Value witness functions | Slot position in a value witness table (`include/swift/ABI/ValueWitness.def`) reached from static metadata | Named: `value witness initializeWithCopy for T`. |
| Key path accessor thunks | Function pointers inside a key path pattern (`docs/ABI/KeyPaths.md:304`, `lib/IRGen/GenKeyPath.cpp:611`) | Structural: `key path getter for component k of pattern at 0x…`. Named when the component is external and binds a property descriptor symbol (`GenKeyPath.cpp:771-819`). |
| Closure context destroyer, partial-apply forwarder | Heap metadata for a capture box and the capture descriptor | Structural, with the captured types. |
| Global one-time initializer | Its address is the function argument of a `swift_once` call | Structural: `one-time initializer for global at 0x…`. |
| `main` | `__swift5_entry` or `LC_MAIN` | Named. |

**Provably not nameable from the binary alone:** non-exported methods of structs and enums that witness no protocol, free functions, closures and local functions, initializers of value types, generic specializations (`Tg`, `TG`), merged functions (`Tm`), reabstraction thunks (`TR`), default argument generators (`fA`), outlined copies (`WO*`), and the source names of same-image vtable and witness entries. No record stores these names. The two "TODO" comments in `Metadata.h` are the compiler saying so. Any tool that prints a source name for one of these got it from a symbol table, a dSYM, or a guess.

That bounds the 27,670-function gap. Part of it is nameable and unclaimed (resilient witnesses, cross-image overrides, body-proven accessors, `@objc` bodies, value witnesses, key path thunks). The rest can only get structural names. Reporting the two separately would make the 19% figure honest about its ceiling.

### 1.3 Supporting write-ups

- **Scott Knight, "Swift metadata", knight.sc, 17 July 2019.** https://knight.sc/reverse%20engineering/2019/07/17/swift-metadata.html (read). Walks each `__swift5_*` section and the descriptor it holds, from the compiler's ABI and IRGen sources because the prose docs were out of date. It releases no tool and does not discuss stripped binaries. Useful as an independent cross-check of section-to-record mapping, nothing more.
- **Jordan Rose, "The Swift Runtime: Type Metadata", belkadan.com, September 2020.** https://belkadan.com/blog/2020/09/Swift-Runtime-Type-Metadata/ (resolves). A former Swift compiler engineer's series on runtime metadata. Background for the descriptor-versus-metadata split.
- **"Library Evolution in Swift", swift.org blog.** https://www.swift.org/blog/library-evolution/ (resolves). With SE-0260 (https://github.com/swiftlang/swift-evolution/blob/main/proposals/0260-library-evolution.md, read: "Library Evolution for Stable ABIs", Jordan Rose and Ben Cohen, implemented Swift 5.1). Explains why resilient modules export method descriptors and dispatch thunks, which is the whole basis of the cross-image naming rows above.

---

## 2. Existing tools and write-ups

### Ghidra

- **Ghidra Swift module.** `Ghidra/Features/Swift/` in https://github.com/NationalSecurityAgency/ghidra (repository tree listed through the GitHub API; `SwiftTypeMetadataAnalyzer.java`, `SwiftTypeMetadata.java` and the module README read). The analyzer's own description is "Discovers Swift type metadata records." `SwiftTypeMetadata.parse()` reads entry points, builtin, field, associated type, capture and multi-payload enum descriptors, protocol descriptors, conformance descriptors and type descriptors, and `markup()` applies data structures at their addresses. The module has Java classes for `TargetMethodDescriptor`, `TargetMethodOverrideDescriptor`, `TargetResilientWitness` and `TargetProtocolRequirement`, so it decodes the tables, but the analyzer file read here only marks up data. I saw no code that names a function from a vtable or witness entry. The demangler shells out to the native `swift demangle`.
- **Ghidra change history.** https://raw.githubusercontent.com/NationalSecurityAgency/ghidra/master/Ghidra/Configurations/Public_Release/src/global/docs/ChangeHistory.md (read). 10.4, September 2023: "Swift Type Metadata is now marked up (GP-2085)". 11.1, June 2024: "Improved Swift support by adding Swift Demangler, Swift cspecs, Swift opinions, and by applying type metadata where possible (GP-3535)". 11.3, February 2025: `Swift.Int` demangles to `__int64`. 12.1, May 2026: "More Swift type metadata has been parsed and marked up (GP-6137)" and "(GP-6281)". 12.2, October 2026: a `Source Language` program property.
- **Ghidra issue #9741**, "Swift functions on arm64 get parameters that the code does not use", opened 2026-10-07, still open. https://github.com/NationalSecurityAgency/ghidra/issues/9741 (resolves; title and state through the GitHub API). swiftdc's Ghidra comparison already scores its five cases.
- What Ghidra has that swiftdc lacks is in the project's own comparison: loop and switch structuring, variable promotion, C. What swiftdc has that Ghidra lacks: x20/x21 conventions, enum case names, field names in bodies. Nothing in Ghidra's Swift module is a naming technique swiftdc could not derive from the tables in 1.1.

### IDA Pro

- **"IDA 9.4: Improved analysis of compiled Swift binaries", Hex-Rays blog, 2 July 2026.** https://hex-rays.com/blog/ida-9.4-improved-analysis-of-compiled-swift-binaries (read). `__swiftcall` becomes the discriminator for Swift logic. `__swiftself` puts the receiver in x20, `__swiftasync` models x22 through a `__swift_get_async_context()` intrinsic, and `__swiftthrows` models x21 and "alters the behaviour of all callers". IDA ships typed prototypes for the `swift_` runtime, so `swift_beginAccess(…, 33, …)` renders its flags as `Tracking|Modify`. The post lists strings, metadata, typing and mangling as future work.
- **IDA 9.4 release notes.** https://docs.hex-rays.com/release-notes/9_4 (read). Items: "recover throwing calls and functions on stripped binaries", "recover `__swiftcall` on stripped functions", "recover stack-spilled arguments at swiftcall sites", "auto-type `swift_` runtime-functions and thunks", `_objc_{retain,release}_x<N>` typed as `__usercall`, iOS 27 selector stubs renamed. Nothing on naming functions from vtables or witness tables.
- **IDA Swift plugin documentation.** https://docs.hex-rays.com/user-guide/plugins/plugins-shipped-with-ida/swift-plugin (read). Demangles through libSwiftDemangle, imports enum and struct types, sets function prototypes and variable types from mangled names, groups functions by module. All of that needs a mangled name to start from.
- swiftdc already has the x20, x21, x22 conventions. Two ideas are worth copying. First, IDA infers "throws" for a stripped callee from its structure; swiftdc's equivalent is a callee summary bit proven from a write to x21 on some path. Second, flag enums for runtime arguments: `swift_beginAccess`, `swift_dynamicCast` and `swift_allocObject` flags as named sets, sourced from `MetadataValues.h`.
- **ViRb3/swift-ida.** https://github.com/ViRb3/swift-ida (README read). Menu shortcuts to set a calling convention and a multi-register return tuple by hand. No analysis.
- **doronz88/swift_reversing.** https://github.com/doronz88/swift_reversing (README read). A primer with an IDA header and notes on metadata sections, witness tables and arm64 conventions. Its caveat matches 1.1: field and case names "may be omitted depending on the target's reflection metadata settings".

### Binary Ninja

- **Binary Ninja 6.0 "Krypton" release notes, Jordan Wiens, 3 September 2026.** https://binary.ninja/2026/09/03/binary-ninja-6.0-krypton.html (first 100,000 characters read). No Swift item in what was read. Objective-C items: relative method type strings for iOS 27 caches, ObjC metadata stored in the database. It names WARP as the shipped exact-match function identifier.
- **Binary Ninja Objective-C guide.** https://docs.binary.ninja/guide/objectivec.html (read in part). An ObjC workflow types each `objc_msgSend` call from its selector and can rewrite a send into a direct call "to the first known method implementation for that selector", off by default because a selector with several implementations makes that misleading. swiftdc's rule already forbids the unsound version; the sound version is the same rewrite gated on a proven receiver class.
- **WARP.** https://github.com/Vector35/warp (README read). An open format for function signatures: a function GUID is a UUIDv5 over its basic-block GUIDs, computed with relocatable operands masked. This is the modern open FLIRT. See 5.4 for how it applies.

### Hopper

- https://www.hopperapp.com (resolves). The product page read by search does not mention Swift. The only Swift statement I could confirm is second-hand: Michael Tsai's 2016 post quoting Hopper 4's announcement of "a complete Swift name demangler", https://mjtsai.com/blog/2016/10/07/hopper-4-announced (resolves). I found no evidence that Hopper names functions from Swift metadata.

### Malimite

- https://github.com/LaurieWired/Malimite (README read). "Built on top of Ghidra decompilation", with "Reconstructs Swift classes" and "Built-in LLM method translation". swiftdc's own study at `f25b0a6` found no Swift metadata reconstruction beyond Ghidra's and a non-deterministic LLM pass. Nothing to adopt.

### Class-dump style tools

- **dsdump, Derek Selander.** https://github.com/DerekSelander/dsdump and the write-up "Building a class-dump in 2020", https://derekselander.github.io/dsdump/ (read; the page names no author, the repository owner is DerekSelander). It walks `__swift5_types`, the class descriptor and the vtable's method descriptors. For a stripped binary it prints each vtable entry's address with `<stripped>` for the name and keeps the kind from the flags. It also states that Swift "does not include overriden Objective-C methods in it's metadata": an override of an ObjC method shows up only in the ObjC method list, through its thunk. That is independent confirmation of two rows in 1.2. dsdump does what the "structural name" rows propose, for classes only.
- **MachOSwiftSection, MxIris.** https://github.com/MxIris-Reverse-Engineering/MachOSwiftSection (README read; pushed 2026-12-11). swiftdc already depends on a fork. The README lists features swiftdc may not be using yet: `@objc`, `override` and `@objc(selector)` "recovered from a class's ObjC method table, including in OS frameworks that strip the thunk symbols"; vtable offset comments ordered to match the on-disk layout; "Method Symbol For Dyld Caches"; an export-status annotation built from the export trie including the `Tj`, `Tq`, `Tu` derived forms; and a header digest of "facts the binary provably cannot recover". The last one is the same honesty rule as 1.2 and is worth mirroring in swiftdc's diagnostics.
- **SwiftDump, neil-wu.** https://github.com/neil-wu/SwiftDump (README read). Dumps Swift 5 struct, class, enum and protocol declarations. "Parse swift function address" is on its TODO list, so it names no functions.
- **ipsw `swift-dump`, blacktop.** https://blacktop.github.io/ipsw/docs/cli/ipsw/swift-dump/ (read) and the parser at https://github.com/blacktop/go-macho/blob/master/swift.go (resolves). Dumps types, extensions, protocols and associated types from a Mach-O or a dyld shared cache, with a structural diff. Interface output is marked work in progress.
- **iCDump, Romain Thomas.** https://www.romainthomas.fr/post/23-01-icdump/ and https://github.com/romainthomas/iCDump (resolve). An Objective-C class dump on LIEF. ObjC only.
- **`swift-reflection-dump` and `swift demangle`** (local): `tools/swift-reflection-dump/swift-reflection-dump.cpp`, `tools/swift-demangle/swift-demangle.cpp`, `lib/Demangling/`. The first is the reference decoder for field, associated type, builtin and capture sections and is the oracle for any swiftdc reflection parser.

None of these tools decompiles. Against all of them swiftdc's distinct capability is bodies. Against swiftdc their distinct capability is breadth of declared interface. The naming techniques they use are a subset of 1.2.

### Talks and papers by practitioners

- **Ryan Stortz, "Swift Reversing", Infiltrate 2016** (also Shakacon VIII). Trail of Bits library entry https://trailofbits.com/library/swift-reversing/ and slides https://papers.put.as/papers/macosx/2016/swift_Ryan_Stortz.pdf (both resolve; content known from the search snippet only). From 2016, three years before the stable ABI. Historical.
- **Michael Gianarakis, "Reverse Engineering Swift Applications", HITB GSEC Singapore 2016 and ROOTCON 10.** https://gsec.hitb.org/sg2016/sessions/biz-commsec-reverse-engineering-swift-applications/ (resolves). A pen-testing overview that notes stripping defeats class-dump techniques. Historical.
- **Malte Kraus and Vincent Haupert, "The Swift Language from a Reverse Engineering Perspective", ROOTS 2018 (ACM ICPS), DOI 10.1145/3289595.3289599.** https://cris.fau.de/publications/206230875 (read for bibliographic data; Crossref agrees; the abstract was not available on the page). Code: https://github.com/maltek/swift-frida (resolves). This is the one peer-reviewed paper I found that is about reversing Swift itself. It predates the Swift 5 stable ABI, so treat its layouts as history.

---

## 3. Calling convention and runtime specifics

### 3.1 Registers and conventions

- **`docs/ABI/CallingConventionSummary.rst:140-157`** (local): x8 indirect result, x20 `self` (context), x21 error, x22 async context. `docs/ABI/RegisterUsage.md` only redirects there.
- **LLVM `AArch64CallingConvention.td`**, https://raw.githubusercontent.com/llvm/llvm-project/main/llvm/lib/Target/AArch64/AArch64CallingConvention.td (read): lines 71-79 assign `SwiftSelf` to X20, `SwiftError` to X21, `SwiftAsync` to X22. On arm64_32 the same file uses X19 for the error and X21 for the async context (lines 258-266), which matters only for watchOS.
- **LLVM Language Reference**, https://llvm.org/docs/LangRef.html (read): `swiftcc`, `swifttailcc`, and the `swiftself`, `swiftasync`, `swifterror` parameter attributes. `swifttailcc` guarantees tail calls, which is why async funclets end in a `br` with no frame.
- **`docs/ABI/CallingConvention.rst`** (local): ownership conventions `:141-330`, results `:376-470`, `self` `:571`, error handling `:620`, physical lowering and the legal type sequence `:830-1110`. The legal-type-sequence algorithm is what decides how an aggregate splits across x0-x3 and d0-d3.
- **"Writing ARM64 code for Apple platforms", Apple.** https://developer.apple.com/documentation/xcode/writing-arm64-code-for-apple-platforms (resolves). Apple's deviations from AAPCS64: x18 reserved, argument packing on the stack, variadics.
- **`docs/SIL/SILFunctionConventions.md`** (local): the SIL-level conventions (`@owned`, `@guaranteed`, `@in`, `@inout`, `@out`, `@error`) that lower to the registers above.

### 3.2 Async

- **SE-0296, "Async/await"**, John McCall and Doug Gregor, implemented Swift 5.5 (read). https://github.com/swiftlang/swift-evolution/blob/main/proposals/0296-async-await.md
- **`lib/IRGen/GenCall.cpp`** (local): `getAsyncContextLayout` `:101-118`, `emitSuspendAsyncCall` `:254`, the `SwiftAsync` attribute `:505`, `emitAsyncFunctionEntry` `:5146`, `emitAsyncReturn` `:6664-6725`. `include/swift/ABI/Task.h:1043-1054` defines the context header: `Parent` then `ResumeParent`. `include/swift/Runtime/RuntimeFunctions.def:2437`, `:2515` give `swift_task_alloc` and `swift_task_switch`.
- **LLVM "Coroutines in LLVM", section "Async Lowering".** https://llvm.org/docs/Coroutines.html (read). `llvm.coro.id.async` and `llvm.coro.suspend.async` split one async function into funclets; the async function pointer's size entry is updated by the lowering. This is the authoritative description of where funclet boundaries come from.
- For swiftdc: the funclet chain is already indexed. The piece this adds is a rule source for what crosses a suspension. Only values stored in the async context survive; every register except x22 is dead at funclet entry. That is a soundness guard for the tracer's entry state in `TQ` and `TY` funclets.

### 3.3 Yield-once coroutines and the new accessors

- **`lib/IRGen/GenCall.cpp:5188`** `emitYieldOnceCoroutineEntry`, **`:5232-5249`** `emitYieldOnce2CoroutineEntry`, **`:5284-5296`** the two deallocation paths; **`lib/IRGen/GenCoro.cpp:798-1181`** the `CoroAllocator` kinds (stack, async, malloc, typed malloc) (local). `docs/SIL/Instructions.md:2614-2633` documents `@yield_once_2` at the SIL level. Tests: `test/IRGen/coroutine_accessors.swift`, `coroutine_accessors_popless.swift`, `coroutine_accessors_backdeploy_async_56.swift`.
- **LLVM "Coroutines in LLVM", "Returned-Continuation Lowering".** Same URL (read). `llvm.coro.id.retcon.once` is the classic `_read`/`_modify` lowering: the ramp returns a continuation pointer and the yielded values.
- **SE-0474, "Yielding accessors"**, Ben Cohen, Nate Chandler, Joe Groff. Status: **Accepted**; "Partially available on main behind the frontend flag `-enable-experimental-feature CoroutineAccessors`" (read). https://github.com/swiftlang/swift-evolution/blob/main/proposals/0474-yielding-accessors.md. The local checkout agrees: `include/swift/Basic/Features.def:551` declares `CoroutineAccessors` as a suppressible experimental feature. The new accessors use the callee-allocated `yield_once_2` ABI and are found through a coro function pointer (`Twc`, `Mangling.rst:258`; `MethodDescriptorFlags::isCalleeAllocatedCoroutine`).
- **SE-0507, "Borrow and Mutate Accessors"**, Meghana Gupta and Tim Kientzle, implemented Swift 6.4 (read). https://github.com/swiftlang/swift-evolution/blob/main/proposals/0507-borrow-accessors.md. These are not coroutines: they return a borrowed address directly. A decompiler will see both shapes in Swift 6.4 binaries.
- For swiftdc: three accessor ABIs now coexist (`yield_once` with a caller buffer, `yield_once_2` with an allocator argument and a frame pointer result, and plain borrow/mutate). The method descriptor kind plus the presence of a `Twc`-style pointer record tells them apart without a symbol. Item 5 in the compiler source read is the `yield_once` case only.

### 3.4 Key paths

- **`docs/ABI/KeyPaths.md`** (local): buffer header `:25`, components `:58` (stored struct, stored class, computed with getter, setter and identifier, optional chaining, external), examples `:231`, patterns `:304`. `stdlib/public/SwiftShims/swift/shims/KeyPath.h:96-105` has the header bit masks. `lib/IRGen/GenKeyPath.cpp:611` emits a component, `:771-819` the external component, `:1247-1310` property descriptors. Runtime side: `stdlib/public/core/KeyPath.swift`.
- **SE-0161, "Smart KeyPaths"**, implemented Swift 4.0 (read header). https://github.com/swiftlang/swift-evolution/blob/main/proposals/0161-key-paths.md
- For swiftdc: a pattern is static data reachable from each `swift_getKeyPath` call. Decoding it gives the root type, each stored component's field offset (hence its name through the field map), and each computed component's getter and setter addresses. That names the thunks structurally and renders the key path literal as `\Root.a.b` when every component is stored.

### 3.5 Typed throws

- **SE-0413, "Typed throws"**, Jorge Revuelta, Torsten Lehmann, Doug Gregor, implemented Swift 6.0 (read header). https://github.com/swiftlang/swift-evolution/blob/main/proposals/0413-typed-throws.md
- **`lib/IRGen/GenCall.cpp:430`** `combineResultAndTypedErrorType`, **`:1125-1147`** and **`:2107-2173`** the direct and indirect error paths (local). Tests with the lowering written out: `test/IRGen/typed_throws_abi.swift`, `test/IRGen/typed_throws.sil` and `test/IRGen/reflection_metadata_typed_throws.swift` (all listed).
- The rule: a small typed error shares the result registers and x21 becomes a nonzero flag; a large one is returned through an extra indirect parameter after `swifterror`. Item 8 of the source read is this.

### 3.6 Parameter packs

- **SE-0393**, "Value and Type Parameter Packs" (Swift 5.9); **SE-0398**, "Allow Generic Types to Abstract Over Packs" (5.9); **SE-0399**, "Tuple of value pack expansion" (5.9); **SE-0408**, "Pack Iteration" (6.0) (all read headers). `https://github.com/swiftlang/swift-evolution/blob/main/proposals/0393-parameter-packs.md` and siblings.
- **`lib/IRGen/GenPack.cpp:373-457`** (local): metadata packs and witness table packs are arrays passed by pointer, with a length argument per shape class. **`include/swift/ABI/GenericContext.h:264-291`**: `GenericPackShapeHeader` and `GenericPackShapeDescriptor`. **`include/swift/ABI/Metadata.h:5473`**: `TargetPackPointer`, whose low bit says heap or stack.
- For swiftdc: a pack-taking function's hidden arguments are (pack length, metadata pack pointer, witness pack pointer) in generic-signature order, and a pack expansion compiles to a counted loop indexing those arrays. Recognizing the loop over the pack length is what turns `?` into `repeat each`.

### 3.7 Noncopyable and nonescapable types

- **SE-0390** "Noncopyable structs and enums" (5.9), **SE-0377** "`borrowing` and `consuming` parameter ownership modifiers" (5.9), **SE-0366** "`consume` operator" (5.9), **SE-0427** "Noncopyable Generics" (6.0), **SE-0429** "Partial consumption of noncopyable values" (6.0), **SE-0432** "Borrowing and consuming pattern matching for noncopyable types" (6.0), **SE-0437** "Noncopyable Standard Library Primitives" (6.0), **SE-0446** "Nonescapable Types" (6.2) (all read headers, same repository).
- **`include/swift/ABI/InvertibleProtocols.def:28-29`** and `InvertibleProtocols.h` (local): `Copyable` is bit 0, `Escapable` bit 1, recorded in generic context flags and conformance records. **`docs/SIL/Ownership.md:938`** "Move Only Wrapped Types". Tests: `test/IRGen/moveonly_deinits.swift`, `moveonly_value_functions.swift`.
- For swiftdc: a noncopyable type has no copy value witnesses and its `deinit` is an ordinary function called where a destroy would be. A noncopyable struct's deinit takes a loadable `self` directly (the source read's "Deinit" row). The inverse-requirement bits in the descriptor prove a type is `~Copyable` without a symbol.

### 3.8 Existentials, generics metadata, outlining

- **`docs/ABI/TypeLayout.rst:260-290`** (local): existential containers, the three-word inline buffer, class-constrained existentials. **`include/swift/ABI/Metadata.h:2146`** `TargetExtendedExistentialTypeShape` for constrained existentials (SE-0353, implemented Swift 5.7). `lib/IRGen/GenExistential.cpp`.
- **`docs/ABI/GenericSignature.md`** (local): canonical ordering of generic parameters and requirements, which fixes the order of hidden metadata and witness table arguments. **`docs/ABI/TypeMetadata.rst:304`** generic argument vector, `:523-663` metadata states and requests.
- **`lib/IRGen/Outlining.cpp`** and `docs/ABI/Mangling.rst:346-357` (local): outlined copy, consume, retain, release, initializeWithTake, initializeWithCopy, assignWithTake, assignWithCopy. Each is a compiler-made helper with a fixed signature (source address, destination address, then metadata).
- **`docs/Runtime.md`** and **`docs/DynamicCasting.md`** (local): the runtime entry points and the cast semantics.

### 3.9 ARC and ownership

- **`docs/SIL/ARCOptimization.md`** (local; moved from `docs/`): reference counting instructions `:45`, RC identity `:90-270`, copy-on-write and `is_unique` `:284-350`, the deinit model `:898`. RC identity is the rule a decompiler needs: a retain of a value and a retain of a struct that wraps it are the same operation on the same root.
- **`docs/SIL/Ownership.md`** (local): owned, guaranteed, none, unowned `:160-355`, forwarding `:386`, variable lifetimes and deinit barriers `:743-822`.
- **`docs/OwnershipManifesto.md`** (local).
- **`include/swift/Runtime/RuntimeFunctions.def`** (local): the closed list of retain and release entries. swiftdc's source read notes the `.def` is stale in two places against the headers.
- **WWDC22 "Improve app size and runtime performance".** https://developer.apple.com/videos/play/wwdc2022/110363/ (read). Describes the smaller retain and release calls for `objc_retain` and `objc_release`: a register-specific entry takes the object where it already is, with no move to x0. The talk covers the Objective-C entries; the Swift `swift_retain_xN` family is item 12 of swiftdc's source read, not something this talk states.
- For swiftdc: retains and releases never change a value, so hiding them is sound only when RC identity proves the operand is the value already shown. The ownership convention also proves a lifetime fact: a `+1` return followed by no release is a transfer, which is what makes a `consuming` parameter visible.

---

## 4. Objective-C

- **objc4 runtime source, Apple.** https://github.com/apple-oss-distributions/objc4, `runtime/objc-runtime-new.h` (read at https://raw.githubusercontent.com/apple-oss-distributions/objc4/main/runtime/objc-runtime-new.h). Lines 848-911 state the four method kinds: "small, small direct, big, and big signed". `struct method_t::small` at `:975-980` is three `RelativePointer`s (name, types, imp). `smallMethodListFlag = 0x80000000` at `:1251` and `relativeMethodSelectorsAreDirectFlag = 0x40000000` at `:1255` live in the list's entsize field. The header comment says a small method on disk stores its selector as "an offset to a selref", and a small direct method, used in the shared cache, stores an offset to the cache's shared selector base instead. `runtime/objc-abi.h` (https://github.com/apple-oss-distributions/objc4/blob/main/runtime/objc-abi.h, resolves) declares the `objc_msgSend` family and ARC entry points.
- **WWDC20 "Advancements in the Objective-C runtime".** https://developer.apple.com/videos/play/wwdc2020/10163/ (read). Explains the `class_ro_t` and `class_rw_t` split and introduces relative method lists.
- **WWDC22 "Improve app size and runtime performance".** URL above (read). Introduces "selector stubs": a linker-made helper per selector that loads the selector and jumps to `objc_msgSend`, with `-objc_stubs_small` sharing the jump. A decompiler must treat a `bl` to such a stub as a send of that selector. The stub's symbol (`_objc_msgSend$<selector>`, a spelling I know from linker output and IDA's notes, not from this talk) is gone from a stripped binary, so the selector must be read from the stub's own load.
- **Clang attribute reference, `objc_direct` and `objc_direct_members`.** https://clang.llvm.org/docs/AttributeReference.html (read). A direct method is called like a C function, has no method list entry and cannot be overridden. For a stripped binary that means no name at all: it joins the "provably not nameable" list. NSHipster's "Objective-C Direct Methods", https://nshipster.com/direct/ (resolves), is a readable summary.
- **"Objective-C Automatic Reference Counting (ARC)", Clang documentation.** https://clang.llvm.org/docs/AutomaticReferenceCounting.html (read). Consumed parameters (`ns_consumed`), retained return values (`ns_returns_retained`), unretained return values and the autorelease-return optimisation, precise lifetime semantics, and the runtime support section listing `objc_autoreleaseReturnValue`, `objc_retainAutoreleasedReturnValue`, `objc_storeStrong` and the rest with their exact semantics. This is the specification for which runtime calls return their argument unchanged, which is what lets a decompiler see through them soundly.
- **"Block Implementation Specification" (Block-ABI-Apple), Clang documentation.** https://clang.llvm.org/docs/Block-ABI-Apple.html (read). `struct Block_literal_1`: isa, flags, reserved, `invoke`, descriptor, then captured variables. The descriptor holds size, optional `copy_helper` and `dispose_helper` (flag bit 25) and an optional signature string (`BLOCK_HAS_SIGNATURE`, bit 30). `__block` variables live in `Block_byref` structures with a forwarding pointer.
- **"Pointer Authentication", Clang documentation.** https://clang.llvm.org/docs/PointerAuthentication.html (resolves). The arm64e signing schemas for vtables, block invoke pointers and method lists.
- **Clang's emitter, `clang/lib/CodeGen/CGObjCMac.cpp`.** https://github.com/llvm/llvm-project/blob/main/clang/lib/CodeGen/CGObjCMac.cpp (resolves). The producer side of every ObjC metadata section.

For swiftdc: the block signature string is a free, proven type for the invoke function's parameters whenever bit 30 is set, and a Swift closure handed to an Objective-C API crosses as a block of this layout (general knowledge of the bridge, not checked in a fixture here). The descriptor's copy helper gives the captured object slots. The ARC document's list of pass-through entries is a closed set to test `Pseudo.swift`'s noise hiding against.

---

## 5. Academic and industry work where metadata drives recovery

### 5.1 The honest state of Swift

I found one peer-reviewed paper about reversing Swift binaries as its subject (Kraus and Haupert, ROOTS 2018, section 2), and it predates the stable ABI. I found no peer-reviewed work on Swift decompilation: no paper recovering Swift types, protocol dispatch or async structure from stripped binaries. Searches for 2024 to 2026 turned up only adjacent work. The public state of the art is tool source code (Ghidra's Swift module, MachOSwiftSection, IDA 9.4) and the Swift compiler itself. swiftdc's own Ghidra comparison, with 2,601 scored builds, is a larger Swift decompilation evaluation than anything I could find published.

Adjacent work that touches Swift:

- **Dexin Liu, Yue Xiao, Chaoqi Zhang, Kaitao Xie, Xiaolong Bai, Shikun Zhang, Luyi Xing, "iHunter: Hunting Privacy Violations at Scale in the Software Supply Chain on iOS", USENIX Security 2024.** https://www.usenix.org/conference/usenixsecurity24/presentation/liu-dexin (resolves; details from search). Static taint analysis over iOS SDK binaries with symbolic execution adapted to Objective-C and Swift dynamic features. It argues PiOS and iRiS are limited. Worth reading for how it resolves Swift dispatch at the binary level, which I did not verify.
- **Julian Schütte and Dennis Titze, "liOS: Lifting iOS apps for fun and profit", arXiv 2003.12901, 2020.** https://arxiv.org/abs/2003.12901 (resolves; title and authors from the page metadata). Lifts iOS binaries and models Objective-C and Swift runtime semantics in a supergraph, per the search summary of its abstract.
- **Daniil Tiganov, Jeff Cho, Karim Ali, Julian Dolby, "SWAN: a static analysis framework for Swift", ESEC/FSE 2020, DOI 10.1145/3368089.3417924** (Crossref). Code: https://github.com/themaplelab/swan (resolves). Works on SIL from source, not binaries. Its call-graph algorithms for protocol and class dispatch are the source-level version of what swiftdc needs at witness and vtable call sites.
- **Raafat Abualazm and Ayman Abo Elhassan, "LLMs as Idiomatic Decompilers: Recovering High-Level Code from x86-64 Assembly for Dart", arXiv 2604.02278, April 2026.** https://arxiv.org/abs/2604.02278 (resolves). Uses Swift only as auxiliary training data at -O0. A learned decompiler guesses by construction, so it is the opposite of swiftdc's rule.
- **Arina Kharlamova, Youcheng Sun, Ting Yu, "Exposing Hidden Interfaces: LLM-Guided Type Inference for Reverse Engineering macOS Private Frameworks", arXiv 2601.01673, January 2026.** https://arxiv.org/abs/2601.01673 (resolves). Header reconstruction for private frameworks.

### 5.2 Objective-C binaries

- **Manuel Egele, Christopher Kruegel, Engin Kirda, Giovanni Vigna, "PiOS: Detecting Privacy Leaks in iOS Applications", NDSS 2011.** https://sites.cs.ucsb.edu/~chris/research/doc/ndss11_pios.pdf (resolves). The first static analysis of ObjC Mach-O binaries: it builds a class hierarchy from ObjC metadata and resolves `objc_msgSend` targets by backward slicing the receiver type and selector. The receiver-type rule is the sound gate for rewriting a send as a direct call.
- **Zhui Deng, Brendan Saltaformaggio, Xiangyu Zhang, Dongyan Xu, "iRiS: Vetting Private API Abuse in iOS Applications", CCS 2015, DOI 10.1145/2810103.2813675** (Crossref). https://www.cs.purdue.edu/homes/dxu/pubs/CCS15-iris.pdf (resolves). Resolves what static slicing cannot by forced execution. A reminder that some sends are not statically resolvable and must decline.
- **Johannes Feichtner, David Missmann, Raphael Spreitzer, "Automated Binary Analysis on iOS: A Case Study on Cryptographic Misuse in iOS Applications", WiSec 2018, DOI 10.1145/3212480.3212487** (Crossref). Code: https://github.com/Churro/ios-analysis (resolves). Lifts arm64 iOS binaries to LLVM IR and reconstructs class and method hierarchies from metadata to resolve dispatch.

### 5.3 C++: class and vtable recovery without RTTI

- **Edward J. Schwartz, Cory F. Cohen, Michael Duggan, Jeffrey Gennari, Jeffrey S. Havrilla, Charles Hines, "Using Logic Programming to Recover C++ Classes and Methods from Compiled Executables", CCS 2018, DOI 10.1145/3243734.3243793** (Crossref). Open copy https://edmcman.github.io/papers/ccs18.pdf (resolves); tool OOAnalyzer in https://github.com/cmu-sei/pharos (resolves). Facts from a lightweight symbolic analysis feed Prolog rules that assign methods to classes, with hypothesis and backtracking when evidence conflicts. The fit for swiftdc is the structure, not the guessing: express "this function is method k of class T" as facts with named evidence, and decline when two rules disagree, which is the project's stated idiom.
- **Andre Pawlowski, Moritz Contag, Victor van der Veen, Chris Ouwehand, Thorsten Holz, Herbert Bos, Elias Athanasopoulos, Cristiano Giuffrida, "MARX: Uncovering Class Hierarchies in C++ Programs", NDSS 2017, DOI 10.14722/ndss.2017.23096.** https://www.ndss-symposium.org/ndss2017/ndss-2017-programme/marx-uncovering-class-hierarchies-c-programs/ (resolves). Recovers hierarchies from vtable contents and constructor behaviour with no RTTI. Swift gives the hierarchy outright (superclass in the class descriptor), so only its vtable-overlap reasoning carries over: a subclass vtable's prefix is its superclass's, which the source read already lists.
- **Chao Zhang, Chengyu Song, Kevin Zhijie Chen, Zhaofeng Chen, Dawn Song, "VTint: Protecting Virtual Function Tables' Integrity", NDSS 2015, DOI 10.14722/ndss.2015.23099.** https://www.ndss-symposium.org/ndss2015/ndss-2015-programme/vtint-protecting-virtual-function-tables-integrity/ (resolves). Binary-level vtable and virtual call identification. Background.
- **Alexander Fokin, Egor Derevenetc, Alexander Chernov, Katerina Troshina, "SmartDec: Approaching C++ Decompilation", WCRE 2011, DOI 10.1109/WCRE.2011.49**; and **A. Fokin, K. Troshina, A. Chernov, "Reconstruction of Class Hierarchies for Decompilation of C++ Programs", CSMR 2010, DOI 10.1109/CSMR.2010.43** (both Crossref). The brief's "Reconstructing C++ class hierarchies" matches the second title; OOAnalyzer is the separate CCS 2018 paper above.
- **Omer Katz, Noam Rinetzky, Eran Yahav, "Statistical Reconstruction of Class Hierarchies in Binaries", ASPLOS 2018, DOI 10.1145/3173162.3173202** (Crossref). Probabilistic, so it conflicts with decline-rather-than-guess. Listed so it is not rediscovered.
- **Wesley Jin and others, "Recovering C++ Objects From Binaries Using Inter-Procedural Data-Flow Analysis", PPREW 2014, DOI 10.1145/2556464.2556465** (Crossref). OOAnalyzer's predecessor.

### 5.4 Naming functions when metadata gives none

- **Go: Stephen Eckels, "Ready, Set, Go: Golang Internals and Symbol Recovery", Mandiant, 28 February 2022.** https://cloud.google.com/blog/topics/threat-intelligence/golang-internals-symbol-recovery (read). Tool: https://github.com/mandiant/GoReSym (resolves); a second tool is https://github.com/goretk/redress (resolves). Go's `pclntab` keeps every function name because the runtime needs it for stack traces, and GoReSym parses it with code derived from the runtime's own source, per Go version. The lesson for Swift is the contrast: Swift's runtime needs type names and conformances, never function names, so the Go result does not transfer. The method does: build the parser from the runtime's own readers, as swiftdc does with MachOSwiftSection.
- **Rust: Check Point Research, "Rust Binary Analysis, Feature by Feature", 2023.** https://research.checkpoint.com/2023/rust-binary-analysis-feature-by-feature/ (resolves). Maps language features to assembly idioms. Rust keeps even less metadata than Swift.
- **Library signature matching: Hex-Rays FLIRT.** https://docs.hex-rays.com/user-guide/signatures/flirt (resolves). And **WARP** (section 2). Both name a stripped function by matching its bytes, with relocations masked, against a library built with symbols. This is the only technique that can name the "provably not nameable" kinds, and only for code that also exists somewhere with symbols: statically linked Swift packages and specializations of standard library generics. A match is evidence of identity with a known build, not proof of semantics. To stay inside swiftdc's rule it must decline on more than one candidate (identical code folding makes that common) and print the name as matched, with its source.
- **Learned naming.** Jingxuan He and others, "Debin: Predicting Debug Information in Stripped Binaries", CCS 2018, DOI 10.1145/3243734.3243866; Jeremy Lacomis and others, "DIRE: A Neural Approach to Decompiled Identifier Naming", ASE 2019, DOI 10.1109/ASE.2019.00064; Yaniv David, Uri Alon, Eran Yahav, "Neural reverse engineering of stripped binaries using augmented control flow graphs", OOPSLA 2020, DOI 10.1145/3428293; Xin Jin and others, "SymLM", CCS 2022, DOI 10.1145/3548606.3560612 (all Crossref); Qibin Chen and others, "Augmenting Decompiler Output with Learned Variable Names and Types" (DIRTY), USENIX Security 2022, https://www.usenix.org/conference/usenixsecurity22/presentation/chen-qibin (resolves). All predict plausible names. All are guesses, none was evaluated on Swift, and none belongs in swiftdc's main output.
- **Type inference:** Matt Noonan, Alexey Loginov, David Cok, "Polymorphic type inference for machine code" (Retypd), PLDI 2016, DOI 10.1145/2908080.2908119 (Crossref). The constraint-based alternative to swiftdc's seeded entry state. The project's decompiler comparison already recommends a type lattice; Retypd is the citation for doing it with subtyping constraints.
- **Evaluation method:** Ying Cao, Runze Zhang, Ruigang Liang, Kai Chen, "Evaluating the Effectiveness of Decompilers", ISSTA 2024, DOI 10.1145/3650212.3652144 (Crossref). Differential testing of decompiler output by recompiling. A possible second oracle beside the Ghidra scoring.

---

## Could not verify

- **ACM Digital Library pages.** Every `dl.acm.org` and `doi.org/10.1145/…` URL returned 403 to a script. Citations marked Crossref were confirmed through Crossref only. dblp refused automated queries too.
- **Kraus and Haupert, ROOTS 2018.** Bibliographic data confirmed twice. I could not read the abstract or the paper, so I make no claim about its content beyond the title.
- **Ryan Stortz, "Swift Reversing".** The Trail of Bits page and the PDF resolve. The SlideShare copy returned a bot challenge. I did not read the slides.
- **liOS content.** Title and authors are confirmed. The one-line description comes from a search summary, not from reading the paper.
- **iHunter's handling of Swift dispatch.** Taken from a search summary of the abstract, not from the paper.
- **Apple Developer Forums thread 720978**, "Symbol stripping of Swift classes and property names": returned a security check. Not read, not cited above.
- **Johannes Feichtner's open PDF** at `pure.tugraz.at/ws/portalfiles/portal/17749575`: 404.
- **PiOS on the NDSS site**: two guessed URLs returned 404. The UCSB copy resolves.
- **Hopper's Swift support.** No first-party statement found beyond a 2016 quote. Whether Hopper 5 or 6 parses Swift metadata is unknown.
- **Binary Ninja and Swift.** I found no first-party statement of Swift metadata or Swift calling convention support. The last 15,000 characters of the 6.0 notes were not read. A third-party demangling plugin exists; I did not verify it.
- **`class-dump-swift` and a tool named `swift-dump` other than ipsw's.** No repository under either name could be confirmed; one guessed URL returned 404.
- **Objective-See, OBTS, Black Hat or POC talks on naming Swift functions from metadata.** None found. That is a negative search result from two queries, not proof that none exists.
- **Ghidra naming functions from Swift vtables.** I read the analyzer and the top-level metadata class, not every file in the module. "Marks up data only" is true of what I read.
- **Guardsquare** (`guardsquare.com/blog/ios-app-security-introduction-objective-c-metadata-symbols-swift-objective-c-apps-part-1-2`) and **Emerge Tools** (`emergetools.com/blog/posts/how-xcode14-unintentionally-increases-app-size`): both resolve; neither was read, so neither is cited above.
- **The resilient-witness naming claim in 1.2.** The struct layout is verified in the header. That the requirement pointer is always a named bind in a stripped app is an inference and needs a fixture.

---

## Gap to source to adoption

| swiftdc gap | Sources that apply | The specific thing to adopt |
|---|---|---|
| Stripped Swift functions with no name (27,670 of 35,608) | `Metadata.h:2660-2685` resilient witnesses; `Metadata.h:727-750` override table; `Mangling.rst:244-245` (`Tj`, `Tq`); SE-0260 | Name a witness or an override whose requirement or base-method pointer binds to an imported `…Tq` symbol. Measure on the five apps how many functions this claims before building anything else. |
| Same | `Metadata.h:596-609`, `MetadataValues.h:389-407`, `:631-648`; dsdump write-up | Give every same-image vtable and witness entry a structural name from its slot and kind flags (`T.<slot 7: getter>`), reported in a separate count from proven source names. |
| Same | `Records.h:90-91`; `MethodDescriptorFlags` kinds | Promote a Getter, Setter or Modify slot to `T.field.getter` only when the body is proven to touch exactly that field. |
| Same | objc4 `objc-runtime-new.h:848-980`; MachOSwiftSection README; dsdump | Name `@objc` thunks from ObjC method lists and name the native body by its proven relation to the thunk. |
| Same | `Metadata.h:4117`, `:536-542`; `ValueWitness.def`; `Metadata.h:5440-5461`; `KeyPaths.md:304` | Name metadata accessors, deallocating deinits, value witnesses, accessible functions and key path thunks from their records. |
| Same, the remainder | FLIRT; WARP; `Metadata.h` TODO comments | State the ceiling: list the kinds with no record. For those, consider exact-match signatures against symbol-bearing builds of open-source packages, declining on any ambiguity and labelling the name as matched. |
| Honest diagnostics for naming | MachOSwiftSection "facts the binary provably cannot recover" header | Print, per image, how many functions are unnamed because no record exists versus unnamed because analysis declined. |
| Collections, strings | `stdlib/public/SwiftShims/swift/shims/GlobalObjects.h`; `stdlib/public/core/StringObject.swift`, `SmallString.swift`; IDA 9.4 typed runtime prototypes | Model the array, dictionary and set headers as typed layouts, and type every `swift_` runtime entry including its flag enums from `MetadataValues.h`. |
| Property wrappers | SE-0258; field descriptors; MachOSwiftSection's wrapper rendering | Recognize the `_name` backing field whose type is a wrapper and render accesses through `wrappedValue` accessors by name. |
| Actors | SE-0306, SE-0392; `include/swift/ABI/Actor.h`; `Executor.h`; `RuntimeFunctions.def:2515` | Treat `swift_task_switch` with a proven default-actor executor `(actor, 0)` as `await` on that actor's isolation, and decline for custom executors. |
| Parameter packs | SE-0393, SE-0398, SE-0399, SE-0408; `GenPack.cpp:373-457`; `GenericContext.h:264-291`; `Metadata.h:5473` | Seed pack length, metadata pack and witness pack as hidden arguments in signature order; recognize the counted loop over the pack length. |
| Noncopyable types | SE-0390, SE-0427, SE-0429, SE-0432; `InvertibleProtocols.def`; `docs/SIL/Ownership.md:938` | Read the inverse-requirement bits to prove `~Copyable`; seed a noncopyable deinit's `self` directly; never render a copy for such a type. |
| Async and funclets | `GenCall.cpp:101-118`, `:5146`, `:6664`; `Task.h:1043-1054`; LLVM Coroutines "Async Lowering"; `Executor.h:405-414`; IDA 9.4 | At a `TQ` or `TY` funclet entry only x22 is live; every other register is unknown. Use the async function pointer record to find entries with no symbol. |
| Yield-once and new accessors | `GenCall.cpp:5188-5296`; `GenCoro.cpp:798-1181`; SE-0474 (accepted, behind `CoroutineAccessors`); SE-0507 (Swift 6.4); `Mangling.rst:258` | Distinguish three accessor ABIs by descriptor kind and coro function pointer; model `yield_once_2`'s allocator argument and frame result; add fixtures from `test/IRGen/coroutine_accessors*.swift`. |
| Key paths | `docs/ABI/KeyPaths.md`; `shims/KeyPath.h:96-105`; `GenKeyPath.cpp:611`, `:771-819` | Decode the pattern at each `swift_getKeyPath` site into components; render all-stored paths as `\Root.a.b`; name computed components' thunks. |
| Typed throws | SE-0413; `GenCall.cpp:430`, `:1125-1147`, `:2107-2173`; `test/IRGen/typed_throws_abi.swift` | When a callee's error is typed and direct, x0 holds result or error and x21 is only a flag; never compare the error as the result. |
| Generic metadata | `docs/ABI/GenericSignature.md`; `TypeMetadata.rst:304`, `:523-663`; `GenProto.cpp` (source read) | Order hidden metadata and witness arguments by the canonical signature; treat metadata accessor calls as type expressions. |
| Existentials | `TypeLayout.rst:260-290`; `Metadata.h:2146`; SE-0353 | Model the three-word buffer plus metadata plus witness tables as a typed aggregate; name witness calls through it by slot. |
| ARC and ownership | `docs/SIL/ARCOptimization.md:90-270`; `docs/SIL/Ownership.md`; Clang ARC document; WWDC22 110363 | Hide a retain or release only when RC identity proves its operand; test the hidden set against the closed lists in `RuntimeFunctions.def` and the Clang ARC runtime section. |
| Outlined copies | `Outlining.cpp`; `Mangling.rst:346-357` | Classify unnamed outlined helpers by their fixed signatures and render the call as a copy, take or destroy of the proven type. |
| Objective-C sends | objc4 header; WWDC22 110363; PiOS; Binary Ninja ObjC guide | Read the selector from a selector stub's own load when the stub is unnamed; rewrite a send to a direct call only with a proven receiver class. |
| Blocks | Clang Block-ABI-Apple | Take the invoke function's parameter types from the block's signature string when flag bit 30 is set; take captures from the descriptor's helpers. |
| Direct methods | Clang `objc_direct` | Add to the not-nameable list; do not expect a method list entry. |
| Structuring rules for naming evidence | OOAnalyzer (CCS 2018) | Keep each naming rule as a named fact source and decline when two sources disagree, so a probe can count conflicts. |
| A second scoring oracle | Cao et al., ISSTA 2024 | Consider recompilation-based differential checks beside the Ghidra comparison. |
