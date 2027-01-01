# Speed candidates from a profile-led review, 2027-01-01

Ten read-only agents, on the release build of 815cc8dd: one profiled `disasm --structured` and `xrefs --unreferenced` on the toolchain's libSwiftSyntax (SYN; workloads a, a' with `SWIFTDC_SERIAL=1`, b) and a fixture listing (FIX; c), and nine studied one mechanism each against that profile. Gains are shares of instructions retired. Nothing here has been applied: each candidate is a lead to A/B against the baseline, one at a time, with byte-identical output, and one that does not beat baseline is recorded as a DEAD END in PRODUCTION-READINESS.md. "measured-microbenchmark" means the agent measured a copy of the code's shape, not swiftdc itself, except where the entry says end to end. The benchmark sources were in a session scratchpad and are not in the tree.

| Id | Evidence | Candidate | Expected gain |
|---|---|---|---|
| generics-cmo-1 | measured-microbenchmark | Shadow Foundation's generic contains/range(of:) with an in-module, ASCII-guarded String overload | 12 to 16% of instructions on a' (SWIFTDC_SERIAL=1 disasm SYN --structured, 793.5G to about 670-700G), 9 to 12% on b (xrefs), 12 to 15% on c and c' |
| generics-cmo-2 | measured-microbenchmark | Read file bytes without the dependency's unspecialized readElements<Element> | 0.6 to 0.8% of instructions on a' and b, about 1.2% on c and c' |
| generics-cmo-3 | measured-microbenchmark | Strip pointer tags with a mask computed once per image instead of MachOKit's generic load-command lookup per call | 0.45 to 0.55% of instructions on a', a and b |
| generics-cmo-4 | profile-attributed | ASCII-guarded trims and splits in place of Foundation's generic trimmingCharacters/components, and hoist per-call CharacterSets | 0.6 to 0.9% of instructions on a and a', about 0.3% on b |
| generics-cmo-5 | inferred | Build every module with -cross-module-optimization, from the command line | 1 to 2% of instructions on a' and b, possibly under 1% |
| generics-cmo-6 | inferred | Build Capstone at -O2 instead of the -Os the swiftbuild backend uses for C in release | 0.2 to 0.6% of instructions on a and b, guessing 5 to 10% of Capstone's time |
| generics-cmo-7 | profile-attributed | Measured no: existentials, `any`, closure arguments, @inlinable and exclusivity flags inside swiftdc's own module | None worth taking: under 0.3% for existentials and closures; at most 0.5-0.8% from turning off exclusivity checks, which is not recommended for a soundness-first project. |
| arc-ownership-1 | measured-microbenchmark | Read facts by projection, not through the `facts` getter | 2 to 3% of retired instructions on SYN (`disasm --structured`, 793.5G serial, and `xrefs --unreferenced`, 687G), about 3% on `disasm FIX --json` (66.31G) |
| arc-ownership-2 | measured-microbenchmark | An `Instruction` initializer path that takes no facts | 0.6 to 1.4% of retired instructions on SYN, similar on FIX |
| arc-ownership-3 | measured-microbenchmark | Rebuilds keep the facts box; the closing map of enrichCallArguments stops copying facts twice | 0.7 to 1.2% of retired instructions on SYN beyond candidates 1 and 2 |
| arc-ownership-4 | measured-microbenchmark | Basic blocks as slices of the function's instruction array | About 0.5% of retired instructions on SYN (`--structured` and `xrefs`), nothing on the array path |
| arc-ownership-5 | measured-microbenchmark | Rewrite passes start from the array and store only the instructions that change | 0.1 to 0.3% of retired instructions on SYN in total: 0.04% per pass that changes nothing (442 x 665,462 = 0.29G of 793G) |
| arc-ownership-6 | measured-microbenchmark | A three-reference `Instruction`: rare fields and facts behind one box | 1 to 2% of retired instructions on SYN, inferred |
| arc-ownership-no-1 | measured-microbenchmark | Checked, no gain: borrowing parameters, Span or indexed loops over [Instruction] | None |
| arc-ownership-no-2 | measured-microbenchmark | Checked, do not use: a `_read` accessor for `facts` | Worse than candidate 1 by two orders of magnitude per read |
| arc-ownership-no-3 | profile-attributed | Checked, not applicable: Unmanaged, unowned(unsafe), withExtendedLifetime, ~Copyable, closure contexts, uniqueness copies | None worth the risk: every item is under 0.4% of busy or has no site. |
| collections-hashing-1 | measured-microbenchmark | Set the ASCII/NFC flag on demangled names so they hash and compare on the fast path | SYN --structured: 3.5 to 4.5% of instructions serial (28 to 36G of 793.5G), 3 to 3.5% parallel; xrefs --unreferenced 3 to 3.5%; FIX 0 |
| collections-hashing-3a | measured-microbenchmark | Return register read/write sets as a 64-bit mask instead of Set<String> | 1.5 to 2.3% of instructions on every workload (most of the 1.95 to 2.57% under the getters) |
| collections-hashing-3b | profile-attributed | Replace the async funclet index's four String-keyed register maps with 32-slot tables | SYN structured 1.2 to 1.8%, xrefs 1.5%, FIX 0.7% |
| collections-hashing-3c | measured-microbenchmark | Key the preservation state by register index: dense table plus masks | 2.5 to 4.5% of instructions on every workload |
| collections-hashing-4 | measured-microbenchmark | Dense register table in the value tracer's state | 1 to 1.5% of instructions |
| collections-hashing-2 | measured-microbenchmark | Hash a name once in the sharded name caches | 0.2 to 0.4% of instructions on SYN once candidate 1 is in |
| collections-hashing-5 | profile-attributed | One lookup per frame-fact row update, and no table copy when forgetting rows | 0.3 to 0.5% of instructions on SYN structured and xrefs |
| collections-hashing-6 | profile-attributed | Small reserve and index wins: intersectingExact, Capstone span results, FunctionCFG leaders | 0.1 to 0.3% each; intersectingExact disappears anyway with candidates 3c and 4. |
| collections-hashing-negatives | measured-microbenchmark | Checked and not worth doing: custom hashers, sorted(), bounds checks, ContiguousArray, InlineArray, Span | None: under 0.3% for the custom hash, 0 for the rest. |
| strings-1 | measured-microbenchmark | Give demangled names their ASCII flag back (swift-demangling builds every identifier with isASCII/isNFC clear) | Measured end to end on the frozen np1, one run each, via DEMANGLING_FORCE_LEGACY_PATH=1 (read by the dependency at launch; selects validating String(decoding:) materialization, which sets the flags) |
| strings-2 | measured-microbenchmark | Search names and instruction text by bytes instead of Foundation's Character-at-a-time contains / range(of:) | 12 to 17% of instructions on a' (SYN --structured), 9 to 13% on b (xrefs), 12 to 16% on c (FIX --json) |
| strings-3 | measured-microbenchmark | Stop compiling regex literals on every call | Up to 2.6% of a' and 2.2% of b; hoisting alone gets the 1.5% that is Regex.init |
| strings-4 | measured-microbenchmark | Walk signatures by bytes in topLevelRange and its two siblings | About 1.3% of a' for topLevelRange; about 2.5% for all three if the siblings behave alike (they were not benchmarked, code reading only) |
| strings-5 | measured-microbenchmark | Take register names from a table instead of interpolating "x\(n)" | About 1% of a' and of b for the two hot places together |
| strings-6 | measured-microbenchmark | Test an instruction's mnemonic by bytes (isTrap and five like it) | 0.8% of a' for isTrap |
| strings-7 | measured-microbenchmark | Byte-keyed or interned name caches: not now (measured no once strings-1 lands) | At most about 0.5% of a' for single hashing after strings-1; interning perhaps 1% at a large cost in edits |
| strings-8 | profile-attributed | Checked and not worth changing: NSString bridging, ICU, switch over strings, String(format:), trimming, CharacterSet, StaticString, small strings | None: each item is under 0.6% of busy samples and most are under 0.25% |
| value-representation-facts-view | measured-microbenchmark | Read one fact without copying the 472-byte Facts struct | 3 to 4.5% of retired instructions on `disasm libSwiftSyntax --structured` (about 23-35G of 779G), similar on xrefs, more on the fixture listing |
| value-representation-factbox-passthrough | measured-microbenchmark | Stop building and comparing an empty Facts in every Instruction.init | 0.3 to 0.7% of retired instructions on libSwiftSyntax --structured |
| value-representation-instruction-slim | measured-microbenchmark | Shrink Instruction from 176 to 80 bytes: cold fields behind one optional reference | 1.5 to 2.5% of retired instructions on libSwiftSyntax --structured, plus 96 bytes less per retained instruction on the array paths (about 10% of the ~1 KB per instruction, near 670 MB on a 7M-instruction image) |
| value-representation-trap-flag | profile-attributed | Answer isTrap from the decoded instruction id instead of re-parsing text | 0.4 to 0.7% of retired instructions on libSwiftSyntax --structured (0.5-1.0% of busy time divided by the 1.5 time-to-instruction ratio) |
| value-representation-abstractvalue-inline-payloads | measured-microbenchmark | Mark only the recursive AbstractValue cases indirect (not recommended now) | At most 0.3 to 0.6% of retired instructions |
| build-flags-pgo-lto-capstone-o3-lto | measured-microbenchmark | Build Capstone -O3 -flto instead of the -Os Swift Build gives C targets | Measured on a C copy of the Capstone.swift:82 loop over libSwiftSyntax __text (capstone/driver.c, one pass, two runs): -Os 6.79G / 6.78G instructions; -O3 6.38G (-6.0%); -O3 -flto 5.85G (-13.8%); -O3 with PGO 6.14G (-9.6 |
| build-flags-pgo-lto-direct-retain-release | measured-microbenchmark | Link the retain/release fast path into the binary (-Xfrontend -enable-direct-retain-release); blocked by a broken library in Xcode 27.1 | Measured on swiftbench/rr.swift (Instruction with boxed Facts walked per element, the shape at Disassembler.swift:102): 11.235G -> 9.256G instructions (-17.6%); isTrap shape (CFG.swift:64) -1.9%; String-keyed state dicti |
| build-flags-pgo-lto-swift-pgo | inferred | Profile-guided optimization for Swift and C (-profile-generate / -profile-use, llvm-profdata) | 1-3% of total instructions, unmeasured for Swift (no swiftdc build allowed) |
| build-flags-pgo-lto-cross-module-opt | inferred | Aggressive cross-module optimization for the dependencies (-cross-module-optimization) | Under 1% of total instructions, bounded by the 2-3% those categories hold together |
| build-flags-pgo-lto-swift-lto | code-read | LLVM LTO for the Swift code (-lto=llvm-full) or a single LLVM module | Under 1% of total instructions, unmeasured |
| build-flags-pgo-lto-ounchecked | measured-microbenchmark | -Ounchecked: measured no, and unacceptable for soundness | None |
| build-flags-pgo-lto-exclusivity | profile-attributed | -enforce-exclusivity=unchecked: ceiling 0.5-0.8%, not proposed | At most 0.5-0.8% of time; the combined unchecked benchmark build showed no change on the struct-copy and string shapes. |
| build-flags-pgo-lto-malloc | measured-microbenchmark | Allocator settings (nano zone, xzone): measured no | None |
| build-flags-pgo-lto-static-stdlib-and-misc | code-read | Static stdlib, reflection metadata, frame pointers, dead strip, start-up: unavailable or irrelevant | None |
| concurrency-scaling-1 | measured-microbenchmark | Run the streaming driver on one large-stack thread, so demangle prints, serial analysis and the structurer stop starting or hopping threads | (a') serial structured: about 3.2-3.7% (18.9G for 39,033 analysis threads, which also explains the unexplained 17.1G serial-parallel gap, plus 2.2G for at least 10,352 structurer threads, plus 0.5-1.0% demangle hops) |
| concurrency-scaling-2 | measured-microbenchmark | Hash a name once in the sharded lock-guarded caches (SplitSignatureCache, PrintedNameBridge) | mb2: 3,250 to 2,130 instructions per lookup (34%) on 233-byte names |
| concurrency-scaling-3 | measured-microbenchmark | Persistent large-stack worker threads for pass 2 instead of a new 64 MB thread per chunk of 8 | 4,880 x 485,000 = 2.4G: 0.31% of (a), 0.35% of (b) |
| concurrency-scaling-6 | profile-attributed | Shorten the lock hold in the single-lock String-keyed caches (wall time only) | Zero instructions |
| concurrency-scaling-4 | code-read | Compute pass 1's per-function register summaries across the cores (wall time only) | Zero instructions (slightly more) |
| concurrency-scaling-5 | profile-attributed | Render off the driver thread: pipeline batches or run a Sendable transform in the worker (wall time only) | Zero instructions |
| concurrency-scaling-0-checked | profile-attributed | Checked and already fine: probe fast path, task-locals, Mutex/NSLock cost, concurrentPerform, part collection, Capstone engine per chunk | None |
| decode-io-1 | measured-microbenchmark | Build a decoded Instruction without constructing, comparing and destroying Facts | About 1.25% of a' (SWIFTDC_SERIAL=1 disasm SYN --structured, 793.5G) and a, about 1.6% of b (xrefs SYN --unreferenced) |
| decode-io-2 | measured-microbenchmark | Stop decoding 128 instructions to inspect the first one in isSharedCopyHelper | About 1.0% of a' and a (about 8G), 1.2-1.8% of b |
| decode-io-3 | measured-microbenchmark | Read a C string (and section bytes) without the unspecialized generic readElements | About 0.75% of a' and a, 0.8% of b; 1.5% of c if fixed in the fork (sectionBytes) |
| decode-io-4 | measured-microbenchmark | Do not derive a callee from Capstone's own text | About 0.5% of a' and a (0.99G per pass x 4.1 = 4.1G), 0.65% of b |
| decode-io-5 | profile-attributed | Answer literalBits and storedFileOffset from tables built once per image | About 1.3% of a' and a (0.85% + 0.5%, taking 90% of each function's samples; about 7G and 4G), 1.4% of b |
| decode-io-6 | measured-microbenchmark | Run the streaming driver on a large stack so demangling does not hop threads | About 1% of a' in instructions, more in wall time (the first 10 s of (a) were 88% blocked) |
| decode-io-7 | measured-microbenchmark | Build instruction text in one allocation and the span's array once | About 0.65% of a' and a (1.25G per pass x 4.1 = 5.1G), 0.8% of b |
| decode-io-8 | profile-attributed | A real binary search in Capstone's matchAliasPatterns | About 1% of a' and a, 1.2% of b, if the scan is 90% of the function (about 2,900 of Capstone's 10,143 instructions per decode); about 0.9% once decode-io-2 removes its share of decodes |
| decode-io-9 | code-read | Bound and share the async index's outlined-fragment decodes | About 0.4-0.6% of a' and a, similar in b, from the profile's 0.73% under those three sites. |
| decode-io-10 | profile-attributed | Array path: skip annotate on an objdump line with no mangled token | About 1.5% of c (about 1G of 66G) |
| decode-io-checked | measured-microbenchmark | Checked and already optimal, already done, or not worth it (a measured no) | None proposed |
| algorithms-00-headline-measured-no | measured-microbenchmark | Super-linear passes are not why libSwiftSyntax costs 779G; the cost is a constant of about 1.17M instructions per decoded instruction | None from this entry |
| algorithms-async-scan-gate | profile-attributed | Skip the whole-image async funclet scan when the image names no concurrency runtime entry | About 7% of instructions on `disasm SYN --structured` (about 55G of 779G), 7 to 10% on `xrefs SYN --unreferenced`, and about half of a filtered SYN query (231G to about 115G) |
| algorithms-loops-forward-reach | measured-microbenchmark | Keep the loop finder's forward walk inside the loop body (quadratic to linear) | Under 0.3% on SYN |
| algorithms-tracer-reach-linear | measured-microbenchmark | Stop paying for every escaped frame address at every call and join in the tracer (quadratic time and memory, ends in a state-budget decline) | Under 1% on SYN |
| algorithms-enrich-classify-once | profile-attributed | One classification sweep in enrichCallArguments instead of about 78 whole-function scans, several of them repeated | 1 to 2% on `disasm SYN --structured` (a third to a half of the 4.4%) |
| algorithms-asyncscan-callkill-guard | measured-microbenchmark | Do not build and hash 72 string keys per call into maps that are empty | Up to 1% on SYN if the async scan gate is not taken; nothing on SYN if it is |
| algorithms-pass1-cfg-once | profile-attributed | Build each function's blocks once per pass instead of two to five times | 0.5 to 0.8% on `disasm SYN --structured` and xrefs |
| algorithms-filtered-double-work | profile-attributed | A filtered query builds the async index twice and runs the tracer twice | Filtered queries only |
| algorithms-closeovercalls-order | inferred | Rebuild callers after their callees in closeOverCalls (unmeasured lead: count first) | Unknown, at most 1 to 2% |
| algorithms-checked-already-fine | measured-microbenchmark | Checked and fine, or already done: do not spend time here | None, except (e) at up to 0.5%, which the strings topic should own. |

## generics-cmo-1: Shadow Foundation's generic contains/range(of:) with an in-module, ASCII-guarded String overload

Where: 187 `.contains("...")` and 97 `.range(of: "...")` sites in Sources/SwiftDecompilerCore (162 distinct sites sampled on a'). Hottest: Pseudo.swift:1438, :2053-2054, :2064-2065, :1873, :1903, :888, :899; Disassembler.swift:11325, :10881, :5736, :13654-13655, :20824-20825, :10720; Structurer.swift:160, :186; CalleeRegisterSummary.swift:1213. Foundation `StringProtocol.range<A>(of:options:range:locale:)` is 18.87% inclusive of busy on a', 16.53% a, 13.67% b, 16.49% c, 18.28% c'; the plain no-options calls are 17.9% (a'), 13.1% (b), 16.3% (c). Full site list: generics-cmo/range-callers-*.txt

Mechanism: With Foundation imported, overload resolution sends String.contains(String) and range(of:) to generic entries in Foundation (np1 imports them undefined; the SDK swiftinterface lines 22683 and 22686 declare them without @inlinable, module built -enable-library-evolution). The optimizer can specialize only a visible body (swift/docs/OptimizationTips.rst:369-375), so each call is an opaque generic call, and inside Foundation a no-options search compares Character by Character, calling back into libswiftCore (Substring.subscript.getter, Substring.index(_:offsetBy:), _stringCompareWithSmolCheck: the profile's top string leaves). The stdlib has native hasPrefix (stdlib/public/core/StringLegacy.swift:124) but no native substring search. A non-generic `extension String { func contains(_: String); func range(of: String) }` in the module wins overload resolution at unchanged call sites; it does a memmem when both strings are contiguous ASCII with no CR and a non-empty needle, and calls Foundation otherwise.

Evidence: measured-microbenchmark. Expected gain: 12 to 16% of instructions on a' (SWIFTDC_SERIAL=1 disasm SYN --structured, 793.5G to about 670-700G), 9 to 12% on b (xrefs), 12 to 15% on c and c'. Basis: plain calls are 17.9% of busy on a'; bench_contains.swift (real shapes, 8,000 demangled names + 20,000 instruction texts) went from 3,015M to 108M instructions per rep (28x, 96% removed) with identical checksums; `.literal` alone got only 2.8x. Time share converted to instruction share, so the A/B decides.

Risk and how to A/B: Low for output: the fast path is exact on its domain and the fallback is today's code (edge_contains.swift: 0 disagreements with Foundation on 21 edge cases and 280,000 corpus comparisons; an UNGUARDED byte search disagrees on 8 of 21: CR LF, Kelvin sign, combining marks, flags). Medium for surprise: one overload silently rebinds about 280 call sites, so it needs a comment and a differential test; a named helper edited into the hot sites is the explicit alternative. Substring receivers stay on Foundation unless a Substring overload is added. No memory, determinism or build-time cost. A/B: add the one file, release build, alternate old/new three rounds on `SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm <SYN> --structured`, compare instructions retired, cmp outputs, then blast radius --perf; mutate the CR/ASCII guard away and the differential test must go red.

## generics-cmo-2: Read file bytes without the dependency's unspecialized readElements<Element>

Where: MachOFile.fileBackedCString FileBackedRanges.swift:83; Disassembler.sectionBytes Disassembler.swift:4082; 18 more [UInt8] readElements calls (AsyncCheckedImage.swift:110, :270 read a whole image this way). Callee: MachOKitExtensions Sources/Reading/MachOReading/Readable/MachOFile+Readable.swift:66-76. MachOFile.readElements<A> inclusive: 0.78% a', 0.64% a, 0.86% b, 1.26% c, 1.16% c'

Mechanism: readElements is generic, not @inlinable, and calls a fileprivate helper, so conservative default CMO will not serialize it (swift/lib/SILOptimizer/IPO/CrossModuleOptimization.cpp:707-714). swiftdc runs the generic body: `(0..<n).map { loadUnaligned(as: Element.self) }` with Element known only as metadata, through unspecialized Collection.map, _withUnprotectedUnsafeTemporaryAllocation and _swift_getGenericMetadata per byte. Fix in the owner's MachOKitExtensions fork: `@_specialize(where Element == UInt8)` (docs/ReferenceGuides/UnderscoredAttributes.md:1213) or a non-generic readBytes(offset:count:) that is one bounds check and one memcpy.

Evidence: measured-microbenchmark. Expected gain: 0.6 to 0.8% of instructions on a' and b, about 1.2% on c and c'. Basis: profile share times the 98% removed in cmopkg (two-module SwiftPM package copying the dependency function and fileBackedCString): 127,361,027,141 instructions for 1M C-string reads in a default release build (127,300 a read) against 2,281,438,879 with @_specialize, 2,267,081,288 with -cross-module-optimization, 1,462,937,663 with a non-generic byte read.

Risk and how to A/B: Low. Same bytes, same throws, bounds check kept. @_specialize is an underscored attribute; the non-generic function is plain Swift. The fork gains one more commit to carry (docs/FORKS.md). A/B: bump the fork revision, release build, `/usr/bin/time -l swiftdc disasm <FIX>` and `disasm <SYN> --structured`, cmp outputs, and check with nm that the specialized copy is what np calls.

## generics-cmo-3: Strip pointer tags with a mask computed once per image instead of MachOKit's generic load-command lookup per call

Where: MachOFile.storedFileOffset(of:) MachOSegmentMap.swift:159-162, called from ReferenceResolver.boxedBoolean(boundAt:) Disassembler.swift:7194, loadedName(at:) :7152, bindsACSymbolAddress(at:) :7173. storedFileOffset is 0.58% a', 0.54% a, 0.60% b; 80% of it is stripPointerTags, 16% rebuilding `segments` ([any SegmentCommandProtocol]) and witness calls on it

Mechanism: stripPointerTags (MachOKitExtensions MachORepresentableWithCache+.swift:96-103) reads vmaddrMask (:15-40), which calls MachOKit loadCommands.info(of: LoadCommand.buildVersion) (LoadCommandsProtocol.swift:59-76): an unspecialized generic that wraps lazy.compactMap in AnySequence, walks load commands through an existential iterator box (_IteratorBox.next 0.53%) and does `cmd.info as? T` per command, to recompute an image constant. Keep the mask and the __TEXT load address in the per-file segmentMap swiftdc already caches (MachOSegmentMap.swift:133-141).

Evidence: measured-microbenchmark. Expected gain: 0.45 to 0.55% of instructions on a', a and b. Basis: profile share; cmopkg modes strip/strip-cached: 14,271,076,121 instructions for 1M calls as written (14,200 a call), 14,217,358,149 with -cross-module-optimization (the flag does not help: the cost is the type-erased sequence and the cast), 51,316,205 with the mask read once (7 a call).

Risk and how to A/B: Low. The mask is a pure function of header and load commands. The dyld-cache branch is untouched. The bit-55 canonical-address branch of stripPointerTags (:90-95) must be copied, not only the mask, and an arm64e fixture with tagged pointers must be in the blast radius. A/B: `/usr/bin/time -l swiftdc disasm <SYN> --structured` and `xrefs <SYN> --unreferenced`, old against new, cmp outputs.

## generics-cmo-4: ASCII-guarded trims and splits in place of Foundation's generic trimmingCharacters/components, and hoist per-call CharacterSets

Where: trimmingCharacters(in:) at Structurer.swift:2368, :2371 (ControlFlowStructure.decode), ValueTracking.swift:2290, Disassembler.swift:22427 (firstRegister), Structurer.swift:1930; components(separatedBy:) at SwiftIdioms.swift:63, :87, Structurer.swift:761, Pseudo.swift:132; CharacterSet(charactersIn:) built per call at Disassembler.swift:22427 and Structurer.swift:1930. On a': 0.59% + 0.42% + 0.17%; a: 0.54 + 0.41 + 0.11; b: 0.19 + 0.01 + 0.11

Mechanism: Same as candidate 1: Foundation StringProtocol entries with no inlinable body, which cannot be specialized into swiftdc, plus a CharacterSet allocated on each call. In-module helpers with the same ASCII guard and Foundation fallback keep results identical; the CharacterSets become static lets.

Evidence: profile-attributed. Expected gain: 0.6 to 0.9% of instructions on a and a', about 0.3% on b. The static-let hoist alone is about 0.15%. Estimated from profile shares assuming the reduction measured for candidate 1; not benchmarked.

Risk and how to A/B: Low with the guard and a differential test. trimmingCharacters(in: .whitespaces) also trims Unicode spaces, so any non-ASCII byte must take the Foundation path. Land separately after candidate 1. A/B: same commands as candidate 1.

## generics-cmo-5: Build every module with -cross-module-optimization, from the command line

Where: Dependency generics swiftdc reaches: swift-demangling DemanglingPrinter<Target, SomeNode> (Sources/Demangling/Node/Printer/NodePrinter.swift:21, entered via DemanglingNode.swift:135-137 from Disassembler.demangle Disassembler.swift:22455), MachOKitExtensions readElements, MachOKit infos<T>. The printer runs unspecialized (no `specialized` frames; protocol witness for DemanglingNode.children.getter and _swift_getGenericMetadata under printName): 1.93% a', 2.67% a, 3.15% b

Mechanism: SwiftPM release passes -O -whole-module-optimization and the driver adds -enable-default-cmo (conservative mode, lib/Frontend/CompilerInvocation.cpp:3393-3394), which skips large generics and any function calling a non-public one (CrossModuleOptimization.cpp:646-651, :707-714). -cross-module-optimization (CompilerInvocation.cpp:3391-3392) serializes every generic function and makes private callees public (:652-658, :707-722), so the client specializes them. It must reach the dependency modules, so it has to be `-Xswiftc -cross-module-optimization` on the build command; unsafeFlags in swiftdc's manifest would only reach swiftdc's own two modules and would bar its library products from versioned use. It cannot help Foundation, the stdlib or C code. Package CMO is not applicable (needs library evolution, one package: CompilerInvocation.cpp:3399-3411).

Evidence: inferred. Expected gain: 1 to 2% of instructions on a' and b, possibly under 1%. Ceiling is the printer's 1.9-3.2% plus candidate 2's 0.8%, of which only part is generic overhead. The mechanism is measured in cmopkg (127.4G to 2.27G on the byte read; no change on the AnySequence lookup); the effect on swiftdc is not, because building the package was out of bounds.

Risk and how to A/B: Medium. Full rebuild of all dependencies including swift-syntax (about 5 minutes in a new scratch path), larger binary, a HelpHidden flag (Options.td:1260-1262) that every release script and the gate would have to pass. Output should not change but the whole blast radius must prove it. A/B with no source change: `swift build -c release --scratch-path .build-release-cmo -Xswiftc -cross-module-optimization`, alternate binaries three rounds on serial `disasm <SYN> --structured` and `xrefs <SYN> --unreferenced`, instructions retired, cmp. If under 1%, record a DEAD END; candidates 2 and 3 get the measured part without the flag.

## generics-cmo-6: Build Capstone at -O2 instead of the -Os the swiftbuild backend uses for C in release

Where: Ccapstone target, reached from CapstoneEngine.disassemble Capstone.swift:82. Capstone's own code is 4.5% inclusive on a', 5.4% a, 6.2% b, 2.0% c

Mechanism: .build-release/manifest.pif sets GCC_OPTIMIZATION_LEVEL = s for the Release configuration (Swift gets -Owholemodule). -Os holds back inlining in Capstone's table-driven decoder and printer. A side finding from reading which switches SwiftPM passes; not a specialization matter.

Evidence: inferred. Expected gain: 0.2 to 0.6% of instructions on a and b, guessing 5 to 10% of Capstone's time. Not measured.

Risk and how to A/B: Low. A C flag on the command line (`-Xcc -O2`), no source or manifest change, slightly larger binary. Keeps Capstone, so it is not the hand-decoder DEAD END. A/B: `swift build -c release --scratch-path .build-release-o2 -Xcc -O2`, then instructions retired on `disasm <SYN> --structured` and `xrefs`, cmp outputs.

## generics-cmo-7: Measured no: existentials, `any`, closure arguments, @inlinable and exclusivity flags inside swiftdc's own module

Where: SwiftDecompilerCore as a whole. On a': swift_dynamicCast 0.16%, boxed-existential helpers under 0.05%, swift_allocBox 0.02%; witness/generic runtime 1.0-1.4% and metadata runtime 1.4-2.1% on all workloads, with the dependency generics of candidates 2, 3 and 5 as their named callers; swift_beginAccess 0.5-0.8%. disassembleStreaming<T> Disassembler.swift:1237 runs unspecialized from the CLI but touches T once per function (:1553)

Mechanism: All hot swiftdc code is one module under WMO, so every body is already visible to the specializer (OptimizationTips.rst:366-375); the closure-taking hot functions already appear as `specialized ...` (for example ValueTracer.transfer). @inlinable, @usableFromInline, @_alwaysEmitIntoClient, @_specialize or `some` for `any` inside Core would change nothing measurable. hasPrefix/hasSuffix are native stdlib (StringLegacy.swift:124, :142). -enforce-exclusivity=unchecked and -Ounchecked need unsafeFlags or -Xswiftc and remove safety checks.

Evidence: profile-attributed. Expected gain: None worth taking: under 0.3% for existentials and closures; at most 0.5-0.8% from turning off exclusivity checks, which is not recommended for a soundness-first project.

Risk and how to A/B: Not proposed. Listed so these are not tried: attribute churn in Core has no target, and the unchecked flags trade a safety check for under 1%.

## arc-ownership-1: Read facts by projection, not through the `facts` getter

Where: Sources/SwiftDecompilerCore/Disassembler.swift:102 (`public var facts: Facts { factBox?.facts ?? Facts() }`) and its 92 `.facts.<field>` read sites (17 arcIdentityContract, 9 namedABIContract, 8 bodyProjectsBoxedExistential, 6 each nonThrowingABIContract / bodyPreservesSwiftError / calleeRole). Hot ones: Disassembler.swift:14719-14723 and :14849-14856 (whole-function flag passes in enrichCallArguments), CFG.swift:75 (`endsExecution`, called per instruction from FunctionCFG.swift:83), Pseudo.swift:352. Profile (my incl.py over the raw samples): frames `Instruction.facts.getter` + outlined copy/destroy of `Instruction.Facts` + `Facts ==` are 4.96% of busy on a' serial SYN, 4.58% a parallel, 4.58% b xrefs, 5.73% c json, 5.93% c' listing. Of the a' 4.96%: 1.41% is charged to decode lines (candidate 2), 1.06% to the enrich flag-pass lines, 0.45% to FunctionCFG.swift:83, 1.03% to enrichCallArguments with no line. Overall, value witnesses of Instruction/Instruction.Facts issue 38-39% of all retain/release leaf samples (5.98% of busy on a' and b, 6.55% on c).

Mechanism: `Facts` is 472 bytes with 33 reference-counted fields (27 optional strings or string-bearing enums, 6 arrays). A getter returns its result owned (~/swift/lib/SIL/IR/SILFunctionType.cpp, DefaultConventions::getResult -> ResultConvention::Owned), so `insn.facts.arcIdentityContract` copies all 33 fields out of the box (or builds an empty Facts), reads one byte, and destroys all 33. The struct is too large to copy inline, so each copy and destroy is an outlined helper that calls the value witness (~/swift/lib/IRGen/Outlining.cpp:355-375), which calls swift_bridgeObjectRetain/Release once per field with no nil check (the runtime checks: ~/swift/stdlib/public/runtime/SwiftObject.mm:714-721). np1 disassembly: `Instruction.facts.getter` is 336 instructions and calls `outlined init with copy of Instruction.Facts` and `outlined destroy of Instruction.Facts`; `Instruction.exit.getter` (`factBox?.facts.exit`, Disassembler.swift:107) is 29 instructions and copies only the `Exit?`, because a `let` of a final class is projected in place (ref_element_addr + struct_element_addr). Change: add one computed property per field on Instruction in the shape `hasABIBindingEvidence` (:104) already uses, e.g. `var neverReturns: Bool { factBox?.facts.neverReturns ?? false }`, and change read sites from `insn.facts.x` to `insn.x`. Keep `facts` for sites that need the whole value.

Evidence: measured-microbenchmark. Expected gain: 2 to 3% of retired instructions on SYN (`disasm --structured`, 793.5G serial, and `xrefs --unreferenced`, 687G), about 3% on `disasm FIX --json` (66.31G). Micro-benchmark (bench1.swift, `xcrun swiftc -O -wmo`, `./run1.sh ./bench1 4000 ...`, instructions retired minus setup, per Instruction per pass): the FunctionCFG leader loop reading `facts.neverReturns` costs 2,174; reading `factBox?.facts.neverReturns ?? false` costs 13.8. With `isTrap` included: 3,857 against 2,084. Four flag sets as shipped at :14719 cost 8,702. Estimate: profile Facts share 4.96% minus 1.41% at decode sites minus about a third for rebuild sites (candidate 3). Lower bound by count: 12 whole-function reads x 2,160 x 665,462 instructions = 17G of 793G = 2.2%. Sample shares are time, not instructions, so allow plus or minus a third.

Risk and how to A/B: Very low. Same values, no ordering, no allocation, no unsafe construct, no public API removed. The one way to get it wrong is a wrong default in an accessor (`?? false`, `?? []`, `?? nil`), which the fixture suite pins. A/B: `SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm <toolchain>/lib/swift/host/libSwiftSyntax.dylib --structured` against 793.49G / 793.75G, `cmp` the outputs, then `Tools/blast-radius.sh <base> <new> <out> --real --perf`.

## arc-ownership-2: An `Instruction` initializer path that takes no facts

Where: Disassembler.swift:521 (`facts: Facts = Facts()`) and :534 (`self.factBox = facts == Facts() ? nil : FactBox(facts)`); reached from `instruction(decoded:)` at :3969 on every decode (:1357 pass 1, :1411 closeOverCalls re-decode, :1464 async index, :1559 pass 2, :4024) and from rebuilds that pass no facts (:5741, :5800-5845). Profile: the Facts frames charged to those decode lines are 1.41% of busy on a' (0.31 + 0.19 + 0.49 + 0.32 + 0.06 + 0.04).

Mechanism: The default argument builds an empty 472-byte `Facts` at every call site, the initializer builds a second one for the comparison, the derived `==` walks 47 fields, and both temporaries are destroyed through the value witness (33 release calls each, 6 of them real swift_release calls on the empty-array singleton). None of it is needed when the caller passed nothing. Change: split the initializer into an overload without `facts:` that sets `factBox = nil`, and the existing one with `facts:` that keeps the `==` check. Callers that omit the argument resolve to the first with no source change. Outlined witness calls: ~/swift/lib/IRGen/Outlining.cpp:355-375.

Evidence: measured-microbenchmark. Expected gain: 0.6 to 1.4% of retired instructions on SYN, similar on FIX. Micro-benchmark (bench1.swift, shape of Disassembler.swift:3969 + :508-541): building an Instruction from a decode costs 4,119 instructions as shipped and 456 through an initializer that takes no facts. Lower bound: 2 decodes x 3,660 x 665,462 = 4.9G of 793G = 0.62%; upper bound the profile's 1.41%.

Risk and how to A/B: Very low. The thing to check is overload resolution: a call that passes `facts:` explicitly with an empty value must still store nil, and it does because that overload is unchanged. Output identical. A/B as candidate 1; it also shows on `disasm FIX --json` (66.31G).

## arc-ownership-3: Rebuilds keep the facts box; the closing map of enrichCallArguments stops copying facts twice

Where: The 21 `facts: insn.facts` / `var facts = insn.facts` rebuild sites: Disassembler.swift:5783, :5851, :6417, :11132, :15237-15270, :21006, :21745, :21845, :21866, Pseudo.swift:356. The closing map runs for every instruction: `var facts = insn.facts` (:21006), `var keptFacts = insn.facts` (:21745), and an eager `let untouched = Instruction(..., facts: keptFacts)` (:21746-21752) built even when another branch returns. Profile: part of the 1.03% of busy charged to enrichCallArguments with no line, plus :21007/:21025 at 0.04% each.

Mechanism: Each `insn.facts` is a full owned copy (33 retains), each `Instruction(... facts:)` runs `Facts()`, the 47-field `==`, possibly a FactBox allocation, and two destroys. Two ways to fix. Narrow: a private initializer that carries the old instruction's `factBox` when the facts are unchanged, and build `untouched` only on the paths that return it. Structural: make `Facts` a copy-on-write value holding one optional reference (nil when empty) stored in Instruction in place of `factBox`; then every existing source line still compiles, a copy is one retain, `==` against empty is a nil check, and storing a default into an empty value allocates nothing. Grounding: copy-on-write for large values, ~/swift/docs/OptimizationTips.rst:418-431; isKnownUniquelyReferenced, ~/swift/stdlib/public/core/ManagedBuffer.swift:712; in the benchmark the forwarding is one `@dynamicMemberLookup` subscript over `WritableKeyPath<Fields, T>`, which the optimizer folds to a direct projection for a literal key path (~/swift/lib/SILOptimizer/SILCombiner/SILCombinerApplyVisitors.cpp:333 tryOptimizeKeypathApplication); the measured numbers show it folded.

Evidence: measured-microbenchmark. Expected gain: 0.7 to 1.2% of retired instructions on SYN beyond candidates 1 and 2. Micro-benchmark (bench2.swift): the closing-map shape costs 8,287 instructions per Instruction as shipped and 663 with copy-on-write Facts and unchanged source; the flag passes go 8,702 to 1,749; construction 4,119 to 460. Keep-the-box alone (bench1): a note-only rebuild of calls goes 718 to 471 with 1 call in 16, about 3,950 saved per rebuilt instruction. The closing map alone is 7,600 x 665,462 = 5.1G = 0.64% of 793G. The deferred-`untouched` half of the narrow form is inferred, not measured. Done alone, the structural form would take most of candidates 1 and 2 too, but a read still costs about 440 against 14 for a projection, so candidate 1 stays worth doing.

Risk and how to A/B: Narrow form: low; prove it by mutating the private initializer to drop the box and watching a facts-carrying render test fail. Structural form: medium. `Facts` is public and its 47 members become forwarded; `==` must stay semantic (a boxed value whose fields are all default equals empty); a non-literal key path would fall to the slow runtime path. Memory neutral (one pointer either way). Output must be byte-identical; A/B as candidate 1.

## arc-ownership-4: Basic blocks as slices of the function's instruction array

Where: FunctionCFG.swift:185 (`instructions: Array(function.instructions[block.range])`), reached from 30 `basicBlocks(` call sites (CFG.swift:28, Disassembler.swift:14694, :20828, Structurer.swift:16, :111). Profile: `FunctionCFG.basicBlocks(of:)` plus `destroy for BasicBlock` are 0.58% of busy on a', 0.56% on b, 0.09% on c json. Also AsyncFuncletIndex.swift:667 (`path = previous.instructions + path`) at 0.14%.

Mechanism: `Array(slice)` runs initializeWithCopy on every element (nine retain calls per Instruction), and the block's destroy runs nine releases. An ArraySlice retains the array's buffer once (~/swift/stdlib/public/core/SliceBuffer.swift:17-32, `owner`). Change: hold `ArraySlice<Instruction>` inside the module and keep the public `BasicBlock.instructions: [Instruction]` (CFG.swift:7) as a computed copy for outside callers.

Evidence: measured-microbenchmark. Expected gain: About 0.5% of retired instructions on SYN (`--structured` and `xrefs`), nothing on the array path. Micro-benchmark (bench1.swift, blocks of 8): 533 instructions per Instruction with `Array(slice)`, 17 with a slice. Share from profile attribution.

Risk and how to A/B: Medium. A slice keeps the base array's indices, so any `block.instructions[0]` or offset arithmetic inside the module becomes a trap or, worse, a wrong instruction; every consumer must be read. Close to the DEAD END at docs/PRODUCTION-READINESS.md:26203 (a CFG view in place of async-index instruction arrays): that one concerned the async index's own arrays, this is the general block materialization, but read that entry first. A/B as candidate 1.

## arc-ownership-5: Rewrite passes start from the array and store only the instructions that change

Where: Passes that build `var updated: [Instruction] = []` and append every element, changed or not: annotateReferences Disassembler.swift:5725-5757, annotateCallTargets :5793 and :5847 (two full maps), droppingSelfBranchCallees :5776, the closing map :21000-21900. Profile: whole-Instruction copy/destroy is 4.36% of busy on a' in total, spread over hundreds of lines with none above 0.3%; these passes are a small part of it (analyzeFunctionBody :2676-:2684 lines sum to about 0.2%).

Mechanism: Assigning an array is one retain; the first store triggers one copy-on-write of the buffer. Appending copies each element through the value witness (nine retains) and the old array's release later destroys each (nine releases). Change: `var updated = function.instructions`, then `updated[index] = ...` only for a changed instruction; a pass that changes nothing returns the same buffer.

Evidence: measured-microbenchmark. Expected gain: 0.1 to 0.3% of retired instructions on SYN in total: 0.04% per pass that changes nothing (442 x 665,462 = 0.29G of 793G). Micro-benchmark (bench1.swift, annotateReferences shape): 442 instructions per Instruction appending against 7 in place when nothing changes; 691 against 440 when 1 in 16 changes.

Risk and how to A/B: Low, but each pass is a separate edit and loops that read `instructions[index + 1]` while writing must read the old array. Not worth doing before candidates 1 to 3. A/B as candidate 1.

## arc-ownership-6: A three-reference `Instruction`: rare fields and facts behind one box

Where: The struct itself, Disassembler.swift:50-103: 176 bytes, nine reference-counted words (text, annotation, callArguments, callSelf, sourceType, detail.operands, calleeDisplayName, callee, factBox). Profile: outlined copy/destroy of whole `Instruction` is 4.36% of busy on a' (1.68 init-with-copy, 1.47 + 0.75 destroy, 0.46 initializeWithCopy).

Mechanism: np1's `outlined init with copy of Instruction` is 15 instructions that load the witness table and `blr` to initializeWithCopy (Outlining.cpp:355-375), which makes nine retain calls, most on nil. Keeping address, text, controlFlow, branchTarget, resultConsumed and detail inline and moving annotation, callArguments, callSelf, sourceType, calleeDisplayName, callee and the facts behind one optional final-class box (computed getters of the same names) makes a copy three retain calls and shrinks the struct to about 88 bytes.

Evidence: measured-microbenchmark. Expected gain: 1 to 2% of retired instructions on SYN, inferred. Measured part (bench2.swift): copy plus destroy of one Instruction is 441 instructions with the shipped layout and 200 with the three-reference layout. Not measured: how much of the 4.36% remains after candidate 1, since the benchmark shows the getter path also copies the whole Instruction (cfgGetter calls `outlined init with copy of Instruction`; the projection version does not).

Risk and how to A/B: Medium to high. Every annotated instruction pays an allocation per rebuild, and calls are rebuilt many times, so the gain can invert on call-dense code. It is a layout change to the central public type. Decide only after candidates 1 to 3 land and a fresh profile. A/B as candidate 1 plus peak footprint on `disasm FIX --json` (199 MB), which should fall.

## arc-ownership-no-1: Checked, no gain: borrowing parameters, Span or indexed loops over [Instruction]

Where: Every `for insn in function.instructions` loop that hands the element to a non-inlined function (FunctionCFG.swift:76, Disassembler.swift:5728, :14820 and similar).

Mechanism: The optimizer already replaces the element's `load [copy]` with `load_borrow` when nothing writes the array during the loop (~/swift/SwiftCompilerSources/Sources/Optimizer/FunctionPasses/CopyToBorrowOptimization.swift:14-26), and parameters are guaranteed by default. The copies in the profile come from getters that return an owned value (candidate 1), not from iteration.

Evidence: measured-microbenchmark. Expected gain: None. bench1.swift: `for insn in instructions where opaqueUse(insn)` costs 11.0 instructions per element and `instructions[index]` costs 10.9.

Risk and how to A/B: None; do not spend time on `borrowing`, `Span` or `withUnsafeBufferPointer` for these loops.

## arc-ownership-no-2: Checked, do not use: a `_read` accessor for `facts`

Where: Disassembler.swift:102, as an alternative to candidate 1.

Mechanism: The `_read` coroutine is not inlined across the `filter` closure. Its ramp calls swift_coroFrameAlloc for a 944-byte frame and memcpys the 472-byte value into it (disassembly of `Instruction.factsBorrowed.read` in bench1; runtime entry ~/swift/include/swift/Runtime/RuntimeFunctions.def:2197). It saves the 33 retains and releases but pays a malloc, a memcpy and a free per read.

Evidence: measured-microbenchmark. Expected gain: Worse than candidate 1 by two orders of magnitude per read. bench1.swift, four flag sets: getter 8,702, `_read` 4,360, `_read` in one indexed pass 2,726 (about 680 per read), projection about 14 per read.

Risk and how to A/B: Underscored accessor, heap allocation per read. Rejected.

## arc-ownership-no-3: Checked, not applicable: Unmanaged, unowned(unsafe), withExtendedLifetime, ~Copyable, closure contexts, uniqueness copies

Where: Whole tool. Retain/release leaf samples issued directly by compiled swiftdc code are 3.4% of busy on a' and flat; the largest non-Instruction struct witnesses are ValueTracer.State 0.21% and CalleeRegisterSummary 0.19%; the 214-plus local closures of enrichCallArguments total 0.31% in retain/release; `_NativeDictionary.copy()` and `_NativeSet.copy()` (copies from non-unique storage) are 0.16%.

Mechanism: OptimizationTips.rst:510-551 (unmanaged references) needs a class reference reloaded in a hot loop, and the profile shows none. ~Copyable and `consuming` would require rewriting the rebuild pipeline around a public, Sendable, array-stored type. The 1.5% under `_copyOrMoveAndResize`/`copyAndResize` and 1.95% under `_ArrayBuffer._consumeAndCreateNew` are growth, not uniqueness (largest caller StructuredInsn.writtenRegisterKeys, MachineDetail.swift:223, 0.28%); that is the collections topic. Retain/release inside string routines (2.1-2.6% of busy; Foundation `_range(of:anchored:backwards:)` alone 1.65%) belongs to the strings topic. FactBox, DemangleCache and TextSection are already final. Exclusivity checks are 0.5-0.8% and removing them drops a safety check.

Evidence: profile-attributed. Expected gain: None worth the risk: every item is under 0.4% of busy or has no site.

Risk and how to A/B: Unsafe constructs with no provable local invariant and no measurable return. Not proposed. Related prior work: 13fe3d5b introduced the facts box; ce596d38, 152df1b5 and 41e998d0 already removed CalleeRegisterSummary's copy traffic; nothing in the speed log reads facts by projection or splits the initializer.

## collections-hashing-1: Set the ASCII/NFC flag on demangled names so they hash and compare on the fast path

Where: Every node.print(using:) result, first Disassembler.demangle (Disassembler.swift:22525, :22527 at 815cc8dd; 25 print sites in Sources). The names are keys at SplitSignatureCache.value (SwiftIdioms.swift:590-595), PrintedNameBridge (EntitySignature.swift:702-705, :711-714, :732), cPrototype (Pseudo.swift:1680), ReferenceResolver.name(at:ownedBy:) (Disassembler.swift:7125). Samples under _withNFCCodeUnits: 5.32% of busy on SYN --structured serial, 3.98% parallel, 3.98% on xrefs, 0 on FIX.

Mechanism: swift-demangling 0.7.6 builds identifier text with String(copying: UTF8Span(unchecked:)) (DemanglerRuntimeSelection.swift:76, :95; NodeStore+BufferView.swift:140). UTF8Span.init(unchecked:isKnownASCII:) defaults isKnownASCII to false (stdlib/public/core/UTF8Span.swift:57-66) and String.init(copying:) copies that bit (UTF8Span.swift:220-224). Appending keeps self.isASCII && isASCII (StringStorage.swift:662-663), so the whole printed name is unflagged. String.hash(into:) then skips its one-call combine(bytes:) path (StringHashable.swift:21-29) and runs an NFC quick check plus one Hasher.combine(UInt8) per byte (StringHashable.swift:48-57, StringNormalization.swift:88-135). The same flag gates String.hasPrefix/hasSuffix (StringLegacy.swift:125, :143) and the length early-out in == (StringComparison.swift:106-123). Fix: String(decoding: printed.utf8, as: UTF8.self) once per printed name (demangle is memoized), or pass isKnownASCII: true / call checkForASCII() in the dependency.

Evidence: measured-microbenchmark. Expected gain: SYN --structured: 3.5 to 4.5% of instructions serial (28 to 36G of 793.5G), 3 to 3.5% parallel; xrefs --unreferenced 3 to 3.5%; FIX 0. Estimated as 86% of the measured share: bench/strkeys reproduces the demangler's construction, shows flag byte 0x30 (the value lldb reads from np1 at SplitSignatureCache.value: 1,589 of 1,613 large keys) and measures a cache hit at 16,941 instr unflagged against 2,438.5 flagged; hasPrefix 372 against 98; == 388 against 136.

Risk and how to A/B: Very low. Bytes are identical and String equality and hashing are already canonical-equivalence based, so no lookup or output changes. Names with real non-ASCII identifiers keep today's behaviour. One transient copy per distinct symbol. The dependency-side fix needs an upstream PR or a fork (swift-demangling is an upstream pin). A/B: wrap the print at Disassembler.swift:22525/22527, SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm libSwiftSyntax.dylib --structured, expect 793.5G to 757-766G, cmp outputs; rerun lldb -b -s lldb-flags.txt and see 0x30 become 0xf0.

## collections-hashing-3a: Return register read/write sets as a 64-bit mask instead of Set<String>

Where: PhysReg.key (MachineDetail.swift:44-53), readRegisterKeys / writtenRegisterKeys (MachineDetail.swift:207-237) and their test/subtract/intersect callers: AsyncHardwareFrames.swift:24-46, LoopCarriedRegisters.swift:88, CallerFrameReach.swift:212, ValueTracking.swift:2258, :2293, :8739, CalleeRegisterSummary.swift:731-786, :1063, :1673, :1859, :3063, :3152-3177. Samples under the three getters: 1.95% (SYN structured serial), 2.44% (parallel), 2.57% (xrefs), 2.43% (FIX json).

Mechanism: Each call interpolates "x\(n)" (integer-to-ASCII plus string building), allocates a Set, and SipHashes each key through String.hash(into:) (StringHashable.swift:21-27, Hasher.swift:295); subtract then hashes again and pays Dictionary/Set backward-shift deletes (HashTable.swift:467-473). A bit per register in a UInt64 needs none of it. RegisterSet.swift already does this for argument registers.

Evidence: measured-microbenchmark. Expected gain: 1.5 to 2.3% of instructions on every workload (most of the 1.95 to 2.57% under the getters). bench/regstate: writtenRegisterKeys as Set<String> plus frames.subtract 2,232 instr/op against 49.7 as a mask.

Risk and how to A/B: Low. Masks iterate in ascending register order, so hash order cannot leak. .other registers (Capstone ids) are outside the 64 slots and must stay excluded as the getters exclude them today (gpr and sp only). A/B: blast-radius --real --perf shows no diff; instructions on xrefs libSwiftSyntax --unreferenced 687G, expect -10 to -16G; disasm FIX --json 66.3G.

## collections-hashing-3b: Replace the async funclet index's four String-keyed register maps with 32-slot tables

Where: AsyncFuncletIndex.swift:895-912 (pages, held, contexts, tasks: [String: …]), the per-call clear loop at :1023-1026 (18 registers x 4 dictionaries by interpolated key), and the per-instruction lookups at :1046-1060, :1162. Hashing and key building below AsyncFuncletIndex.build: 1.56% of busy (SYN serial), 1.86% (parallel), 1.99% (xrefs), 0.95% (FIX json); part of that is address-keyed.

Mechanism: Same as 3a: interpolation, String SipHash, table probe and backward-shift delete per register per call, against an indexed slot and a mask clear.

Evidence: profile-attributed. Expected gain: SYN structured 1.2 to 1.8%, xrefs 1.5%, FIX 0.7%. Estimated from the attributed share less the address-keyed part, with the per-operation ratio measured in bench/regstate (String keys 75,472 instr per clobber loop, dense 233).

Risk and how to A/B: Low to medium. build is a long function (AsyncFuncletIndex.swift:746 onward) on the serial driver thread; absent entries must stay absent. A prior DEAD END replaced its instruction arrays with a CFG view (PRODUCTION-READINESS.md:26203): this change is different, it only retypes four local maps. A/B: instructions on SYN --structured serial and xrefs; output cmp.

## collections-hashing-3c: Key the preservation state by register index: dense table plus masks

Where: PreservationFrameRegisterStorage (FrameRegisterFacts.swift:29-33: exact, aliases, finite), State.setRegister and provenAllocations (CalleeRegisterSummary.swift:2024-2027), installPreservation / copyPreservation / mergedPreservation (FrameRegisterFacts.swift:127-200), Preservation.applyCall (:2366-2427, 43 setRegister calls per call site), Value.entry(String) (:1879). Attributed rows: applyCall 0.95 to 2.05%, analyze 0.59 to 1.12%, selfRegisterFlow 0.32 to 0.73%, exitValues 0.28 to 0.44%, intersectingExact, installPreservation, apply, applyTransfer: about 3.3% (SYN serial), 5% (xrefs, FIX json).

Mechanism: setRegister does four hashed operations on four String-keyed tables, each on a freshly interpolated key; applyCall repeats it 43 times. The tracer got the typed-key treatment in 7df2b65d (351.6G to 309.7G on Clarc); the preservation pass did not. A dense 64-slot table with presence, alias, finite and proven masks removes the hashing and lets the clobber loop touch only live registers.

Evidence: measured-microbenchmark. Expected gain: 2.5 to 4.5% of instructions on every workload. bench/regstate reproduces the applyCall clobber loop: 75,472 instr per call site with String keys, 35,525 with a one-byte key in the same dictionaries, 233 dense.

Risk and how to A/B: Medium: a large mechanical edit (about 90 string-key uses in CalleeRegisterSummary.swift). Absent and .unknown must stay distinct (presence mask). Any place that sorts keys as strings orders x10 before x2 and must keep that order where it reaches output. .other registers need a fallback that cannot alias a slot. A 64-slot table is about 1 KB per live block state; InlineArray is not available (macOS 26 only, package deploys to 15), so use a fixed-count ContiguousArray. A/B: blast radius with no diff; xrefs SYN 687G expect -17 to -31G; FIX --json 66.3G expect -1.7 to -3G; audit baseline unchanged.

## collections-hashing-4: Dense register table in the value tracer's state

Where: TraceFrameRegisterStorage.exact: [ValueTracer.Location: AbstractValue] (FrameRegisterFacts.swift:22-24), State.subscript (ValueTracking.swift:1345-1349), intersectingExact (FrameRegisterFacts.swift:76-83), meet (:3435), sameFacts (:3360), snapshot (:3264-3293). Hashing below ValueTracking.swift/FrameFacts.swift frames: 3.42% (SYN serial), 3.60% (xrefs), 3.50% (FIX json); about half is register-keyed.

Mechanism: Machine registers are a closed set of 64, but each read, write and meet goes through Dictionary with a synthesized two-part enum hash, a probe and, on removal, a backward-shift rehash (HashTable.swift:467-473). An indexed slot plus a presence mask does the same with no hashing; the other Location cases stay in the dictionary.

Evidence: measured-microbenchmark. Expected gain: 1 to 1.5% of instructions. bench/tracerreg (Location's 30 cases, two reads and a write per instruction, a call every ninth, a meet per block): 2,483.9 instr per instruction with the dictionary, 863.8 dense (-65%), applied to roughly 1.7% of busy.

Risk and how to A/B: Medium. FrameRegisterStorage requires exact: [Key: Value] (FrameRegisterFacts.swift:15-20), so the protocol changes for both clients. Register iteration goes from hash order to ascending order: check every loop over exactValues. Equality must still treat absent and .unknown as today. A/B: instructions on disasm FIX --json (66.3G, expect -0.7 to -1G) and SYN --structured serial; DeterminismTests.

## collections-hashing-2: Hash a name once in the sharded name caches

Where: SplitSignatureCache.value (SwiftIdioms.swift:590-595), EntitySignatureCache.value (EntitySignature.swift:648-653), PrintedNameBridge.shard (:702-705): the name is hashed once to pick a shard and again inside the shard's dictionary. After candidate 1 these lookups are about 0.8 to 1.5% of busy.

Mechanism: A key struct that stores a UTF-8 byte hash (one Hasher.combine(bytes:), Hasher.swift:404) and feeds only that word to the dictionary, with == by length and memcmp, halves the hashing per lookup and never consults the NFC flag.

Evidence: measured-microbenchmark. Expected gain: 0.2 to 0.4% of instructions on SYN once candidate 1 is in. bench/strkeys: 2,438.5 instr per hit flagged against 1,846 with the hash computed once (-24%). Without candidate 1 it measures 16,941 to 1,848 for these caches alone but leaves the other slow-path sites.

Risk and how to A/B: Low. Byte-wise equality treats canonically equal but differently encoded names as different: a recomputed miss in SplitSignatureCache, a declined lookup in PrintedNameBridge; demangler output is byte-stable. A/B: instructions on SYN --structured serial after candidate 1; output cmp.

## collections-hashing-5: One lookup per frame-fact row update, and no table copy when forgetting rows

Where: StoredFrameFacts (FrameFacts.swift:164-240): a set does three lookups (:168, :176, :179); forget, clearValueStarts and removeComponents (:212-238) mutate rows while iterating it, called at every call instruction (ValueTracking.swift:2987, :3937, :7777; CalleeRegisterSummary.swift:2157, :2219, :2238). Hashing under replace: 0.45% (SYN serial), 0.65% (xrefs); removeComponents 0.41% inclusive, erase 0.38%.

Mechanism: The iterator holds a reference to the dictionary's storage, so the first mutation inside the loop is not unique and copies the whole table (_NativeDictionary.copy(), NativeDictionary.swift:239; 48 of its 128 samples sit at FrameFacts.swift:179). Collecting the offsets first, then mutating, and folding the read into the write removes the copy and two of three hashes.

Evidence: profile-attributed. Expected gain: 0.3 to 0.5% of instructions on SYN structured and xrefs. Estimated from the attributed samples; not benched.

Risk and how to A/B: Low. The same rows are visited; confirm the lostValue callback order does not reach output (ValueTracking.swift:8580 appends to a list). A/B: instructions on xrefs SYN; blast radius with no diff.

## collections-hashing-6: Small reserve and index wins: intersectingExact, Capstone span results, FunctionCFG leaders

Where: FrameRegisterFacts.intersectingExact (FrameRegisterFacts.swift:76-83, grows result from empty: 88 resize samples); CapstoneEngine.disassemble (Capstone.swift:84, results appended with no reserve: 198 samples, 0.22%); FunctionCFG.init (FunctionCFG.swift:72, :76, :114: a Set of every instruction address and a Set of leaders probed per instruction: 0.26 to 0.34% hashing).

Mechanism: Array and Dictionary double on growth and rehash or copy every element each time (_copyOrMoveAndResize, _consumeAndCreateNew); a reserve at a known count does one allocation. Addresses in a function are sorted, so a [Bool] by instruction index and a binary search replace two hash sets.

Evidence: profile-attributed. Expected gain: 0.1 to 0.3% each; intersectingExact disappears anyway with candidates 3c and 4.

Risk and how to A/B: Low. The Capstone reserve is per span, not the whole-image reserve recorded as a DEAD END (PRODUCTION-READINESS.md:19980), but it is close: measure peak footprint as well as instructions. A/B: instructions and footprint on SYN --structured serial.

## collections-hashing-negatives: Checked and not worth doing: custom hashers, sorted(), bounds checks, ContiguousArray, InlineArray, Span

Where: ValueTracer.Location hashing (ValueTracking.swift:1137-1186); every sort frame; swiftdc's own compiled code; hot arrays of structs and enums.

Mechanism: A packed one-word hash(into:) for Location measured 8% on the tracer shape (2,483.9 to 2,274.4 instr): the cost is the table, not SipHash. _rawHashValue(seed:) (Hashable.swift:132-146) gives the one-shot path but is an underscored requirement. sorted() is 0.13% of busy. Own code is 5.3 to 7.6% of leaf time with no function over 1.0% self, so there is no indexed loop to hoist a bounds check from. ContiguousArray differs from Array only for class or @objc elements (docs/OptimizationTips.rst:228-237). InlineArray needs macOS 26 (InlineArray.swift:106, utils/availability-macros.def:51) and the package deploys to macOS 15. Array growth (2.9% inclusive) is mostly text.split results in the text parsers, a strings-topic fix.

Evidence: measured-microbenchmark. Expected gain: None: under 0.3% for the custom hash, 0 for the rest.

Risk and how to A/B: Not proposed. Recorded so they are not retried.

## strings-1: Give demangled names their ASCII flag back (swift-demangling builds every identifier with isASCII/isNFC clear)

Where: Cost lands in SplitSignatureCache.value(for:parse:) SwiftIdioms.swift:588-607 (3.19% incl of busy samples in a' serial structured, 2.67% in b xrefs), PrintedNameBridge.signature(printing:) EntitySignature.swift:731 (2.96% / 2.40%), cPrototype(of:) Pseudo.swift:1680, ReferenceResolver.name(at:ownedBy:) Disassembler.swift:7125, and every hasPrefix, == and dictionary lookup on a demangled name. Profile: _StringGutsSlice._normalizedHash is 5.36% of busy samples in a', 4.01% in b, 0 on the FIX workloads; 99% of it is _withNFCCodeUnits. The cause is in the dependency, not swiftdc: .build/checkouts/swift-demangling 0.7.6 (arrived with 44845d77, 2026-12-29), Sources/Demangling/Main/Demangle/DemangleInterface.swift:127 selects .prevalidatedCopying for known-ASCII input on macOS 26+, and DemanglerRuntimeSelection.swift:76 and :95 build text with String(copying: UTF8Span(unchecked: spanBytes)).

Mechanism: UTF8Span.init(unchecked:isKnownASCII:) defaults isKnownASCII to false (~/swift/stdlib/public/core/UTF8Span.swift:59) and String.init(copying:) passes it to _uncheckedFromUTF8(_, isASCII:) (UTF8Span.swift:220-224), so each identifier is a native all-ASCII String with isASCII and isNFC clear. The printer appends those pieces, and append keeps isASCII only if both sides have it (StringStorage.swift:663), so every printed name and everything appended to or interpolated from it stays unflagged. The stdlib fast paths test the flag, never the bytes: String.hash(into:) hashes bytes in one call only if isNFCFastUTF8 (StringHashable.swift:21-29), else _fastNFCCheck over every scalar plus one hasher call per byte (StringNormalization.swift:75-104); hasPrefix/hasSuffix fall to starts(with:) over Characters (StringLegacy.swift:124-158); == loses the length check and memcmp (StringComparison.swift:100-126). Fix, in order of preference: (1) in the dependency pass isKnownASCII: true at DemanglerRuntimeSelection.swift:76 (that case is selected only when the whole input is known ASCII) and isKnownASCII: ownedBytes.allSatisfy { $0 < 0x80 } at :95; (2) set the dependency's own switch once at CLI start, @_spi(Internals) import Demangling; DemanglingRuntimePath.forcesLegacyPath = true, which is exactly what was measured; (3) re-flag in swiftdc where printed text enters (Disassembler.demangle, Disassembler.swift:22525, and about 20 other .print(using:) sites) with s.withUTF8 { String(decoding: $0, as: UTF8.self) }. String(Substring(s)), s + "x" and "\(s)" do not repair the flag (bench_flags base).

Evidence: measured-microbenchmark. Expected gain: Measured end to end on the frozen np1, one run each, via DEMANGLING_FORCE_LEGACY_PATH=1 (read by the dependency at launch; selects validating String(decoding:) materialization, which sets the flags). SWIFTDC_SERIAL=1 np1 disasm libSwiftSyntax --structured: 787,643,935,141 -> 746,418,320,613 instructions (-5.23%), footprint 241.5 -> 231.5 MB, output cmp-identical (sha256 7e3e4ee8...). SWIFTDC_SERIAL=1 np1 xrefs libSwiftSyntax --unreferenced: 697,113,429,137 -> 658,686,929,485 (-5.51%), 226.4 -> 232.1 MB, cmp-identical (sha256 6894552d...). About 0 on the FIX workloads. Micro-benchmark bench_flags.swift (20,000 real libSwiftSyntax names, 155 bytes average, built the demangler's way versus String(decoding:); 400,000 operations per mode, base 5,201,990,616): Hasher.combine(name) 6,953 vs 901 instructions per call (7.7x); the SplitSignatureCache lookup copied from SwiftIdioms.swift:588-607 15,312 vs 2,410 (6.4x); two hasPrefix as at Pseudo.swift:1421/:1430 1,728 vs 176 (9.8x); == of two different names 246 vs 51 (4.8x). probe.swift checked 38 other ways of building an ASCII string; all set the flag, so the demangler is the only source found. A fix that keeps the modern path (option 1) should gain slightly more than measured, because the legacy path also gives up cheaper input borrowing.

Risk and how to A/B: Low. The flag changes which path a comparison or hash takes, never its result; two whole-image outputs are byte-identical. Determinism and memory unaffected. Option 1 needs an upstream release or an eighth fork pin (swift-demangling is upstream by version today). Option 2 uses SPI and a process-wide switch that must be set before the first demangle. Option 3 costs one copy per distinct symbol and is easy to miss at a new print site. A/B: already reproducible without a build with ab/run.sh and ab/run-xrefs.sh; after a fix, release build, same two commands without the variable, expect at most 746.4G and 658.7G, cmp the outputs. Timing-free guard: for an ASCII $s symbol, demangle(symbol)!.utf8Span.isKnownASCII is true (String.utf8Span reports _guts.isASCII, UTF8Span.swift:272); it is false today.

## strings-2: Search names and instruction text by bytes instead of Foundation's Character-at-a-time contains / range(of:)

Where: Every x.contains("literal") and x.range(of: "literal") on a String in the 86 files that import Foundation: 187 and 110 source sites in Sources/. Profile, busy inclusive samples under Foundation's StringProtocol.range(of:options:range:locale:): 18.87% a' serial structured, 16.53% a parallel, 13.67% b xrefs, 16.39% c json, 18.28% c' listing (about half arrives through Foundation's StringProtocol.contains). It is a long flat tail of call sites: knownLanguageArity Pseudo.swift:1438 1.38%, swiftCallArgumentLayout Disassembler.swift:11325 0.88%, setterLayoutName :10881 0.77%, annotateReferences :5736 0.59% (insn.text.contains(";")), swiftAccessorProperty Pseudo.swift:2064-2065 1.03%, signatureReturnsValue Structurer.swift:186 0.54%, isCoroutineRamp Disassembler.swift:13654-13655 0.88%, signatureKnown Structurer.swift:160 0.50%, terminalTargets CalleeRegisterSummary.swift:1213 0.50% (insn.text.contains("x30")), and about 70 more between 0.04% and 0.45% (range-sites-a-serial.txt). It also accounts for most of the profile's top leaves Substring.subscript.getter, Substring.index(_:offsetBy:), String._uncheckedFromUTF8 and _allASCII, and for 4,407 of the 6,634 'unsymbolicated' samples in a' (the ??? frames sit directly under Foundation's _range).

Mechanism: With Foundation imported, a string-literal argument resolves to Foundation's generic StringProtocol.contains<T: StringProtocol>(_:) and range<T>(of:options:range:locale:). The np1 samples show its body: BidirectionalCollection._range(of:anchored:backwards:) walks the haystack as a Substring one Character at a time: Substring.subscript (grapheme breaking, then a Character built through _uncheckedFromUTF8 and _allASCII; ~/swift/stdlib/public/core/Substring.swift:406-417), Substring.index(_:offsetBy:), and a Character == that is String == (StringComparable.swift:71, _stringCompareWithSmolCheck). No NSString bridge and no ICU are involved any more; it is simply a naive Character search. The change is one new file of module-internal, non-generic overloads (contains(_ other: String) and range(of other: String) on String and on Substring) that win overload resolution over Foundation's generic ones, so no call site changes; they run memmem over the UTF-8 bytes. Exactness: the byte answer is returned only when it is provably the Character answer, otherwise Foundation is called by its full signature. Proof: (1) for a needle of ASCII bytes other than CR, LF, K, ; and backtick, a haystack Character equals a needle Character only if it is that single scalar (the only scalars canonically equal to an ASCII scalar are U+212A, U+037E and U+1FEF, re-derived from the running stdlib by the check), so every Character match is a byte match; (2) two ASCII scalars always have a grapheme break between them, CR LF aside, so a byte match with ASCII neighbours or string ends is Character-aligned and is the first match; (3) anything else (non-ASCII neighbour, one of the five bytes with a non-ASCII haystack, non-ASCII or empty needle, non-contiguous storage) asks Foundation. beebee45 and the comment at Pseudo.swift:1364 fixed single sites this way; this fixes the class.

Evidence: measured-microbenchmark. Expected gain: 12 to 17% of instructions on a' (SYN --structured), 9 to 13% on b (xrefs), 12 to 16% on c (FIX --json). Estimated as the inclusive sample share, less the 0.70% that is the .regularExpression form, times the 97% the micro-benchmark removes, discounted for sites the overloads do not reach (range(of:options:), range(of:range:), 14 non-literal sites) and because samples are time, not instructions. Not measured end to end: it needs a build. Micro-benchmark bench_search.swift (command ./bench_search <mode> syn-names.txt np1-filter.txt): 20,000 real libSwiftSyntax names times the ten needles of the hot sites, twice, plus 305 real instruction texts times "x30", ";", "symbol stub for: ", 200 times = 583,000 searches. base 4,028,216,507; Foundation 31,363,499,725 (46,887 instructions per search); byte overloads 4,752,080,870 (1,242 per search; 948 in the first build before the mutation switches were added). Same 94,592 hits. Differential check: 200,915 corpus comparisons of contains and of range offsets, 0 mismatches; 300,000 adversarial strings over combining marks, ZWJ, CR LF, Kelvin sign, Greek question mark, a prepend character, emoji and regional indicators, 0 mismatches (215,816 took the Foundation fallback). Each guard removed in turn turned the check red (MUT=neighbour, MUT=special, MUT=crlf). The benchmark also prints which overload the compiler picks: the shadow for contains(" : "), contains("."), contains(variable) and range(of: " : "); not for contains(Character), contains { closure } or range(of:options:); a Substring receiver needs its own overload.

Risk and how to A/B: Medium-low. Correctness is exact by the argument above and the fallback is Foundation itself; the fast path covers every name in libSwiftSyntax (all ASCII) and annotation text with the arrow or ellipsis unless the match touches a non-ASCII byte. The main cost is maintenance: a shadow overload is invisible at the call site, so it needs a header comment and the differential test; the alternative, an explicit containsBytes at about 300 sites, is a larger diff and easy to forget in new code. Determinism unaffected, memory slightly lower, memmem exists on Darwin and Glibc. A/B: add the file, swift build -c release --scratch-path .build-release, then SWIFTDC_SERIAL=1 swiftdc disasm SYN --structured, swiftdc xrefs SYN --unreferenced and swiftdc disasm FIX --json against np1 (787.6G, 697.1G, 66.3G); expect roughly -95G, -65G and -8G with cmp clean, then Tools/blast-radius.sh --real --perf with zero changed lines. The guarding test is the check mode with the three mutations as its Tools/mutate.py table.

## strings-3: Stop compiling regex literals on every call

Where: Regex.init is 1.51% incl of busy samples in a' and 1.48% in b; matching is 1.18% and 0.69% (0.2% total on c). By call site in a': tupleElements(ofParameter:) Disassembler.swift:13319 and :13333 (36% of Regex.init), movesOnlyDeadOrReownedArguments :9799 (19%), swiftCallArgumentLayout :11375 and :11385 (21%), hasTwoLeadingTupleResultBuffers :11027 (8%), genericParameterNames :11283 (5%), one inlined into enrichCallArguments (11%). Matching is mostly Foundation's .regularExpression in strippedCallee Pseudo.swift:1167 (34%) and :1137 (26%) and head(of:) :1077.

Mechanism: A regex literal type-checks to a call of the Regex initializer (~/swift/lib/Sema/CSApply.cpp:3185-3189, getRegexInitDecl), so the pattern string is parsed and compiled at run time on every evaluation; nothing caches it. Replace the five hot patterns with hand scans over UTF-8 bytes ([A-Z][0-9]* is three lines), each checked against its regex as beebee45 did, or hoist them into nonisolated(unsafe) static lets. For strippedCallee, a byte pre-check skips the regex for almost every name: the suffix pattern can only match a name ending in a double quote, and the effects pattern only one ending in async, throws or a closing parenthesis.

Evidence: measured-microbenchmark. Expected gain: Up to 2.6% of a' and 2.2% of b; hoisting alone gets the 1.5% that is Regex.init. Micro-benchmark bench_scan.swift, the regex of Disassembler.swift:11027 on 1,029 real name heads (base 4,842,648,308): literal in the function body 5,729,660,504, which is 862,000 instructions per evaluation; nonisolated(unsafe) static let 4,855,030,358 (one compile, then about 11,000 per match, at the 10M noise floor); hand scan 4,832,970,571 (below the noise). The hand scan agrees with the regex on all 1,029 heads and 12 edge cases.

Risk and how to A/B: Low for hand scans with a test against the regex. Hoisting is less certain: beebee45 noted a Regex is not Sendable; nonisolated(unsafe) static let compiles, but whether one Regex value may be matched from several threads at once could not be read in this checkout (the engine is in swift-experimental-string-processing, which is not here), and pass 2 is parallel. Close to prior work: beebee45 removed one such regex, and the DEAD END at PRODUCTION-READINESS.md:11577 (a wholeMatch on every call's name, +22%) is the same lesson. A/B per pattern: replace, release build, the same three commands; expect about -12G on a' for the set, cmp clean.

## strings-4: Walk signatures by bytes in topLevelRange and its two siblings

Where: topLevelRange(of:in:) SwiftIdioms.swift:450-478 (1.43% incl a', 1.01% b, 0.68% c json), outermostArgumentListRange(of:) SwiftIdioms.swift:203 (0.68% a', 0.64% b), splitTopLevelArguments(_:) SwiftIdioms.swift:529 (0.66% a', 0.53% b).

Mechanism: Each walks Characters. topLevelRange also does text[index...].hasPrefix(needle) at every index; on a Substring that is the generic StringProtocol.hasPrefix, which is starts(with:) over Characters whatever the flags (~/swift/stdlib/public/core/StringLegacy.swift:84), and every character == "(" is a String ==. A byte walk with memcmp at depth zero gives the same answer when text and needle are ASCII without CR (every byte is then a Character); anything else calls the existing function.

Evidence: measured-microbenchmark. Expected gain: About 1.3% of a' for topLevelRange; about 2.5% for all three if the siblings behave alike (they were not benchmarked, code reading only). Micro-benchmark bench_scan.swift, the function copied verbatim against the byte walk, 20,000 real names times needles " -> " and " : " (base 4,842,648,308): 10,320,700,814 vs 5,124,359,688, which is 137,000 vs 7,000 instructions per call (19x). Identical offsets on 20,011 texts times 3 needles, including operator names, nested arrows and non-ASCII cases.

Risk and how to A/B: Low: same fallback pattern as strings-2. The signature parse is already cached per name (843cd2f8, 9f2d1820), so this speeds the misses and the uncached callers only. A/B: replace the body, release build, a' and b; expect about -10G on a' for topLevelRange alone, cmp clean.

## strings-5: Take register names from a table instead of interpolating "x\(n)"

Where: AsyncFuncletIndex.swift:1023-1027 clears "x\(n)" for n in 0...17 from four [String: ...] dictionaries at every call in the async funclet scan: lines 1024-1025 are 0.58% of busy samples in a' as interpolation and 0.43% as dictionary writes. PhysReg.key MachineDetail.swift:44 ("x\(number)") is 0.69% incl in a', 0.91% in b, 0.73% in c. There are 83 "x\(...)" sites in Sources/.

Mechanism: "x\(n)" runs DefaultStringInterpolation: reserve, appendLiteral, integer to ASCII, append, finish. The result is always a small String stored inline (15-byte capacity, ~/swift/stdlib/public/core/SmallString.swift:81), so 31 of them built once in a static let give the same value for an array read with no allocation or refcounting. What remains afterwards is hashing the String keys, which only integer keys would remove (the larger change 7df2b65d already made for the tracer).

Evidence: measured-microbenchmark. Expected gain: About 1% of a' and of b for the two hot places together. Micro-benchmark bench_regkey.swift, the clobber loop of AsyncFuncletIndex.swift:1023-1027 copied, 200,000 rounds: 8,985,089,386 interpolated vs 5,191,678,308 from a table, which is 44,900 vs 25,900 instructions per call site (-42%).

Risk and how to A/B: Very low: the strings are equal (asserted in the benchmark), so no output can change. A/B: static let gprKeys = (0...30).map { "x\($0)" }, use it in PhysReg.key and the clobber loop, release build, run b first (the async index is 10% of xrefs), cmp clean.

## strings-6: Test an instruction's mnemonic by bytes (isTrap and five like it)

Where: Instruction.isTrap CFG.swift:63-66 (0.86% incl a', 0.76% b, 0.94% c), ValueTracer.mayWriteMemory ValueTracking.swift:8866 (0.57% a'), firstRegister Disassembler.swift:22373 (0.94% a', 1.40% c), parseAdrp :22382 and parsePageOffset :22400 (0.59% each in a'), ControlFlowStructure.decode Structurer.swift:2366 (1.32% a'). Together about 4.9% incl in a'. Collection.split is 6.3% of c for the same reason (annotate, normalizedBody, indirectBranchRegister, firstRegister, parseAdrp).

Mechanism: text.prefix { $0 != " " && $0 != "\t" } walks Characters and returns a Substring; == against a literal is then the generic StringProtocol comparison; split(whereSeparator:) allocates an array of Substrings to read field 1. A scan of the UTF-8 bytes up to the first space or tab with memcmp against the three words gives the same answer; it falls back to the existing code when a non-ASCII byte is in or right after the mnemonic.

Evidence: measured-microbenchmark. Expected gain: 0.8% of a' for isTrap. Perhaps 3% for all six, but only isTrap was benchmarked; the other five are code reading. Micro-benchmark bench_scan.swift, isTrap copied verbatim, 311 real instruction texts, 622,000 calls (base 4,842,648,308): 5,880,220,294 vs 4,879,528,821, which is 1,668 vs 59 instructions per call (28x), same answer on 320 texts including combining-mark cases.

Risk and how to A/B: Low for isTrap. For the other five the better fix is structural (read the mnemonic and first operand from the Capstone detail, or parse them once into the instruction), which touches Instruction and belongs with whoever owns its layout. A/B for isTrap: replace the getter, release build, a', b and c, cmp clean.

## strings-7: Byte-keyed or interned name caches: not now (measured no once strings-1 lands)

Where: SplitSignatureCache.value(for:parse:) SwiftIdioms.swift:588-607 and PrintedNameBridge EntitySignature.swift:702-745: 3.19% and 2.96% incl in a' today, nearly all of it the unflagged-string hash that strings-1 removes.

Mechanism: Each lookup hashes the name twice (once with a Hasher to pick the shard, once inside the dictionary) and compares once. Hashing once and reusing it, or interning names to integer ids, would remove what is left, but interning touches every signature that passes a name through the analysis.

Evidence: measured-microbenchmark. Expected gain: At most about 0.5% of a' for single hashing after strings-1; interning perhaps 1% at a large cost in edits. From bench_flags.swift: a flagged lookup in the copied cache costs 2,410 instructions against 15,312 today, so after strings-1 the two caches together are about 1% of a'. Recorded so it is not proposed from the stale 5.4%.

Risk and how to A/B: Keying a registry by bytes instead of canonical equivalence is finer than String ==; correct for a pure-function cache, but PrintedNameBridge would miss canonically-equal, bytewise-different names. Retake the profile after strings-1 and strings-2 before considering it.

## strings-8: Checked and not worth changing: NSString bridging, ICU, switch over strings, String(format:), trimming, CharacterSet, StaticString, small strings

Where: Whole profile, a' serial structured (incl-misc.txt, incl-a-serial.txt): _bridgeToObjectiveC 0.05%, NSString frames 0.24% and CFString 0.20% (URL.path and file handling only), ICU 0.01%, the 70-literal switch callee in knownCArity Pseudo.swift:1459 0.19%, String(format:) 0 samples (4 sites), trimmingCharacters 0.59%, components(separatedBy:) 0.42%, replacingOccurrences 0.29%, CharacterSet 0.40%, Character.isLetter 0.19%, isWhitespace 0.24%, String(cString:encoding:) 0.13%.

Mechanism: No analysis string crosses the Objective-C bridge and Foundation's search is pure Swift on this OS, so the comment at Pseudo.swift:1364 is out of date on the cause though right on the cost. A switch over string literals lowers to a chain of ==, which is a length check and memcmp once names are flagged. Literals are immortal and flagged ASCII (probe.out), so StaticString would save nothing on a hot path. Register keys and mnemonics already fit the 15-byte inline small-string form.

Evidence: profile-attributed. Expected gain: None: each item is under 0.6% of busy samples and most are under 0.25%. Already done and not re-proposed: demangle memo 73298a3f, signature parse caches 843cd2f8 / 9f2d1820 / 5a933209, callResultBank memo and hand scan beebee45, SDK accessor table by bytes 4636552e, typed tracer Location 7df2b65d. Found in passing, outside this topic: np1 disasm SYN -f BorrowExprSyntax.init (one function, 328 output lines) retired 259.6G instructions at 149 MB, a third of a whole-image run (np1-filter.time).

Risk and how to A/B: None; nothing to change.

## value-representation-facts-view: Read one fact without copying the 472-byte Facts struct

Where: Instruction.facts getter, Disassembler.swift:102 (`factBox?.facts ?? Facts()`), and about 170 `insn.facts.<field>` read sites. Hot: twelve whole-function filters in enrichCallArguments (Disassembler.swift:14720-14724, 14850-14853, 15050-15051), endsExecution (CFG.swift:74) read per instruction by FunctionCFG.init (FunctionCFG.swift:83), unexplainedStoreLine (:912), FunctionFacts.init (ValueTracking.swift:1616). Profile: Facts value witnesses or facts.getter on stack are 4.95% (serial), 4.58% (parallel), 4.57% (xrefs), 5.72% (json), 5.92% (listing) of busy samples; only 0.2-0.5% of that is under Instruction.init and stays.

Mechanism: The getter returns a 472-byte struct with 27 retained fields by value; it is too large to inline and merges two values with `??`, so the load is never narrowed to one field. The sample shows the getter calling outlined init-with-copy then outlined destroy of Facts, and the caller destroying the result: two copies and two destroys per Bool read, and an empty Facts() built for instructions with none. Large loadable structs go by address through outlined copy functions (swift/lib/IRGen/LoadableByAddress.cpp:120, lib/IRGen/Outlining.cpp:329); swift_bridgeObjectRetain/Release are real calls even for nil (stdlib/public/runtime/SwiftObject.mm:714). Reading `box.facts.flag` off a final class's stored let projects one field. Fix: a view struct holding only the FactBox, or pass-through accessors like the 20 already at Disassembler.swift:104-147. `_read` and a shared empty box were measured and lose.

Evidence: measured-microbenchmark. Expected gain: 3 to 4.5% of retired instructions on `disasm libSwiftSyntax --structured` (about 23-35G of 779G), similar on xrefs, more on the fixture listing. bench3: five filters cost 5,999 retired instructions per decoded instruction with the getter, 399 with a view or accessor, 100 by index; one Bool read 724 against 9. Cross-check: the twelve filters alone are 9.6G (1.2%) by benchmark and 1.8% of busy samples, ratio 1.5, scaling the 4.7% removable time share to about 3.1% of instructions.

Risk and how to A/B: Very low. Same value read, no ordering, hashing or unsafe construct; output byte-identical by construction. Only care: each accessor's default must equal Facts()'s default. A/B: SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm $SYN --structured against np1 (793.5G, repeats to 0.03%), cmp outputs, blast-radius with zero diffs.

## value-representation-factbox-passthrough: Stop building and comparing an empty Facts in every Instruction.init

Where: Disassembler.swift:521 (`facts: Facts = Facts()` default) and :534 (`facts == Facts() ? nil : FactBox(facts)`), run for every decoded instruction via Disassembler.instruction(decoded:) (:3969) on each of at least three decodes per function (:1357, :1411, :1559, :1464 on demand), and for rebuilds that pass `facts: insn.facts` unchanged (:5783). Profile: Instruction.init 0.25-0.28% deep plus 0.21-0.52% of Facts witnesses under it.

Mechanism: The default argument builds one 472-byte Facts, the emptiness test builds a second, the derived == walks 47 fields, and both are destroyed; an unchanged rebuild copies the struct out of its box, compares it and allocates a new box for the same content. Make the parameter `Facts? = nil` so nil skips the test, and let unchanged rebuilds hand the existing FactBox on.

Evidence: measured-microbenchmark. Expected gain: 0.3 to 0.7% of retired instructions on libSwiftSyntax --structured. bench3 'facts copy + == Facts()' is 1,674 per instruction, 724 of it the getter, so about 950 per init; 950 x 3 decodes x 665,462 = 1.9G is the floor, rebuilds add to it.

Risk and how to A/B: Low. The same value ends up boxed or the same object is shared; nothing reads box identity and FactBox is immutable. A/B as for facts-view, expecting 2-5G fewer on the serial SYN run with identical output.

## value-representation-instruction-slim: Shrink Instruction from 176 to 80 bytes: cold fields behind one optional reference

Where: struct Instruction, Disassembler.swift:50-93: nine retained fields (text, annotation, callArguments, callSelf, sourceType, detail.operands, calleeDisplayName, callee, factBox). Copies from for-in loops and closures over function.instructions, Array(function.instructions[block.range]) (FunctionCFG.swift:185), `decoded +=` (Disassembler.swift:4024), straightLinePath (AsyncFuncletIndex.swift:667) and rebuilds. Profile: Instruction value witnesses (excluding Facts) are 4.36% serial, 3.88% parallel, 4.47% xrefs, 3.92% json, 4.97% listing of busy samples.

Mechanism: IndexingIterator.next() returns the element by value (swift/stdlib/public/core/Collection.swift:125-129), so loops own a copy of each 176-byte element with nine retains and releases. OptimizationTips.rst:220-226 and :418 describe the large-value trade-off and the copy-on-write box. Instruction is all `let`, so no uniqueness check is needed: keep address, text, controlFlow, branchTarget, resultConsumed, detail inline and put annotation, callArguments, callSelf, sourceType, calleeDisplayName, callee and the fact box in a final class that is nil for a plain instruction. A copy then retains three fields, and only instructions that already carry notes allocate.

Evidence: measured-microbenchmark. Expected gain: 1.5 to 2.5% of retired instructions on libSwiftSyntax --structured, plus 96 bytes less per retained instruction on the array paths (about 10% of the ~1 KB per instruction, near 670 MB on a 7M-instruction image). bench2: plain-field loops 243 retired instructions per visit against 99 (33 by index), block slices 583 against 352, call rebuild 1,016 against 631; reading callee of calls 11.9 against 14.9.

Risk and how to A/B: Medium. A refactor of a public struct: stored public lets become computed properties of the same name and type (source compatible for readers), the init keeps its signature, the class must be final with let members to stay Sendable, and calls pay one extra load for annotation and callee. Lands alone after facts-view. A/B: serial SYN instruction count and `disasm $FIX --json` footprint (199 MB today); revert and record a DEAD END if the count falls by under 1%.

## value-representation-trap-flag: Answer isTrap from the decoded instruction id instead of re-parsing text

Where: Instruction.isTrap, CFG.swift:64 (text.prefix then three String ==), asked up to three times per instruction by FunctionCFG.init (FunctionCFG.swift:83) and by both pseudocode renderers. Profile: 0.86% serial, 1.01% parallel, 0.76% xrefs, 0.94% json, 0.47% listing of busy samples.

Mechanism: detail?.id is already on every Capstone-decoded instruction and CapstoneEngine.traps (Capstone.swift:131) already names UDF, BRK and HLT by id; an integer compare replaces a Substring build and three normalizing string compares. Instructions with detail == nil keep the text test.

Evidence: profile-attributed. Expected gain: 0.4 to 0.7% of retired instructions on libSwiftSyntax --structured (0.5-1.0% of busy time divided by the 1.5 time-to-instruction ratio). In bench3 the CFG leader loop still costs 2,614 per instruction after the facts fix, nearly all of it isTrap.

Risk and how to A/B: Low to medium, with a soundness check: the text test accepts brk, udf and the spelling `trap` and not hlt, so the id test must be proven equal on every fixture (zero blast-radius diffs) before it replaces the text. Overlaps the strings topic; take whichever report lands it.

## value-representation-abstractvalue-inline-payloads: Mark only the recursive AbstractValue cases indirect (not recommended now)

Where: ValueTracking.swift:178 `public indirect enum AbstractValue`; states in ValueTracer.State (:1300), transfer (:2602), meet (:3391). Profile: AbstractValue witnesses and == are 1.25% serial, 1.19% parallel, 1.22% xrefs, 0.72% json, 0.55% listing of busy samples; box allocation under the tracer is under 0.15%.

Mechanism: `indirect` on the enum boxes every payload case (swift/lib/IRGen/GenEnum.cpp:91-93, lib/SIL/IR/TypeLowering.cpp:5580), so `.immediate(5)` allocates and every copy retains. With indirect on select, binary, unary, loadedFrom only, common values are plain bits; the enum grows from 8 to 17 bytes (stride 24).

Evidence: measured-microbenchmark. Expected gain: At most 0.3 to 0.6% of retired instructions. bench2 trace block: 1,870 per instruction with the indirect enum, 1,708 inline, 1,638 with bare UInt64; values are 12% of the block and hashing 88%, so inline payloads save 8.7% of the state-handling part of a tracer that is 10.7% inclusive.

Risk and how to A/B: Memory: a (Location, AbstractValue) entry grows from 24 to 40 bytes and every frame and register slot with it, against the bound set by 4d39b016. A measured small gain that costs memory; leave unless the tracer's dictionaries are replaced first, then re-measure. Hash-consing, arenas and precomputed hashes were also checked and have nothing to win (== is 0.09% of samples, values are never hashed).

## build-flags-pgo-lto-capstone-o3-lto: Build Capstone -O3 -flto instead of the -Os Swift Build gives C targets

Where: Ccapstone target, reached from CapstoneEngine.disassemble (Sources/SwiftDecompilerCore/Capstone.swift:82-98, append at :128-158). Capstone C leaves are 3.2% (serial structured), 4.4% (xrefs), 1.3% (fixture JSON) of busy samples; matchAliasPatterns alone 1.2-1.6%. Today's flags read from .build-release: GCC_OPTIMIZATION_LEVEL=s in manifest.pif and '-Os -g' in capstone.build/Release/Ccapstone-t.build/Objects-normal/arm64/*-common-args.resp. Build command lives at Tools/integration-gate.sh:132.

Mechanism: -Os holds clang's inliner to the size threshold; Capstone's AArch64 path is many small cross-file helpers (MCInst_*, SStream_*, AArch64 mapping), so -O3 plus cross-TU inlining under -flto removes call overhead. Clang/LLVM, not the Swift optimizer. Wire either as `swift build -c release --scratch-path .build-release -Xcc -O3 -Xcc -flto` (verify with -v that -O3 lands after Swift Build's -Os) or as cSettings unsafeFlags in a revision-pinned capstone fork (whether SwiftPM 6.4 accepts that needs checking).

Evidence: measured-microbenchmark. Expected gain: Measured on a C copy of the Capstone.swift:82 loop over libSwiftSyntax __text (capstone/driver.c, one pass, two runs): -Os 6.79G / 6.78G instructions; -O3 6.38G (-6.0%); -O3 -flto 5.85G (-13.8%); -O3 with PGO 6.14G (-9.6%); identical checksum in all. Share times 13.8% gives about 0.4% of total instructions on disasm SYN --structured, 0.6% on xrefs SYN --unreferenced, 0.2% on fixture JSON. Assumes Capstone's instruction share is near its time share.

Risk and how to A/B: Low. Same C source and same decode results. Build time small (whole Capstone target compiled in 3.5 s standalone); LTO link cost inside a swiftdc link not measured. -Xcc applies to every C target and the clang importer, and the command-line route is not reproducible for a plain `swift build -c release`. A/B: two scratch paths from one commit, SWIFTDC_SERIAL=1 disasm SYN --structured and xrefs SYN --unreferenced, alternate three rounds, cmp outputs; expect about -4G of 690G on xrefs, so use serial runs (0.03% repeat).

## build-flags-pgo-lto-direct-retain-release: Link the retain/release fast path into the binary (-Xfrontend -enable-direct-retain-release); blocked by a broken library in Xcode 27.1

Where: Every strong retain/release emitted in np1's Swift code. Retain/release family called from np1 code is 14.8% (serial structured), 14.8% (xrefs), 16.9% (fixture JSON) of busy samples, 2.9-3.7 points of it in the dyld stub (rrparent.out). Heaviest sources: Instruction and Instruction.Facts copies (Disassembler.swift:49, :102, :151), TextSection.instructions(span:) (Disassembler.swift:4016), AbstractValue copies.

Mechanism: IRGen calls swift_retainDirect/releaseDirect/bridgeObjectRetainDirect/bridgeObjectReleaseDirect (swift/lib/IRGen/GenHeap.cpp:1100-1103, 1366-1368, 1484-1486, 1498-1500) and autolinks static libswiftSwiftDirectRuntime (lib/IRGen/IRGenModule.cpp:1905-1908); flag at include/swift/Option/FrontendOptions.td:1641-1646; enabled for arm64 macOS (lib/IRGen/SwiftTargetInfo.cpp:74-83); off by default upstream (CMakeLists.txt:813-815). The functions (stdlib/public/SwiftDirectRuntime/RetainRelease.s) are preserve_most, do the CAS inline and fall back via a weak slow-path mask (RetainRelease.s:31-52, stdlib/public/runtime/HeapObject.cpp:64-90). Disassembly shows a retain today is a 3-instruction stub plus 17 in swift_retain versus 16 direct with no stub; bridge-object calls save 6-7. Build: `-Xswiftc -Xfrontend -Xswiftc -enable-direct-retain-release` plus a correctly assembled RetainRelease object on the link line.

Evidence: measured-microbenchmark. Expected gain: Measured on swiftbench/rr.swift (Instruction with boxed Facts walked per element, the shape at Disassembler.swift:102): 11.235G -> 9.256G instructions (-17.6%); isTrap shape (CFG.swift:64) -1.9%; String-keyed state dictionary (CalleeRegisterSummary.swift:2366) -1.2%. Estimated 1.5-3.5% of total instructions on disasm SYN --structured and xrefs (12-28G of 793G), from 4-7 instructions saved per call and np1-originated refcounting at 8-15% of instructions; the time-to-instruction conversion is the weak step.

Risk and how to A/B: High for shipping, low for measuring. The shipped /Applications/Xcode.app/.../usr/lib/swift/macosx/libswiftSwiftDirectRuntime.a is the no-ObjC-interop variant (bridgeObjectReleaseDirect is one instruction before releaseDirect; bridgeObjectRetainDirect aliases retainDirect), so a plain build with the flag crashes with EXC_BAD_ACCESS in swift_releaseDirect on the first small string (reproduced, swiftbench/lldb_direct.txt). The benchmark ran against the same source assembled with -DSWIFT_OBJC_INTEROP=1. Shipping would mean vendoring runtime assembly or waiting for a fixed toolchain; it is an -Xfrontend flag upstream leaves off. No effect on output, determinism, memory or build time. A/B: build with the flag and `-Xlinker <abs>/RetainRelease_objc.o`, check `nm | grep swift_retainDirect`, run the fixture listing as a crash check, then serial SYN runs against a same-day baseline. Recommendation: measure, report the library to Apple, do not ship until the toolchain archive is fixed.

## build-flags-pgo-lto-swift-pgo: Profile-guided optimization for Swift and C (-profile-generate / -profile-use, llvm-profdata)

Where: np1's own text only: 24.4% (serial structured), 28.3% (xrefs), 26.8% (fixture JSON) of busy leaf samples (leafimage.out). The 51-56% in libswiftCore.dylib is out of reach.

Mechanism: -profile-generate / -profile-use= (swift/include/swift/Option/Options.td:1686-1696) and IR-level -ir-profile-generate / -ir-profile-use= / -cs-profile-generate (Options.td:1708-1727) applied in lib/IRGen/IRGen.cpp:259-330; counts drive LLVM block placement and branch weights and the SIL inliner's cold-block decisions (lib/SILOptimizer/Analysis/ColdBlockInfo.cpp, PerformanceInliner.cpp:1150). Wiring: build with `-Xswiftc -profile-generate -Xcc -fprofile-instr-generate`, run the three workloads with LLVM_PROFILE_FILE=<dir>/%p.profraw, `xcrun llvm-profdata merge`, rebuild with `-Xswiftc -profile-use=<abs> -Xcc -fprofile-instr-use=<abs>` (link step for the profile runtime unverified).

Evidence: inferred. Expected gain: 1-3% of total instructions, unmeasured for Swift (no swiftdc build allowed). Measured for the C half only: PGO alone took 9.6% off the Capstone decode loop, less than LTO's 13.8%. PGO mostly reorders code, which helps cycles more than it removes instructions; np1's hot text is largely straight-line specialized hashing and value-witness copies.

Risk and how to A/B: Medium, mostly process. The binary depends on a profile file: commit and refresh it (a stale profile silently loses the gain and shifts instruction counts on unrelated commits, muddying the 3% cost budget) or accept that two builds of one commit differ. Two release builds plus a 3-4 minute training run per refresh. A/B as for Capstone, including a workload not in the training set. Recommendation: not now.

## build-flags-pgo-lto-cross-module-opt: Aggressive cross-module optimization for the dependencies (-cross-module-optimization)

Where: Calls from SwiftDecompilerCore into MachOKit, swift-demangling, swift-collections and MachOSwiftSection that are not @inlinable. Profile categories: generic unspecialized / witness / dynamic cast 1.0-1.4%, existential and metadata runtime 1.4-2.1%, MachOKit 0.4-1.0% of busy.

Mechanism: Sets CrossModuleOptimizationMode::Aggressive (swift/lib/Frontend/CompilerInvocation.cpp:3391-3392) so dependency modules serialize function bodies and the client can inline and specialize them; frontend default is Off (include/swift/AST/SILOptions.h:130), conservative mode is -enable-default-cmo (Options.td:1251). Flag: `-Xswiftc -cross-module-optimization` on the build command. Whether the driver already passes -enable-default-cmo was not visible in the task store; `swift build -v` shows it.

Evidence: inferred. Expected gain: Under 1% of total instructions, bounded by the 2-3% those categories hold together. Unmeasured.

Risk and how to A/B: Low to medium: larger modules, longer build, dependency generics specialized into np1. No output change expected. A/B as for Capstone.

## build-flags-pgo-lto-swift-lto: LLVM LTO for the Swift code (-lto=llvm-full) or a single LLVM module

Where: np1's Swift text across files and modules; value witnesses and outlined copies are 2.9-3.6% of busy. Today's compile is `-O -whole-module-optimization -num-threads 12` (task-store.msgpack), which gives one LLVM module per source file.

Mechanism: -lto=llvm-thin|llvm-full (swift/include/swift/Option/Options.td:895-897) defers LLVM optimization to link time so LLVM's inliner and function merging see all files; per-file LLVM modules under WMO are at lib/IRGen/IRGen.cpp:1997. SIL already inlines across files, and Swift runs LLVM's inliner at the size threshold (IRGen.cpp:396-404), so little is left. Flags: `-Xswiftc -lto=llvm-full -Xcc -flto`.

Evidence: code-read. Expected gain: Under 1% of total instructions, unmeasured. The Swift-to-C boundary at Capstone.swift:90 is one call per about 10,000 Capstone instructions, so inlining across it is worth nothing.

Risk and how to A/B: Medium: full LTO of an 18.5 MB text section on a 16 GB host that has crashed under memory pressure, link time in minutes, a different debug-info path for `sample`. Recommendation: skip.

## build-flags-pgo-lto-ounchecked: -Ounchecked: measured no, and unacceptable for soundness

Where: All Swift targets. Bounded by np1's own text (24-28% of busy).

Mechanism: Removes preconditions and overflow checks (swift/include/swift/AST/SILOptions.h:217; lib/Frontend/CompilerInvocation.cpp:3198) and drops dynamic exclusivity by default (CompilerInvocation.cpp:460-463).

Evidence: measured-microbenchmark. Expected gain: None. swiftbench/rr.swift built `-Ounchecked -enforce-exclusivity=unchecked` against `-O`: struct-copy phase 11.254G / 11.231G vs 11.236G / 11.235G (no change), isTrap phase -0.01%, dictionary phase -0.5%.

Risk and how to A/B: A bounds or overflow trap on a malformed binary becomes a read of adjacent memory and a render built from it, which breaks decline-rather-than-guess. Do not adopt.

## build-flags-pgo-lto-exclusivity: -enforce-exclusivity=unchecked: ceiling 0.5-0.8%, not proposed

Where: Dynamic exclusivity checks on class properties and globals; swift_beginAccess is 0.5-0.8% of busy in every workload.

Mechanism: Flag at swift/include/swift/Option/Options.td:1845 removes swift_beginAccess/endAccess calls.

Evidence: profile-attributed. Expected gain: At most 0.5-0.8% of time; the combined unchecked benchmark build showed no change on the struct-copy and string shapes.

Risk and how to A/B: Removes a runtime check that catches real aliasing bugs in code that now runs analysis across threads. Not worth it.

## build-flags-pgo-lto-malloc: Allocator settings (nano zone, xzone): measured no

Where: Allocation is 6.0-7.5% of busy; leaves are xzone malloc with its thread cache (_xzm_malloc_tc, _xzm_free_tc, _xzm_xzone_malloc_tiny).

Mechanism: Environment switches for libsystem_malloc tried on the frozen np1 with the fixture listing (disasm libManyAccessors800.dylib), output md5 identical in all runs.

Evidence: measured-microbenchmark. Expected gain: None. Default 62.71G / 62.50G instructions; MallocNanoZone=0 63.73G / 63.70G (+1.8%, worse); MallocSecureAllocator=0 62.58G / 62.75G (inside the default's spread).

Risk and how to A/B: A third-party allocator was not tried: new dependency under the Swift runtime on a memory-constrained host. Cutting allocation is source work, not a setting.

## build-flags-pgo-lto-static-stdlib-and-misc: Static stdlib, reflection metadata, frame pointers, dead strip, start-up: unavailable or irrelevant

Where: libswiftCore.dylib holds 51-56% of busy leaf samples; np1 links it dynamically (otool -L). Non-refcount dyld stubs are 1.8-2.0% of busy.

Mechanism: -static-stdlib is rejected on Apple platforms (swift/lib/Driver/DarwinToolChains.cpp:1008-1010), so the stdlib cannot be brought under LTO or PGO and the stub per call stays. -disable-reflection-metadata (FrontendOptions.td:749) only drops 630 KB of metadata sections and can change printed enum/struct names. arm64 macOS keeps frame records by ABI. -dead_strip is already on (9 link tasks; --enable-dead-strip is the default). Swift -O already runs LLVM at O2 with the size inline threshold and no driver flag raises it (IRGen.cpp:396-404).

Evidence: code-read. Expected gain: None. Start-up is 112M instructions (np1 --version), 0.014% of a libSwiftSyntax run.

Risk and how to A/B: -disable-reflection-metadata risks byte-identical output; the others have nothing to adopt.

## concurrency-scaling-1: Run the streaming driver on one large-stack thread, so demangle prints, serial analysis and the structurer stop starting or hopping threads

Where: Disassembler.swift:1237-1580 (disassembleStreaming), :2660-2671 (analyzeFunction -> Parallel.onLargeStack, Parallel.swift:60-82), Structurer.swift:128 and :465-477 (ControlFlowStructure.onLargeStack, no in-place check), driver demangle callers Disassembler.swift:22455, :1285, ClassTypeIndex.swift:12. Profile: thread-hop leaves 2.9% (a'), 4.2% (a), 3.6% (b) of busy; driver blocked in StackSafeExecutor.runAndWait for 22% of its samples in (a).

Mechanism: The driver runs on a 512 KB dispatch worker. swift-demangling prints inline only with 2 MB of stack left (StackSafeExecutor.swift:164-172, :51), so every driver print hops to its pool with a semaphore per call (:641-651); the serial loop starts a 64 MB thread per function and every multi-block render a 256 MB thread. Wrapping the synchronous body in one Parallel.onLargeStack and giving the structurer a remaining-stack in-place path removes bsdthread_create, stack map/unmap and two context switches per hop. No compiler mechanism: it is kernel work removed. mb1 measured 485,000 instructions per 64 MB thread, 217,000 per 256 MB thread, 27,000 per pooled hop, against in place.

Evidence: measured-microbenchmark. Expected gain: (a') serial structured: about 3.2-3.7% (18.9G for 39,033 analysis threads, which also explains the unexplained 17.1G serial-parallel gap, plus 2.2G for at least 10,352 structurer threads, plus 0.5-1.0% demangle hops). (a) parallel structured: 0.8-1.3% (6-10G). (b) xrefs: 0.5-1.0%. Also wall time: the driver stops blocking on hops.

Risk and how to A/B: Low to medium. Same code in the same order, so output stays byte-identical. Stack headroom for the structurer's depth guard (keep 256 MB and test remaining stack), a persistent thread keeps its touched stack pages (footprint up by the deepest stack reached), and tests that count Parallel.largeStackThreadsStarted need updating. A/B: SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm $SYN --structured, three alternating rounds against np1, expect 793.6G to fall by 25G or more, cmp outputs; then five rounds of the parallel run and xrefs.

## concurrency-scaling-2: Hash a name once in the sharded lock-guarded caches (SplitSignatureCache, PrintedNameBridge)

Where: SwiftIdioms.swift:588-608 SplitSignatureCache.value(for:parse:) (2.7% deep a', 2.05% a, 1.94% b); EntitySignature.swift:702-732 PrintedNameBridge.shard and signature(printing:) (1.88% a', 1.40% a, 1.16% b). Also 647 and 276 lock-blocked samples in (a) at these two sites.

Mechanism: The shard pick hashes the whole name with a Hasher, then the shard dictionary hashes it again under the lock: Dictionary lookup always calls key._rawHashValue(seed:) (swift/stdlib/public/core/DictionaryStorage.swift:238-239) and String.hash(into:) feeds every byte, normalizing when not NFC-flagged (StringHashable.swift:21-28). A key struct that carries the hash and combines only that Int makes the dictionary's pass constant-size and moves string hashing out of the critical section. Equality still compares text.

Evidence: measured-microbenchmark. Expected gain: mb2: 3,250 to 2,130 instructions per lookup (34%) on 233-byte names. Scaled to the two functions' deep share: 0.7-1.5% of (a') (6-12G), about 1.2% of (a), 1.0% of (b).

Risk and how to A/B: Low. The hash only picks a shard and a bucket and nothing iterates these dictionaries into output. Overlaps any interning or byte-key proposal from the collections-hashing review for the same caches: apply one, not both. A/B: SWIFTDC_SERIAL=1 /usr/bin/time -l swiftdc disasm $SYN --structured against np1, cmp output.

## concurrency-scaling-3: Persistent large-stack worker threads for pass 2 instead of a new 64 MB thread per chunk of 8

Where: Disassembler.swift:1545-1556, parallelChunk/parallelBatch at :1618-1620, Parallel.mapChunks Parallel.swift:27-40, withOwnEngine :4010. 4,880 threads a run on libSwiftSyntax.

Mechanism: Start activeProcessorCount large-stack threads once; each pulls the next chunk index from an Atomic<Int>, keeps its Capstone engine and malloc thread cache, and writes into its own slot; results still reach transform in input order. mb1: 485,000 instructions per thread created against none for a shared counter.

Evidence: measured-microbenchmark. Expected gain: 4,880 x 485,000 = 2.4G: 0.31% of (a), 0.35% of (b). Inside the parallel path's 0.6-0.7% run-to-run spread. Its main value is enabling candidates 4 and 5 and making chunk size free.

Risk and how to A/B: Medium. New thread lifecycle code where an ordering bug would reach output (DeterminismTests and the SWIFTDC_SERIAL oracle cover it); twelve 64 MB stacks keep their touched pages through pass 2. A/B: five alternating rounds of disasm $SYN --structured and xrefs $SYN --unreferenced, cmp against the serial output.

## concurrency-scaling-6: Shorten the lock hold in the single-lock String-keyed caches (wall time only)

Where: DemangleCache.value Disassembler.swift:40-45 (520 blocked samples in a), CallFactsCache.facts ValueTracking.swift:1580-1592 (167+), callResultBank cache behind ValueTracking.swift:3059 (390), Disassembler.swift:9410. About 4,100 of the workers' samples in (a) are blocked on cache locks against 35,000 busy: up to 10% of worker time on a loaded host.

Mechanism: Mutex.withLock is os_unfair_lock (swift/stdlib/public/Synchronization/Mutex/DarwinImpl.swift:32-33) and cheap when free (0.10% of busy); the cost is hashing and comparing a long name inside the lock. Hash before the lock with the candidate 2 key and shard as SplitSignatureCache does.

Evidence: profile-attributed. Expected gain: Zero instructions. Wall time: part of the roughly 10% of worker time spent blocked on locks in the parallel runs. Not measured as a speed-up.

Risk and how to A/B: Low. No ordering reaches output. A/B on a quiet host by user+sys against real, and by rerunning blocked.py on a new sample.

## concurrency-scaling-4: Compute pass 1's per-function register summaries across the cores (wall time only)

Where: Disassembler.swift:1355-1382: CalleeRegisterSummary.of at :1378 is 27.7% of the driver's busy samples in (a), about 11.6% of all busy; decode :1357 5.2%, FunctionCFG :1369 1.7%.

Mechanism: In the first loop CalleeRegisterSummary.of takes no calleeEffects: it depends only on the function's instructions and read-only closures (isStackProbe is Mutex-cached, :1593), and the loop's other outputs merge in index order. The fixpoint passes after it stay serial. Amdahl: serial share 42% to about 27%.

Evidence: code-read. Expected gain: Zero instructions (slightly more). Wall time about 1.35x on 8 performance cores on a quiet host (0.49 to 0.36 of single-core time). The tool uses 1.87 cores today (131.7 CPU s over 70.3 s).

Risk and how to A/B: Medium. Every closure passed in must be proven read-only or locked; pass 1 is already where footprint peaks, so bound the batch. Near the dead end at PRODUCTION-READINESS.md:19966 (parallel prefetch, +65 MB). A/B needs a quiet host: user+sys against real, with instructions within 1% and footprint in budget.

## concurrency-scaling-5: Render off the driver thread: pipeline batches or run a Sendable transform in the worker (wall time only)

Where: Disassembler.swift:1552: the caller's render closure (renderStructured) is 16.7% of the driver's busy samples in (a), about 7% of all. Workers idle while the driver renders each batch of 256.

Mechanism: renderStructured is a pure function of the DisassembledFunction, so it can run where the function was analysed, or batch k+1 can start before batch k is rendered. Also frees each function on the thread that allocated it.

Evidence: profile-attributed. Expected gain: Zero instructions. Wall time: serial share down about 7 more points. Not measured.

Risk and how to A/B: Medium. Adds or changes a public entry point (disassembleStreaming is public); xrefs' transform mutates caller state and must stay serial; pipelining holds two batches in memory. A/B as candidate 4.

## concurrency-scaling-0-checked: Checked and already fine: probe fast path, task-locals, Mutex/NSLock cost, concurrentPerform, part collection, Capstone engine per chunk

Where: Probe.swift:35-105; Parallel.swift:32-38 and :56; locks/tasks/task-locals category 0.1-0.3% of busy in every workload; cs_open 2 samples.

Mechanism: Probe calls start with one relaxed atomic load and never read a task-local when no recorder is installed (a read is a runtime call, swift/stdlib/public/Concurrency/TaskLocal.swift:186, TaskLocal.cpp:110; 4 samples in the profile). concurrentPerform creates no task objects, while a TaskGroup child is a heap task (Task.cpp:767) on a small-stack cooperative thread that would still need the large-stack hop. -[NSLock lock] is 0.02%.

Evidence: profile-attributed. Expected gain: None. A measured no: these parts of the topic do not matter for this tool. Also recorded: mb1 shows a 64 MB thread costs twice a 128 MB one, mechanism unknown, so no change to analysisStackSize is proposed.

Risk and how to A/B: None; no change proposed.

## decode-io-1: Build a decoded Instruction without constructing, comparing and destroying Facts

Where: Instruction.init, Sources/SwiftDecompilerCore/Disassembler.swift:508-541 (parameter `facts: Facts = Facts()`, body `facts == Facts()`), called for every decoded instruction from Disassembler.instruction(decoded:) at :3970 via TextSection.instructions(span:) :4016. Profile a': under TextSection.instructions, `outlined destroy of Instruction.Facts` 751 samples + `outlined init with copy of Instruction.Facts` 393 + `Facts.__derived_struct_equals` 50 = 1,194 of 88,333 busy = 1.35%. The same frames appear on the array path in parseObjdump and attachCapstoneControlFlow.

Mechanism: Each decoded instruction builds two ~45-field Facts values (the default argument and the `Facts()` it is compared with), runs the synthesized field-by-field == (swift/lib/Sema/DerivedConformance/DerivedConformanceEquatableHashable.cpp:267 deriveBodyEquatable_struct_eq), and copies/destroys them through outlined value functions that walk every String/Array/enum field (swift/lib/IRGen/Outlining.cpp:329 callOutlinedCopy, :549 callOutlinedDestroy); see swift/docs/OptimizationTips.rst:377 'The cost of large Swift values'. A decode-time initializer (or `facts: Facts? = nil`) that sets factBox = nil directly stores the same value.

Evidence: measured-microbenchmark. Expected gain: About 1.25% of a' (SWIFTDC_SERIAL=1 disasm SYN --structured, 793.5G) and a, about 1.6% of b (xrefs SYN --unreferenced). Benchmark (bench/main.swift, real Capstone.swift/MachineDetail.swift + release Ccapstone.o, SYN __text in 17-instruction spans): base 12.937G instructions per whole-image pass, nofacts 10.517G, so 2.42G per pass; the image is decoded 4.1 times in a' and 4.6 in b (profile: TextSection.instructions 6.69% = 53G; pass 1 alone 1.51% = 11.95G against the benchmark's 12.94G, agreeing to 8%). 2.42G x 4.1 = 9.9G. The profile's own attribution is 1.35%.

Risk and how to A/B: Very low. No output path changes: verify mode found the shipping path's fact box nil for all 663,809 instructions and 0 field differences. Instruction.init is public; `Facts? = nil` stays source compatible for callers passing a Facts. A/B: the initializer change; `/usr/bin/time -l swiftdc disasm SYN --structured` with SWIFTDC_SERIAL=1, expect about -10G; cmp output; blast radius must show no diff.

## decode-io-2: Stop decoding 128 instructions to inspect the first one in isSharedCopyHelper

Where: MetadataSymbolizer.isSharedCopyHelper, Sources/SwiftDecompilerCore/MetadataSymbolizer.swift:293-311, called per value witness from valueWitnessClaims :272. Profile: 891 samples in a' (1.01%), 1,196 in b (1.78%); 90% is CapstoneEngine.disassemble at :303. It is 17% of all Capstone time in a' and 22% in b.

Mechanism: The function appends 128 words to a Data one at a time, decodes all 128 into an array (engine.disassemble is eager), then returns false at the first instruction that is not a load from x1 or store to x0, which for an ordinary witness is the first. It also builds two Set<String> literals per call. A visiting form of CapstoneEngine.disassemble that runs the same loop (same resynchronisation and fallenInto rule) and stops when the visitor returns false decodes only the prefix the predicate reads; words are read as needed.

Evidence: measured-microbenchmark. Expected gain: About 1.0% of a' and a (about 8G), 1.2-1.8% of b. Benchmark: 1,653,000 instructions per call as shipped (shared128: 64.713G for 39,145 windows) against 20,500 lazily (sharedlazy: 0.803G), 80x; profile share times 0.98. The benchmark reads words from mapped memory where the shipping code makes 128 MachOKit reads, so the real per-call saving is larger.

Risk and how to A/B: Very low. Predicate and decode order unchanged; sharedverify compared both forms on 39,145 windows, 0 differing (1,167 true). A/B: the change; `swiftdc xrefs SYN --unreferenced` and `disasm SYN --structured`, expect about -8G each; the stripped-name oracle tests for witness naming must stay green.

## decode-io-3: Read a C string (and section bytes) without the unspecialized generic readElements

Where: MachOFile.fileBackedCString(at:ranges:maxLength:), Sources/SwiftDecompilerCore/FileBackedRanges.swift:71-93, reached from ReferenceResolver.name(at:) Disassembler.swift:7625. Profile: 689 samples in a' (0.78%), 548 in b (0.82%), 95% inside MachOFile.readElements<A>. The same generic costs the array path 129 samples (1.7% of c) in sectionBytes, Disassembler.swift:4082, copying code sections a byte at a time.

Mechanism: readElements<Element> is a public, non-@inlinable generic in the MachOKitExtensions fork (Sources/Reading/MachOReading/Readable/MachOFile+Readable.swift:66), so swiftdc calls its unspecialized body: sampled frames are `Collection.map<A, B>` and `UnsafeRawPointer.loadUnaligned<A>` with no 'specialized' prefix. swift/docs/OptimizationTips.rst:366-373: the optimizer can only specialize when the generic's definition is visible in the current module. Unspecialized, `(0..<n).map` steps through witness tables (swift/stdlib/public/core/Collection.swift:1192) and each byte goes through generic loadUnaligned (swift/stdlib/public/core/UnsafeRawPointer.swift:523: runtime _isPOD test plus a temporary allocation): about 2,000 instructions per byte, 64 bytes minimum per string. Cheaper: one bounded memchr over machO.fileBytes (public, MachOKit+FileBytes.swift:25) for a standalone image, or fix the fork with a concrete readBytes (one memcpy) or @_specialize(where Element == UInt8) (swift/docs/ReferenceGuides/UnderscoredAttributes.md:1213).

Evidence: measured-microbenchmark. Expected gain: About 0.75% of a' and a, 0.8% of b; 1.5% of c if fixed in the fork (sectionBytes). Benchmark 2 (bench2/main.swift, SYN's 7,176 __cstring strings, readElements replica held unspecialized with @_semantics("optimize.sil.specialize.generic.never"), the state swift/lib/SILOptimizer/Utils/Generics.cpp:444 and a module boundary both produce): 130,900 instructions per string as shipped (948.0M) against 3,000 direct (30.4M), 43x.

Risk and how to A/B: Low. The bound must remain 'never past the file bytes the segment holds': the replacement takes the same (offset, available) pair and reads at most min(available, maxLength); dyld-cache images keep the current path. cstring-verify: 14,352 reads, 0 differing. A fork fix means a pin bump (docs/FORKS.md). A/B: the change; a' and b, expect about -6G each; cmp; malformed-input and fuzz tests for string reads.

## decode-io-4: Do not derive a callee from Capstone's own text

Where: Disassembler.instruction(decoded:), Sources/SwiftDecompilerCore/Disassembler.swift:3970, passes the default `callee: .derived`, so every call and branch runs DisassembledFunction.parsedCalleeName(text:annotation:), Pseudo.swift:886. Profile: 342 samples under TextSection.instructions in a' (0.39%).

Mechanism: With a nil annotation parsedCalleeName can only return a name when the text contains `symbol stub for: ` or the first operand starts with `_`; both are llvm-objdump spellings. Capstone prints a branch operand as `0x...` or a register, so the function does a substring search, a Character-by-Character split and a String allocation to return nil every time. Pass `callee: .kept(nil)` at :3970 only; the objdump merge (:5465) keeps .derived.

Evidence: measured-microbenchmark. Expected gain: About 0.5% of a' and a (0.99G per pass x 4.1 = 4.1G), 0.65% of b. Benchmark: base 12.937G, kept 11.949G.

Risk and how to A/B: Low, with one thing to prove: no Capstone operand string starts with `_`. verify mode counted 0 non-nil callees in all 663,809 shipping-path instructions of SYN. Close it with a debug assertion or a fixture sweep. A/B: the one-line change; a', expect about -4G; blast radius must show no diff.

## decode-io-5: Answer literalBits and storedFileOffset from tables built once per image

Where: (1) ReferenceResolver.literalBits(at:bytes:), Sources/SwiftDecompilerCore/Disassembler.swift:7315-7360: 817 samples in a' (0.92%), 628 in b (0.94%); inside it Section64.segmentName.getter 278, Section64.sectionName.getter 224, MachOFile.sections64.getter 186; the profile's top allocation caller. (2) MachOFile.storedFileOffset(of:), Sources/SwiftDecompilerCore/MachOSegmentMap.swift:157-178: 515 samples in a' (0.58%), 402 in b (0.60%); 80% is stripPointerTags -> vmaddrMask / highHalfCanonicalMask (MachOKitExtensions MachORepresentableWithCache+.swift:87-99), which re-read the load commands to find the platform on every call; callers ReferenceResolver.loadedName :7152, boxedBoolean :7194, bindsACSymbolAddress :7173.

Mechanism: sections64/segments are lazy sequences over the load commands and the name getters build a Swift String from a 16-byte C tuple, so each call allocates and hashes strings (and literalBits a four-element Set<String>) for image-constant facts. Build once in the resolver: the __TEXT literal sections as (addr, size, nreloc, zero-fill) rows, segments as (vmaddr, vmsize, filesize, fileoff, writable) rows, the __TEXT load address and the two pointer masks; then the same comparisons run over integers. Same defect class 38406160, 39eb91b3 and 50625b30 removed for fixups and ObjC bindings; FileBackedRanges already does it for its own question.

Evidence: profile-attributed. Expected gain: About 1.3% of a' and a (0.85% + 0.5%, taking 90% of each function's samples; about 7G and 4G), 1.4% of b. Not benchmarked: it needs MachOKit.

Risk and how to A/B: Low to medium. The predicates carry several conditions (nreloc == 0, zero-fill types, segment protection, the dyld-cache branch) that the table must reproduce, and a dyld-cache image must keep its current path. Read-only after construction, so pass 2's threads can share it. A/B: each function as its own commit; a' and b; cmp; literal and chained-fixup fixtures in the blast radius.

## decode-io-6: Run the streaming driver on a large stack so demangling does not hop threads

Where: DisasmCommand.run() is async (Sources/swiftdc/Entrypoint.swift:458), so disassembleStreaming runs on a cooperative-pool thread with a 512 KB stack (the sample's driver thread is com.apple.root.default-qos.cooperative). Disassembler.demangle (Disassembler.swift:22508) calls demangleAsNode and node.print, and NominalTypeEvidence.collect (ClassTypeIndex.swift:12) prints; each goes through swift-demangling StackSafeExecutor.execute (StackSafeExecutor.swift:92), which runs in place only with 2 MB of stack left (:51, :165) and otherwise calls LargeStackThreadPool.runAndWait (:640). Profile a': runAndWait 701 busy samples on the submitting side (0.79%), 483 in pthread_cond_signal, plus 6,021 blocked samples; pool threads are 4.0% of busy in a', 5.9% in a, 7.0% in b (mostly the demangling itself, which stays).

Mechanism: Each hop creates and destroys a DispatchSemaphore, queues a closure under a condition lock, wakes a worker and parks the caller. Wrapping the synchronous body of the streaming run in Parallel.onLargeStack (Parallel.swift:60, 64 MB) makes the demangler's stack check pass, so every demangle runs in place. The serial loop's per-function onLargeStack (Disassembler.swift:1558) then finds itself already on a large stack and starts no thread, removing the 39,033 thread starts of the profile's surprise 1 in serial mode too.

Evidence: measured-microbenchmark. Expected gain: About 1% of a' in instructions, more in wall time (the first 10 s of (a) were 88% blocked). Benchmark 2: 34,000 instructions per hop, kernel included (hop-pool 6.80G for 200,000 calls; /usr/bin/time -l counts kernel instructions: 0.38 s user, 1.40 s sys), against 150 in place. The number of hops per run was not counted, so the share rests on the profile's 0.79% submit side plus the worker and kernel side; treat it as an estimate until the A/B.

Risk and how to A/B: Medium. It moves the whole driver to another thread: onLargeStack carries Probe.context already, but any other task-local the driver reads (withStableDependencies in tests) must be checked. Overlaps the thread-creation finding another reviewer may own. A/B: the wrap; a' and a; compare instructions, sys time and wall; DeterminismTests and the probe tests.

## decode-io-7: Build instruction text in one allocation and the span's array once

Where: CapstoneEngine.append, Sources/SwiftDecompilerCore/Capstone.swift:142-173; DecodedInstruction.text :28; TextSection.instructions(span:), Disassembler.swift:4016-4027. Profile a' under the decode closure: _ArrayBuffer._consumeAndCreateNew 198 samples, memmove 106, String.init(cString:) + _uncheckedFromUTF8 139; under TextSection.instructions: _StringGuts.append 126, swift_arrayInitWithCopy 79.

Mechanism: Each instruction makes two Strings from C buffers (swift/stdlib/public/core/CString.swift:47) and interpolates them into a third through DefaultStringInterpolation (swift/stdlib/public/core/StringInterpolation.swift:74); most operand strings exceed the 15-byte inline form (swift/stdlib/public/core/SmallString.swift:90), so up to three heap allocations where one holds the result. Each span also grows a [DecodedInstruction] by doubling from empty (swift/stdlib/public/core/ArrayShared.swift:184), maps it to a second array and appends that to a third. Cheaper: String(unsafeUninitializedCapacity:initializingUTF8With:) (swift/stdlib/public/core/String.swift:648) straight from the two C buffers, one array reserved at bytes/4, Instructions appended directly.

Evidence: measured-microbenchmark. Expected gain: About 0.65% of a' and a (1.25G per pass x 4.1 = 5.1G), 0.8% of b. Benchmark: both 9.522G, fast 8.274G (repeat 8.272G); fast is below the shipping disassemble alone (8.462G). With candidates 1, 4 and 7 together the wrapper cost over Capstone's floor (6.733G) falls from 6.2G to 1.54G per pass, -36.1% of the decode-and-convert step.

Risk and how to A/B: Low to medium. It restructures the decode loop, and DecodedInstruction has other consumers (decodeText, the objdump merge, isSharedCopyHelper), so either both forms exist or DecodedInstruction keeps its fields and gains a prebuilt text. Reserving once per span at its exact bound is not the DEAD END at PRODUCTION-READINESS.md:19980 (one reserve of the whole image's array, a memory regression). verify: 0 differences on 663,809 instructions. Land after 1 and 4. A/B: the change; a', expect about -5G; cmp; footprint should not rise.

## decode-io-8: A real binary search in Capstone's matchAliasPatterns

Where: Capstone 6, .build-release/checkouts/capstone/MCInstPrinter.c:134-154 (the pinned MxIris packaging, commit 014bd26c). Profile: matchAliasPatterns 1,124 samples in a' (1.27% of busy, 28% of cs_disasm_iter), the top Capstone leaf.

Mechanism: The comment says 'Binary search by opcode' but the code is `while (PatternOpcode < MIOpcode && validOpToPatter(&M->OpToPatterns[i])) PatternOpcode = M->OpToPatterns[++i].Opcode;` from i = 0: a linear scan of the 948-entry AArch64 OpToPatterns table (AArch64GenAsmWriter.inc:22396) for every instruction, with a three-field validity test per step. Common opcodes sort late (ORRXrs 4958, SUBSXrs 6942, first entry 1487). A lower_bound over the sorted table finds the same entry in about 10 steps.

Evidence: profile-attributed. Expected gain: About 1% of a' and a, 1.2% of b, if the scan is 90% of the function (about 2,900 of Capstone's 10,143 instructions per decode); about 0.9% once decode-io-2 removes its share of decodes. Not benchmarked: it needs a C compile, which this task did not allow.

Risk and how to A/B: Medium. It needs a fork of the capstone package (an eighth fork; MachOSwiftSection links the same package, so the pin moves for both) or an upstream fix. Output cannot change if the table is sorted by opcode (tablegen output; the upstream C++ is lower_bound); the fork should test that once. A/B: the fork pin; a' and b; cmp every fixture view via the blast radius.

## decode-io-9: Bound and share the async index's outlined-fragment decodes

Where: AsyncFuncletIndex.build, Sources/SwiftDecompilerCore/AsyncFuncletIndex.swift: terminalFragment(at:) :811-818, allocatorHelper(at:) about :851, headerHelper(at:) about :862, each with its own checked set and each calling OutlinedFragment(start:instructions: instructions(address)), a whole-function decode through Disassembler.swift:1464. Profile a': 249 + 298 + 98 = 645 samples of decode under them (0.73%).

Mechanism: OutlinedFragment.init (OutlinedFragment.swift:34) reads at most maximumBody (12, :29) straight-line instructions plus one terminator and fails at the first call or conditional branch, so everything past the 13th instruction is decoded for nothing, and one address can be decoded three times, once per helper kind. One memo of OutlinedFragment? by address shared by the three, filled from a decode of at most maximumBody + 1 instructions; a shorter span decodes to a prefix of the longer one.

Evidence: code-read. Expected gain: About 0.4-0.6% of a' and a, similar in b, from the profile's 0.73% under those three sites.

Risk and how to A/B: Low to medium. Near two DEAD ENDs (PRODUCTION-READINESS.md:19966 parallel prefetch of funclet bodies; :26203 a CFG view in place of the index's instruction arrays) but neither: it changes how much is decoded for a fragment test, not how bodies are stored or scheduled. The bound must come from OutlinedFragment.maximumBody, not a copy. A/B: the change; a' and b; async fixtures in the blast radius.

## decode-io-10: Array path: skip annotate on an objdump line with no mangled token

Where: Disassembler.parseObjdump, Sources/SwiftDecompilerCore/Disassembler.swift:22441-22466, calls annotate(text) (:22554) for every instruction line. Profile c (disasm FIX --json, 66.3G): annotate 142 of 7,605 busy samples (1.9%); parseObjdump as a whole 3.9%.

Mechanism: annotate splits the text with a closure testing `" ,\t".contains($0)` per Character, allocates a String per token and runs demangle's seven hasPrefix tests on each, looking for a token starting `$s`, `$S`, `$e` or `_T`; nearly every line has none. Return nil first when the text's UTF-8 bytes contain no `$` and no `_T`.

Evidence: profile-attributed. Expected gain: About 1.5% of c (about 1G of 66G). Nothing on a or b, which do not parse objdump text.

Risk and how to A/B: Very low. A/B: the change; `swiftdc disasm FIX --json` and the plain listing; cmp.

## decode-io-checked: Checked and already optimal, already done, or not worth it (a measured no)

Where: Capstone.swift:40,:93 (cs_disasm_iter into one cs_malloc record); Capstone.swift:46 (detail mode); Capstone.swift:82 includeText; Disassembler.swift:4035-4062 (textSection, mappedSlice); Disassembler.swift:3949 decodeText; Shell.run for llvm-objdump; Capstone.swift:152 and MachineDetail.swift:249 (cs_insn and cs_aarch64 copies).

Mechanism: cs_disasm versus cs_disasm_iter: already iter with a reused record. Detail mode: 1.69G of Capstone's 6.73G per pass (nodetail 5.045G, cfloor 6.733G) and every consumer needs it; in Capstone 6 the printer fills operand detail, so text and detail cannot be separated, and includeText: false saves only 3.6% (8.157G against 8.462G) while every streaming pass reads the text. Decoding the image once and keeping it would save about 25G (3.2% of a') but a kept Instruction is about 350 bytes, about 230 MB for SYN against a 250 MB footprint: fails the +50% footprint gate and the streaming rule; a hand decoder is already a DEAD END (PRODUCTION-READINESS.md:23641). Copying cs_insn/cs_aarch64 per instruction: memmove is 106 samples, 0.12% of a'; avoiding it needs hand-computed offsets into a C union. Engine and __text per span: fixed by 66ffd91a; on the array path CapstoneEngine.init is 1 sample. mmap: a standalone image's code is already a slice of one mapped file. llvm-objdump child: 1.4G instructions outside np1's count, 27 busy samples in Shell.run. Demangling: memoized by 73298a3f; only the hop remains (decode-io-6). fullCache, codeSections(in:), CapstoneEngine.init: each under 0.1%. Capstone build flags: Ccapstone.o references ___assert_rtn and ___stack_chk_fail (no NDEBUG, stack protectors on); not measured, likely well under 1%, only relevant if the fork in decode-io-8 happens.

Evidence: measured-microbenchmark. Expected gain: None proposed. Capstone's own decode (10,143 instructions per decoded instruction, 6.7G per pass over SYN) is the floor swiftdc cannot lower from its side except through decode-io-8.

Risk and how to A/B: Not applicable.

## algorithms-00-headline-measured-no: Super-linear passes are not why libSwiftSyntax costs 779G; the cost is a constant of about 1.17M instructions per decoded instruction

Where: Whole tool. SYN function sizes from `xcrun dyld_info -function_starts` (algorithms/syn.starts): 39,033 functions, 665,461 instructions, median 3, mean 17; functions of 500+ instructions hold 7.7% of instructions, 200+ hold 20.0%, one function (0x8e3b0) has 31,495.

Mechanism: Measured with np1: `disasm SYN -f 0x1f38 --structured` (2 instructions) = 231,299,632,553; `-f 0x8e3b0` (31,495 instructions) = 255,716,594,476. The giant function costs 24.4G = 0.78M per instruction, against (779G - 231G)/665,462 = 0.82M for the image after the same fixed part, so it is linear. Scaling fixtures (scale/gen.py, three `swiftc -O` compiles, N = 100/400/1600 units): call-dense straight-line code stays at 0.97M, 0.97M, 0.98M per instruction from 314 to about 4,800 instructions, so no per-call rescan of the function exists. Two shapes are super-linear (see loops-forward-reach and tracer-reach-linear) but those passes are under 1.5% of SYN.

Evidence: measured-microbenchmark. Expected gain: None from this entry. It says where not to look: on SYN the algorithmic topic is worth about 7% (the async scan gate) plus 2 to 3% of small items; the rest is the per-instruction constant owned by strings, hashing and reference counting.

Risk and how to A/B: None. Caveat: shares quoted below are busy samples (time), good to about a point, not instruction counts.

## algorithms-async-scan-gate: Skip the whole-image async funclet scan when the image names no concurrency runtime entry

Where: AsyncFuncletIndex.build, AsyncFuncletIndex.swift:746. Without hint sections scanSet = functionStarts.sorted() (:777); the loop at :874 decodes every function, builds blocks (:882), runs AsyncHardwareFrames.inputs (:889) and walks a straight-line path from every run (:894); straightLinePath (:657) reaches 7 runs back and 15 forward, so an instruction is walked up to 16 times. Share: 6,381 of 88,333 busy samples in the serial SYN run = 7.2%; 20.6% of the driver thread in the parallel run (= 8.6% of busy); 7 to 10% inclusive on xrefs. In a filtered query (`disasm SYN -f 0x1f38 --structured`, sampled: runs/sample-syn-filtered.txt) it is 14,605 of 28,352 busy samples = 51.5%, because the filtered path builds the index twice (Disassembler.swift:5543 in matchedRanges and :2161 in assemble).

Mechanism: The work is unused on SYN: `xcrun nm -u SYN | grep -ci 'task\|continuation\|async'` prints 0 and there is no __swift_as_* section. Without hints the index keeps a function only with full evidence (:1286-1308): edges are filtered by allocatesContext, which a function enters only at :941 and :991 when a call or terminal branch is named swift_task_alloc, swift_task_switch, swift_continuation_init, a runtimeWaitResumeRegister name, or reaches a ContextAllocatorHelper (which requires a tail call named swift_task_alloc, :420). The only other output, completionSends (:1283), needs a name with the prefix "@objc completion handler block implementation for " (:536). So an image that neither imports nor defines any of those names gets an empty index after walking everything. Cheaper: when hints == nil, check the image's import and symbol names once for that closed set and the thunk prefix; if none, return AsyncFuncletIndex(hintSectionsPresent: false). No compiler trick involved: it removes about 55G of hashing, decoding and string work.

Evidence: profile-attributed. Expected gain: About 7% of instructions on `disasm SYN --structured` (about 55G of 779G), 7 to 10% on `xrefs SYN --unreferenced`, and about half of a filtered SYN query (231G to about 115G). No gain on an image with hint sections (only funclets are scanned) or one that uses concurrency without hints. A/B: `Tools/blast-radius.sh <base> <new> <out> --real --perf` must show zero diff lines; then `/usr/bin/time -l swiftdc disasm SYN --structured` (expect about 720G against 775G) and `-f 0x1f38` (expect about 115G against 231G).

Risk and how to A/B: Soundness of the gate, low to medium. Names reach the scan two ways, nameOf(target) and DisassembledFunction.calleeName(of:) (:935, :969-970), so decide from the image's imports and definitions (symbols, stubs, binds, metadata names), not from one dictionary. A dyld-cache image resolves runtime entries through the cache and should keep the scan. Guard with a test that builds the index both ways on every fixture and asserts equality. No effect on memory or determinism.

## algorithms-loops-forward-reach: Keep the loop finder's forward walk inside the loop body (quadratic to linear)

Where: LoopCarriedRegisters.loops, LoopCarriedRegisters.swift:118-125, called from Disassembler.swift:14767. For every loop header it walks forward over every block the header reaches, then intersects with the body: O(loops x blocks). Share: 0.47% inclusive on SYN; in the `loops` scaling fixture 12.9% of busy samples at 400 loops and 30.2% at 1,600 (that function's cost per instruction goes 0.97M, 1.09M, 1.62M).

Mechanism: Step only to successors that are in `body` and assign body = reached. Same set, by proof: take a body block y the header reaches and a path header to y that does not return to the header; every block x on it reaches y, and y reaches the back edge's source without passing the header, so x does too, which is the definition of body; the path stays in body. The old walk does a Set<UInt64>.insert (SipHash, stdlib/public/core/Hasher.swift:295) per reachable block per loop and allocates a filtered successor array per visit (LoopCarriedRegisters.swift:78). Micro-benchmark mb/loops_bench.swift: the function copied from :74-134, fed real CFGs printed by `np1 disasm --cfg`, built with `xcrun swiftc -O`, five calls per run, parse baseline subtracted (mb/loops_bench.out): 1,195 blocks/400 loops: old 464.5M per call, new 17.6M; 4,796 blocks/1,600 loops: old 7,226.7M, new 68.4M. Old grows 15.6x for 4x blocks, new 3.9x. `loops_bench <cfg> check` found identical results on both scale CFGs, SYN 0x117d28 (917 blocks) and 210 functions from 15 fixture dylibs (51 loops, 17 with bodies over two blocks). The 7.2G per call matches the real tool (30.2% of the 28.3G run is 8.5G).

Evidence: measured-microbenchmark. Expected gain: Under 0.3% on SYN. On a function with hundreds of loops, about a quarter of its analysis (about 7G of the 18.5G `loops` function at N=1600). A/B: zero blast-radius diffs, then `/usr/bin/time -l swiftdc disasm scale/libscale1600.dylib -f loops --structured` (28.3G now, expect about 21G).

Risk and how to A/B: Very low: local, provably the same set. Pin it with a test on a loop entered at a second block (libLoopEntry), which is the case the intersection exists for.

## algorithms-tracer-reach-linear: Stop paying for every escaped frame address at every call and join in the tracer (quadratic time and memory, ends in a state-budget decline)

Where: ValueTracer escape markers. Each frame address passed to a call becomes a .frameEscaped(offset) entry of State.reach and never leaves (ValueTracking.swift:1886-1888, :3436). With R markers: forgetEscapedFrame (:8557) counts them by `registers.keys.filter(isEscapeMarker).count`, iterating the whole state on every call; escapedReach (:8570) calls DurableFrameReach.effect (FrameReach.swift:197-213), building a Set<Region> from all R markers on every call; meet unions each predecessor's reach (ValueTracking.swift:3436) via formUnion (FrameReach.swift:179) through the counting subscript (:168-176), three hash lookups per marker; inState and outState hold a reach dictionary per block. Share on SYN: forgetEscapedFrame 0.55% inclusive, meet 0.98%. In the `diamonds` fixture the tracer is 65 to 70% of busy samples; at N=1600 forgetEscapedFrame 16.5%, formUnion 13.1% (8.7% at N=400), effect 12.1%.

Mechanism: Measured on np1 (`-f diamonds --structured` minus `-f tiny`): 2,106 instructions 1.43G (0.68M each, 15 MB); 8,978 instructions 13.23G (1.47M each, 75 MB); about 36,000 instructions 61.30G (1.70M each, 679 MB). At N=1600 the function has 1,600 exclusivity access buffers (38,416-byte frame) and the render begins "value analysis stopped at its state budget: values, arguments and conditions here are not recovered": about 44G and 640 MB spent, then nothing claimed. Any Swift function passing many stack temporaries by address has this shape (exclusivity checks, inout, unspecialised generic calls). Cheaper, in order of risk: (1) count markers in O(1) from reach.logicalCount (FrameReach.swift:166) plus a counter for the few marker keys in `other`; (2) keep the FrameMemoryEffect with the reach value and clear it in the setter, so a call that adds no marker reuses it; (3) merge storage directly in formUnion and fix the count once; (4) later, intern markers per function and keep a bitset per state, so a union is a word OR and per-block memory is R/8 bytes. docs/OptimizationTips.rst:239 (in-place mutation instead of reassignment) is the same advice for `accumulator = accumulator.intersecting(with: state)` at ValueTracking.swift:3394.

Evidence: measured-microbenchmark. Expected gain: Under 1% on SYN. On a function with hundreds of address-taken slots, 30 to 40% of its tracer time for steps 1 to 3. Step 4 removes the quadratic memory (679 MB for one 36k-instruction function) and turns a declined function into an analysed one, which is a completeness gain and will then cost more on that function. A/B for steps 1 to 3: zero blast-radius diffs, then `/usr/bin/time -l swiftdc disasm scale/libscale400.dylib -f diamonds --structured` (15.08G, 75 MB now).

Risk and how to A/B: Steps 1 to 3 low: no value changes. Step 4 medium: FrameReach.swift:186 says the union keeps right-input payload overwrite order, so differing payloads must keep that order; its render change at N=1600 (budget note becomes values) must be explained in the commit. The fix itself is code reading; only the problem is measured.

## algorithms-enrich-classify-once: One classification sweep in enrichCallArguments instead of about 78 whole-function scans, several of them repeated

Where: Disassembler.swift:14099 enrichCallArguments. function.instructions is scanned about 78 times with filter/compactMap/contains/for. Repeats: the five `original…` sets at :14720-14724, the same five predicates as `resolved…` at :14850-14853, two again at :15050-15051 (hasNamedABIContract three times per instruction); the address-to-index dictionary is built at :15428 and again at :15841; `function.instructions.first(where: { $0.address == site })` at :19638, :20077, :20819 is a linear search per site. Share: direct collection scans under enrichCallArguments are 3,930 of 37,334 samples (algorithms/children-enrich-all.txt) = 4.4% of busy samples in the serial SYN run.

Mechanism: One sweep that visits only calls and branches (the only instructions that can carry these facts) fills all the sets. When annotateIndirectControlFlowTargets (:14725) changed nothing, the `resolved…` sets equal the `original…` ones and need no scan. The existing index dictionary answers the three linear searches. Each filter copies matching Instruction values into a new array and each `$0.facts.x` read copies the Facts struct (Instruction.facts.getter, 1.0% deep in the profile), so every scan pays retain and release per instruction; fewer scans over fewer instructions remove those.

Evidence: profile-attributed. Expected gain: 1 to 2% on `disasm SYN --structured` (a third to a half of the 4.4%). A/B: zero blast-radius diffs and the total instruction count of the `--perf` rows.

Risk and how to A/B: Low for output: the sets are the same. It is a refactor inside a 7,000-line function, so it lands alone. The linear searches are not a measured problem (the straight-line fixture stayed at 0.97M per instruction up to 1,600 calls).

## algorithms-asyncscan-callkill-guard: Do not build and hash 72 string keys per call into maps that are empty

Where: AsyncFuncletIndex.swift:1023-1027 inside the path walk: `for n in 0...17 { pages["x\(n)"] = nil; held["x\(n)"] = nil; contexts["x\(n)"] = nil; tasks["x\(n)"] = nil }`. Same shape at CalleeRegisterSummary.swift:2941 (`state.registers.remove("x\(index)")`, 19 per call) and :2423. Share: lines 1024-1025 are about 940 of 6,381 samples of the scan = 1.06% of busy samples in the serial SYN run.

Mechanism: Each pass builds 72 strings by interpolation (stdlib/public/core/StringInterpolation.swift:63) and hashes each, because removal has no empty fast path: Dictionary._Variant.removeValue(forKey:) calls find directly (stdlib/public/core/DictionaryVariant.swift:398-415), while lookup and contains return early when count == 0 (NativeDictionary.swift:369-385). Micro-benchmark mb/callkill_bench.swift (`xcrun swiftc -O`, 200,000 call events, setup subtracted, mb/callkill_bench.out): as written 39,342 instructions per call event; static key table 18,912; static keys plus an isEmpty guard per map 5,467.

Evidence: measured-microbenchmark. Expected gain: Up to 1% on SYN if the async scan gate is not taken; nothing on SYN if it is. Still helps any image that is scanned. A/B: zero blast-radius diffs, then the SYN structured count.

Risk and how to A/B: Very low: removing a key from an empty dictionary changes nothing.

## algorithms-pass1-cfg-once: Build each function's blocks once per pass instead of two to five times

Where: Pass 1 builds a CFG at Disassembler.swift:1369 (indirectResultUse) and again at CalleeRegisterSummary.swift:590 (function.basicBlocks(), which is `retainedCFG ?? FunctionCFG(self)`, Disassembler.swift:632); the async scan builds a third at AsyncFuncletIndex.swift:882, a closeOverCalls rebuild a fourth, pass 2 a fifth (Disassembler.swift:2684). Share: FunctionCFG.init 2.08% inclusive and basicBlocks() 1.17% in the serial SYN run; 591 samples (0.67%) are the second pass-1 build.

Mechanism: Hand the CFG built at :1369 to the summary when withJumpTables added no switch targets, which is the common case. FunctionCFG.init builds a Set of every instruction address and a Set of leaders per build (FunctionCFG.swift:72-97), so each avoided build is that much hashing and allocation.

Evidence: profile-attributed. Expected gain: 0.5 to 0.8% on `disasm SYN --structured` and xrefs. A/B: zero blast-radius diffs; both SYN counts.

Risk and how to A/B: Low. A function with jump tables must keep its own build, since its switch targets change the blocks.

## algorithms-filtered-double-work: A filtered query builds the async index twice and runs the tracer twice

Where: Two index builds: Disassembler.swift:5543 (matchedRanges) and :2161 (assemble). Tracer: swiftErrorIndirectBodyDependencies (Disassembler.swift:2455, called at :2266) runs a bare ValueTracer().analyze on every decoded body with an indirect call before the real analysis runs the tracer again. Share: the extra tracer run is 29.3% of busy samples in the filtered diamonds run at N=400 and 39.5% at N=1600; the two index builds are 51.5% of a filtered SYN query.

Mechanism: Build the index once and pass it to both users, after showing the two nameOf closures (:5540 and :2166) agree on the names the index reads. For the tracer, keep only what the first run is for (indirectControlFlowTargets) or defer the dependency question until the real analysis has answered it. Pure repeated work removed.

Evidence: profile-attributed. Expected gain: Filtered queries only. Half of the async share on images where the gate does not apply (no-hint images that use concurrency), and up to a third of a large matched function's analysis. A/B: `swiftdc disasm <app> -f <large function> --structured` before and after, outputs compared with cmp.

Risk and how to A/B: Medium. The two nameOf closures are different functions and the bare tracer has no entry convention, so neither result can be assumed equal without a test.

## algorithms-closeovercalls-order: Rebuild callers after their callees in closeOverCalls (unmeasured lead: count first)

Where: CalleeRegisterSummary.closeOverCalls, CalleeRegisterSummary.swift:1698. The worklist is seeded in address order (:1726) and each visit decodes the function again and recomputes its preservation (Disassembler.swift:1409-1425). Share: 2,793 samples = 3.2% of the serial SYN run; 3.3 to 4.9% across workloads.

Mechanism: Seed the worklist callee-first (post-order over `callees`) so a function is usually rebuilt once, after its callees have settled, instead of again each time a later-addressed callee changes.

Evidence: inferred. Expected gain: Unknown, at most 1 to 2%. I could not count rebuilds per function with a frozen binary. Count `rounds` against distinct starts first; if the ratio is near 1 this is a dead end and should be recorded as one.

Risk and how to A/B: Medium. A rebuild replaces a summary instead of merging, so the order may change only if the fixed point is the same; the blast radius decides.

## algorithms-checked-already-fine: Checked and fine, or already done: do not spend time here

Where: (a) Tracer worklist `worklist.removeFirst()` ValueTracking.swift:1849. (b) selfRegisterFlow and exitValues worklists, CalleeRegisterSummary.swift:2862 and :2271. (c) LoopCarriedRegisters liveness :99-108. (d) Structured renderer. (e) ValueTracer.mayWriteMemory ValueTracking.swift:8865, called from nextSpills :8741.

Mechanism: (a) O(blocks) per pop (stdlib/public/core/RangeReplaceableCollection.swift:616) but 8 samples of 88,333. (b) Last-in worklists with no queued set can revisit a join once per predecessor, but their share fell from 5.7% to 4.9% as the diamonds function grew 4x, so they are linear in practice; their constant (string-keyed register maps, 66% hashing in applyCall) belongs to the hashing topic. (c) Round-robin in reverse block order converges in a few passes and did not show up. (d) 3 to 10% of the scale runs, not growing with size. (e) A per-instruction, per-lap mnemonic prefix test: 494 samples, 0.56%; a string cost, and computing it once per function in FunctionFacts would be output-identical by construction. Already done and not re-proposed: d61fac25, 07023572, 7c03a1da, 98321d7c, 8fabd02e, ce596d38. Near a dead end: PRODUCTION-READINESS.md:26203 (CFG view for the async index) changed the data structure of the same scan and gained nothing; the gate is different because it skips the scan.

Evidence: measured-microbenchmark. Expected gain: None, except (e) at up to 0.5%, which the strings topic should own.

Risk and how to A/B: None. Found in passing, not speed: `np1 disasm scale/libscale1600.dylib -f straight --structured` renders 1,600 chained calls as four lines ending in `/* unresolved call @ 0x2c0a0 */ ?` (scale/out-1600-straight.txt); the depth cut is marked, but "unresolved call" is not what happened and about 1,596 calls have no line. Worth an issues.md entry for the integrator to judge.
