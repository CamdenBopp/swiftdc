# Scoring rubric (shared by every scorer; apply it identically to both tools)

Root: <scratch> (call it $S)

Inputs
- Fixture sources and dylibs: $S/abi2/<area>/ . Source comments state the true behaviour. Dylib names encode the opt level.
- Ghidra 12.2: $S/ghidra/cmp/<area>.<dylib-basename>.ghidra.c (per function: `=== addr name`, `// signature:` line, decompiled C).
- swiftdc: $S/ghidra/cmp/<area>.<dylib-basename>.swiftdc.txt (`disasm --structured`).
- Ground truth: source + comments, and `xcrun llvm-objdump -d --no-show-raw-insn <dylib>` (add `--disassemble-symbols=<mangled>` to narrow), `xcrun swift-demangle`, `xcrun llvm-objdump --section=__TEXT,__cstring -s` / `__swift5_reflstr` etc. for literal bytes. When unsure, READ THE ASM.
- Read-only: never edit or build anything in the swiftdc checkout. Write only under $S/ghidra/scores/parts/.

Which functions
- Score every public, user-written function, in every build assigned to you. Include user `init()` (if only `__allocating_init` survives, score that), user methods, user computed properties (e.g. `unownedExecutor` getter), user top-level functions including `@inline(never)` sinks.
- Also score user-written closure bodies emitted as their own function (e.g. `closure #1 in groupSum`, `implicit closure #1 in asyncLetMul`, `closure #1 in spawn`) as separate rows named `closure #N in f`.
- Skip: stored-property getters/setters/modify accessors, value witnesses, metadata accessors, outlined copies/destroys, `__swift_*` helpers, protocol witness thunks, partial-apply forwarders, reabstraction thunks, one-time initializers, `variable initialization expression`, deinit, memberwise inits, Error witness getters.
- Async functions: score the function as a whole across all its funclets (`.resume.N`, `TQ0_`/`TY0_` pieces, Ghidra's separate `sub_`/funclet entries). A wrong statement in any funclet makes the body WRONG.
- If a function is absent from a tool's output entirely (not emitted at that level, e.g. inlined away), it is absent for both: omit the row. If present in the binary but missing from one tool's output, score that tool DECLINED/DECLINED and note it.

Axis 1, interface (parameters and result)
- What counts as the tool's interface claim: for Ghidra, the C prototype (`// signature:` line and the function's declaration line); the `/* demangled */` comment is just symbol text and does not rescue a wrong prototype. For swiftdc, its header line (the demangled signature) plus any parameter/return registers its body shows.
- CORRECT: parameter count, which values/registers, self, and the result type/arity all match the binary.
- WRONG: shows a parameter the code does not take, misses one it reads, puts a value in the wrong register, or claims a wrong result type/arity (e.g. `void` for a function returning Int, a String result split wrong).
- DECLINED: shows unknowns: `?`, raw `in_x0`/`unaff_x20`/`x20`-style registers standing in for a parameter or self or the async context. Raw registers count as DECLINED for that value, not WRONG.
- Precedence: any WRONG piece -> WRONG; else any DECLINED piece -> DECLINED; else CORRECT.
- Swift calling convention facts: self in x20 (methods, actors); async context in x22; error out in x21; String = 2 regs (x0,x1); async functions return via the continuation (result in x0.. at the resume call). An extra hidden parameter shown with a correct role is fine; an extra parameter that the code does not read is WRONG.

Axis 2, body
- CORRECT: every statement and the returned value are semantically right. Names may differ. Raw offsets are fine if right. A string literal must be byte-exact (escapes must denote the right bytes).
- WRONG: any statement, value, condition, callee, argument, or string contradicted by the binary, or user-visible code silently missing (e.g. a call dropped, an argument dropped, the return value missing or wrong, a branch missing).
- PARTIAL: right, but with some `?`/unresolved pieces (raw registers, `DAT_`/`_UNK_` loads of a constant, undecoded raw string bits that are numerically correct) and nothing wrong.
- DECLINED: essentially nothing recovered (empty body, only `?`, or only raw noise for a function that does real work).
- Specific conventions (apply to both tools):
  - A string literal shown only as its correct raw immediate bits (e.g. `0xe500000000000000`) = unresolved -> at best PARTIAL.
  - A constant rendered as the address of an unrelated symbol (e.g. `&MACH_HEADER.cpusubtype + 2`, `&segment_command_00000020` for an integer/discriminator) is a false claim -> WRONG.
  - A call whose argument list drops an argument the callee takes (e.g. `print(items, separator)` with the terminator missing) -> WRONG.
  - Runtime retain/release noise may be shown or hidden; neither is wrong.
  - Ghidra `halt_baddata()` / `UNRECOVERED_JUMPTABLE` / warnings that truncate the body: whatever follows is missing -> WRONG if user code is lost, DECLINED if nothing was recovered.
  - For async: tail-calling the continuation with the result counts as "return value"; the result must be identifiable and correct. An await of a callee must name the right callee.
  - Isolation hops (swift_task_switch to an executor) are part of the body; a missing or misattributed hop that the binary performs is WRONG only if the tool claims something contradictory (e.g. names the wrong executor); omitting pure runtime plumbing is fine.
- Be strict and symmetric. A plausible-looking guess that is wrong is WRONG.

Output (per chunk): $S/ghidra/scores/parts/<area>-<chunk>.md containing
1. A markdown table with exactly these columns:
   `| function | level | Ghidra interface | Ghidra body | swiftdc interface | swiftdc body | note |`
   values from {CORRECT, PARTIAL, WRONG, DECLINED} (PARTIAL only for body). Note only when not all four CORRECT: one line naming the concrete reason, e.g. `G drops print terminator; S shows x20/x19 for s`.
2. Totals per tool per axis for your chunk.
3. "Candidate examples": up to 3 where Ghidra beats swiftdc and up to 3 where swiftdc beats Ghidra, each quoting both outputs briefly (a line or two) and the truth (asm or source), with function+level.

Addendum for the 2026-11-13b re-score (swiftdc columns only)
- swiftdc now ends a function it has no signature for with `return // x0 = <value>`: a comment stating what x0 holds at the return, explicitly not a claim that the function returns it. Score it as follows, and no more generously:
  - Interface: it shows no result claim, so the result is DECLINED (not WRONG, and not CORRECT). Parameters are scored as before.
  - Body: the commented value counts as the shown result value. If it equals the true returned value and everything else is right: CORRECT. If the value is wrong: WRONG. If it contains `?` pieces: PARTIAL.
  - A value-returning function that still ends in a bare `return` or shows no value at all is unchanged: WRONG on both axes, as before.
- `let rN = call(…)` followed by a use of `rN` is one call, spelled once.
- Ghidra's columns are not re-scored: copy them unchanged from the previous table. Ghidra's renders are unchanged.

Addendum for the 2026-11-30 re-score (swiftdc columns only)
- Re-scored at revision c2d82b6 for the rows whose render changed since 2026-11-13b; every other row, and both Ghidra columns, are copied unchanged. A row is scored for what its render says now: one that moved on a line swiftdc did not change (a rule the earlier scoring applied unevenly) keeps the stricter score, and its note says so.
- An argument list that ends in `…` states only what was tracked, never the whole call. `F(…)` and `F(?, …)` are unresolved pieces, like `?`: PARTIAL at best, never a dropped argument.
- `error`, `error1`, `error2` name the Swift error register left by the function's first, second… untyped-throwing call; `context[0x10]` is a closure context word; `arg0.i.n` is a nested field of a by-value struct argument; `return self` in a class `init` is the object in x20. Each is a claim and is checked against the disassembly like any other value.
- A comment in place of a body (`// nothing but a return`, `// no statement recovered from N instructions`, a list of folded symbols none of which is attributed) claims nothing: DECLINED, as the comment it replaced was.

Addendum for the 2026-12-03 re-score (swiftdc columns only)
- Re-scored at revision c7903f8 for the rows whose render changed since 2026-11-30 (c2d82b6); every other row, and both Ghidra columns, are copied unchanged. A row is scored for what its render says now.
- `return // x0 = ?` (or `d0`, `x1`…): the function has no signature, and the comment says it writes that register on the way out with a value the analysis could not name. It claims no result: the interface result is DECLINED, and the body is PARTIAL at best for that value, as any `?`.
- A loop's closing branch can carry what each register the loop keeps becomes on one lap, in terms of the registers at the top of the lap: `x0 = (x0 + mem64[x8]); x8 = (x8 + 8); x9 = (x9 - 1)`. The assignments happen together, so every name on the right is the value before the lap. `x5 = ?` (or `q0 = ?`) says the register changes to a value not shown: an unresolved piece. Check each update against the loop's instructions; a wrong update is WRONG.
- `do { … } while (c)` is a loop tested at the bottom.
- `(a, b) = (x, y)` is one pair store: both targets receive the values on the right, read before either is written.
- `mem64[x22 + 0x40] = (…)` is a store to the async frame (the context in x22) at that offset; it is shown only where it updates a variable kept across an await.
- `// arguments are numbered as it takes them: <signature>` heads a specialization that dropped or reordered parameters; its `argN` counts the parameters it takes, not the source's.
- Every new statement is a claim and is checked against the disassembly like any other.

Addendum for the 2026-12-05 re-score (swiftdc columns only)
- Re-scored at revision efecd5db for the rows whose render changed since 2026-12-03 (c7903f8); every other row, and both Ghidra columns, are copied unchanged. A row is scored for what its render says now.
- `// async function: N resume funclet(s) recovered, more may exist: …` states only the funclets found; it is no count of the function's funclets. A funclet printed elsewhere as "its parent async function was not recovered" is part of the function all the same, and its statements are scored with it.
- `entry_self_0`, `entry_self_8` name the word a by-value `self` held at that offset on entry, kept across a call that consumed it.
- `local_18 = r0` (or a pair, `(local_20, local_18) = (r0.0, r0.1)`) is a call result stored to a stack local whose address a later call takes.
- `self.kind = Module.Enum.case` is a tag stored to a field declared that enum: check the case against the declaration order, not the raw value.
- `block(<function>)` is a global block literal whose invoke function is the one named. `@YES`, `@NO` are the boxed booleans.
- An operator call prints its arguments after its fixity: `Swift.Comparable.< infix(a, b)`.
- Every new statement is a claim and is checked against the disassembly like any other.

Addendum for the 2026-12-08 re-score (swiftdc columns only)
- Re-scored at revision 73a8eaaf for the rows whose render changed since 2026-12-07 (f5d702d3); every other row, and both Ghidra columns, are copied unchanged. A row is scored for what its render says now.
- `yield ?` (or `yield &self.field`) ends a coroutine accessor's ramp: the `ret` hands back the resume funclet in x0 and the yielded value in x1. It claims the yield, not the accessor's completion. `?` is an unresolved yielded value: PARTIAL at best.
- `@[@"p", @"q"]` and `@{@"k": @"v"}` are a static Objective-C array or dictionary of constant strings: check each element against `__objc_arrayobj` / `__objc_dictobj` and the CFStrings they point to.
- `block(<function>)` also names a stack block whose header, written in this function, holds that invoke function. Check the store of the invoke into the block.
- `bit 0 of ?` tests the low bit of an unresolved value: an unresolved piece.
- A register a call may have written reads `?` in a condition (`if (? != 0)`), where an earlier revision printed the raw register. Both are unresolved pieces; the score does not move on that alone.

Addendum for the 2026-12-12 re-score (swiftdc columns only)
- Re-scored at revision 852d82be for the rows whose render changed since 2026-12-08 (73a8eaaf); every other row, and both Ghidra columns, are copied unchanged.
- `&name` is the address of the global variable `name`, shown where the function formed that exact address. Check it against the symbol table. It resolves the piece a raw `0x…` address left unresolved. `mem64[&name + 0x10]` does not appear: a store past a variable's start keeps its numeric address.
- `resume Callee(abort: false)` is the caller completing a yielding accessor's access. It names the continuation call an earlier revision printed as an unresolved indirect call. Check that the continuation called is the one the named ramp returned.
- `// no fall-through` after a call says the call never returns, so the arm ends there. A stack-guard tail now reads `if (guard == 0) { return … } else { __stack_chk_fail() // no fall-through }`. The structure is scored like the `if (guard != 0) { __stack_chk_fail() }` it replaces.
- `return // d0 = ?` beside a known x0: where the function wrote d0 after its last call and x0 is only what that call left, the comment names d0. A comment that names a leftover argument register in the result's place is scored WRONG on the body, as `big_fp` was.

Addendum for the 2026-12-16 re-score (swiftdc columns only)
- Re-scored at revision facc1c96 for the rows whose render changed since 2026-12-13 (233e9c48); every other row, and both Ghidra columns, are copied unchanged.
- A function with no signature that ends in a tail call (`b callee`) now ends `callee(…)` then `return // x0 = ?` in a body of one block too. The 2026-12-03 rule applies as written: the interface result is DECLINED and the body is PARTIAL at best. Where the source function is void, the row loses the CORRECT it had for showing no result: nothing in the binary tells a void function from one that returns its callee's result.
- `return callee(…)` at a tail call claims the callee's result is the function's. It is CORRECT where the function has a signature that returns a value of the callee's kind and the instruction is a branch to that callee.
- `let rN = alloc(…)` then `mem64[rN + 0x10] = …` names the base of a store by the call that produced it, where an earlier revision printed the raw register. A named base is a resolved piece; check that the register stored through is the call's result.
- `mem64[local_N] = …` is a store to the frame at an address the function then passes to a call. It is a claim like any store. A value printed as a raw register (`x8`, `d0`) is an unresolved piece, so a row that was CORRECT with the store hidden is PARTIAL with it shown that way.
- A vector store whose value is not proven prints `mem128[…] = ?` where an earlier revision printed the register (`q0`). Both are unresolved pieces; where the register was not what the binary stored (`fuse`), the row moves from WRONG to PARTIAL.

Addendum for the 2026-12-30 re-score (swiftdc columns only)
- Re-scored at revision ab6dbc69 for the rows whose render changed since 2026-12-16 (facc1c96); every other row, and both Ghidra columns, are copied unchanged. A row is scored for what its render says now.
- The rubric's WRONG for missing code is for code *silently* missing. Four new lines say that something is there and not shown. Each is an unresolved piece, PARTIAL at best, and each is a claim that is checked:
  - `// N stores not shown and not explained (see swiftdc audit)` heads a function with N stores the view prints nothing for. A row that was WRONG only for a store it dropped is PARTIAL when this line is present and the dropped store is among the N (`swiftdc audit <dylib>` lists them by address). A dropped store the line does not cover is still WRONG. A row that was CORRECT stays CORRECT only if every counted store is one the earlier scoring accepted as hidden plumbing (a frame spill, a callee-saved save); otherwise it is PARTIAL.
  - `callee(self: ?, …)` says the call has a receiver and it is not proven. It is not a dropped argument. A row that was WRONG only for a dropped receiver is PARTIAL.
  - `// carried between passes, updates not shown: x8, x9` before a loop says those registers change each pass and the loop's text does not show how. A row that was WRONG only for a loop update it dropped (an accumulator, a counter) is PARTIAL when the dropped update is to a listed register. Check the list against the loop's instructions.
  - `return ?` in a function with a signature says it returns a value the analysis could not name: PARTIAL, as any `?`.
- `// traps on overflow: (a + b)` (or `on unsigned overflow`) states the checked operation and that it traps; the check's `if … trap()` is folded into it. Check the operation and its operands against the instructions (`adds`/`subs`/`smulh` and the `b.vs`/`b.hs` to a `brk`). Named, right operands: a resolved piece, and a row WRONG only for an omitted trap can be CORRECT. Raw registers as operands: an unresolved piece, PARTIAL. A wrong operation or operand: WRONG.
- A line that was removed (`mem64[local_20] = self; mem64[local_20 + 0x8] = x8`, the `objc_super` pair) is scored as the 2026-12-16 addendum scored it hidden: the `[super …]` send already says it.
- Type names changed spelling with the metadata reader (`CFString` for `__C.CFStringRef`, fuller `where` clauses). A header is checked against the symbol and the descriptor as before; a spelling change alone moves no score.
- `// reads at entry: x0, x1` under a closure's header (from 7a9e8bf5) lists the argument registers the entry reads before writing them, printed when that is more than the name has parameters. Check the list against the first instructions. A row that was interface WRONG only because the header omitted a capture is DECLINED when the capture's register is listed: the register is shown, and the render does not say it is a capture or give it a type. It is not CORRECT.
