# Notation of the pseudocode views

What each mark in `disasm --pseudo` and `disasm --structured` says, and
what it does not. This is the reference [STABLE-1.0.md](STABLE-1.0.md)
asks for in M4. It is a draft until 1.0 freezes it: an entry here was
checked against the renderer's source or a fixture render on the date
given, and the last section lists what is not written down yet.

The rule behind all of it: a value, name, callee or condition that is not
proven prints `?` or stays raw. Nothing here is a guess.

## Unknown and omitted

| Mark | Says | Does not say |
|---|---|---|
| `?` | A value exists here and is not proven | That the value is absent, zero or unused |
| `…` in an argument list (`ext(…)`) | The list is not closed: the callee may take more arguments than are shown, and a receiver may be among them | That it takes none |
| `self: ?` | The callee is an instance member, so the call has a receiver, and it is not proven (2026-12-27, `receiverIsUnplaced`) | Where the receiver is passed |
| `// N stores not shown and not explained (see swiftdc audit)` | The function has N stores to memory that the view prints nothing for and no rule explains hiding. `swiftdc audit` lists each by address (2026-12-27) | That the stores are dead, or that the count covers stores hidden by a named rule |
| `// value analysis stopped at its fixpoint cap: …` (or `state budget`) | The value tracer gave up on this function at one of its bounds and claims nothing: no value, argument or condition below is recovered (2026-12-27) | That the function is malformed. It is large |
| `// carried between passes, updates not shown: x19, x21` | In the structured view, before a loop: these registers hold a value from one pass to the next and are written in the loop, and the loop's text shows no update of them. "Written" includes a call in the loop, which leaves x0 to x18 changed, and "hold a value" means something after the top of a pass may read the register: a return, or a jump out of the function, is taken to read the argument registers. So the list can name a register nothing really uses (x1 to x7 after a call, when the function ends in a tail call). It never leaves out a general register the loop does carry (2027-01-01) A named counter (`i += 1`) is the one register update a loop with this line can show (2026-12-28) | What the updates are |
| `// set before the jump: x0, x8`, above `indirect_jump(?)` | The block ending in this jump wrote these registers after its last call, other than the register it jumps through. The jump's target is not known, so whatever reads them is not shown (2026-12-31, 445a6081) | The values, or that the target reads them |
| `// no statement recovered from N instructions` | The view printed nothing for this body. With `: K runtime calls hidden` it says how many calls a rule hid | That the function does nothing |
| `// nothing but a return` | The body is a `ret` | |
| `// continues into 0x…` | The function's span ends at a boundary, not a return: control runs on into the next address | |

## Exits

| Mark | Says | Does not say |
|---|---|---|
| `return <value>` | The function returns this value, proven | |
| `return ?` | The function returns a value its signature declares, and the value is not proven | |
| `return` | The function returns with nothing claimed about a result. In a function whose signature returns `()` it returns nothing. In a function with no signature it is a bare machine return whose x0 is the function's first argument untouched, or what a callee declared to return nothing or hidden by a rule left | That a function with no signature returns nothing |
| `return // x0 = <value>` | No signature says the function returns a value. x0 holds this at the `ret`, which is what a caller would read | That the source function returns it |
| `return // x0 = ?` | The same, with x0 unknown: after a call or a tail call to a callee that may return a value, whatever it leaves there (2026-12-28 for `bl callee; ret`); or at a `ret` in a block no path of edges from the entry reaches, which nothing traced (2026-12-30). Such a `ret` that no edge enters at all prints under its own `loc_…:` label when the function has an `indirect_jump(?)` that may be what reaches it | That the function returns a value: a `void` function ending in such a call reads the same |
| `throw <value>`, `throw ?` | The path throws; the error is the value or not proven | |
| `machine_return() /* unresolved Swift success/error exit */` | A throwing function leaves here and the view did not prove whether this is its success or its error exit | Either one |
| `yield <value>`, `yield ?` | A coroutine ramp yields here | That the function ends |
| `trap()` | The path traps (`brk`, a failed precondition) | Which check failed |
| `// no fall-through` | Nothing in this function runs after the line above on this path: the call is declared never to return, or it is the last instruction of the function's code (2026-12-28 for a one-block body) | That the function returns, or that a callee nothing declares can never return |

## Calls

| Mark | Says |
|---|---|
| `callee(a, b)` | A call with these arguments, in source order as far as the callee's signature or body proves them |
| `callee(self: x, a)` | The receiver is `x`. `self.method(a)` is a dispatch through the function's own `self` |
| `virtual callee(self: x, a)` | The call goes through the vtable slot that the declared class of `x` gives `callee`. The code that runs is `callee` or an override of it, whichever the object's own class holds in that slot; it is not proven to be `callee`'s body. A dispatch through the function's own `self` keeps the `self.method(a)` spelling (2027-01-01) |
| `callee(a, default argument 1)` | The source left parameter 1 out and the binary passes its default: the result of the callee's own default-argument generator, a function listed under that name. The generator's call is not printed as a statement (2026-12-30) |
| `let r0 = callee(…)` | The result is bound once and read by name below, so the call is not spelled at every use |
| `return callee(…)` | A tail call whose result is proven to be the function's |
| `callee(…)` then `return ?` or `return // x0 = ?` | A tail call whose result is not proven to be the function's: the value is declined, the call is not printed as the returned expression |
| `if (c) { callee(…) … }` at a conditional branch out of the function | The taken path tail-calls `callee`. `goto 0x…` in its place is a jump to an address with no name (2026-12-27) |
| `[receiver selector:arg]`, `[super selector]` | An Objective-C send |
| `OUTLINED_FUNCTION_N(…)` | A call to a fragment the compiler outlined; its effect is the fragment's body |
| `sub_<address>` | A function with no name in the image |
| `/* unresolved call @ 0x… */ indirect_call(?, recovered_args: [a, b])` | A call through a register whose target is not proven. The list is what the argument registers held, not a proven argument list |
| `/* unresolved indirect branch @ 0x… */ indirect_jump(?)` | A jump through a register to a place not proven: a tail call through a pointer, a dispatch thunk's jump to the method, or a jump table that was not recovered |

Runtime bookkeeping (retain and release, metadata accessors, stack probes)
is hidden by named rules; `swiftdc audit` counts each rule.

## Values and operators

| Mark | Says |
|---|---|
| `arg0`, `arg1`, … | The function's parameters, in source order |
| `self`, `self.field`, `self->_ivar` | The receiver and its stored properties or ivars, named from metadata |
| `self->_ivar = v`, `self->_ivar = [v copy]`, `self->_ivar = nil` in an Objective-C method | A store to that ivar. It also stands for the runtime's property helpers when the object is `self` and the offset is that ivar's: `objc_setProperty…(self, _cmd, v, offset)` (with `[v copy]` when the helper's name says copy) and `objc_storeStrong(&self->_ivar, nil)`. The helper applies the property's ownership and atomicity, which the line does not show; the plain listing names the helper |
| `local_<hex>` | A slot of the function's frame, by offset |
| `mem64[address] = value` | A store of that width to that address, shown raw because no field or variable is proven for it |
| `&result` | The address the caller passed for an indirect result |
| `x8`, `w9` and other register names | The register's value at that point, not followed to its source. Two tests of one register name can test different values when the register is written between them and the write is not printed |
| `<`, `>=` and friends | Signed comparison |
| `<ᵁ`, `>ᵁ`, `>=ᵁ`, `<=ᵁ` | Unsigned comparison |
| `>>ˢ`, `>>ᵁ` | Arithmetic and logical right shift |
| `/`, `%` | Division and remainder at the signedness of the operands' types: signed on `Int`, unsigned on `UInt` |
| `/ᵁ`, `%ᵁ` | Unsigned division and remainder (`udiv`) of a dividend not proven unsigned |
| `/ˢ`, `%ˢ` | Signed division and remainder (`sdiv`) where an operand is typed unsigned |
| `bit N of x set`, `bit N of x clear` | A single-bit test |
| `+`, `-`, `*` | Two's-complement arithmetic. By itself it says nothing about overflow checking |
| `// traps on overflow: (a + b)`, `// traps on unsigned overflow: (a - b)` | In the structured view: the operation named is overflow-checked and traps when it overflows. The check's own `if … trap()` is folded into this line (2026-12-27). With no operation after the colon the operands were not spelled |

## Async functions

An async function is compiled as an entry and one piece per place it can
resume ("resume funclet"). Each piece is printed as its own function, and
a header line says where it sits. Checked against `asyncHeaderLine` and
fixture renders on 2026-12-28.

| Mark | Says | Does not say |
|---|---|---|
| `// async function: N resume funclet(s): resume #1 @0x…, …` | This is the entry, and these are all of its resume pieces, in order | |
| `// async function: N resume funclet(s) recovered, more may exist: …` | The pieces listed were found; the image has resume pieces with no recovered parent, so the list may be short | That the function has only N |
| `// async function: no suspension point` | The entry never suspends | |
| `// async function: suspension points, if any, were not recovered` | No resume piece was linked to this entry | That it never suspends |
| `// resume #K of the async function @0x…: entered when the await in 0x… returns` | This piece runs after that await finishes. `entered after the executor hop in 0x…` is the piece that runs once a hop lands; `entered when X in 0x… resumes it` names what resumes a continuation | |
| `// async resume funclet (kind); its parent async function was not recovered` | A resume piece whose entry was not found | That it belongs to no function |
| `// async resume funclet (kind) shared by N async functions (@0x…, …); it has no single parent` | Identical pieces of several functions were merged into one by the linker or compiler | Which function a given run came from |
| `let awaited1 = await callee(a)` | An awaited call whose result is read below by that name. `await callee(a)` alone is one whose result has no proven name | That the code after it is in this piece: it continues in the next resume piece |
| `await indirect_call(?)` | An awaited call through a pointer (a closure or a witness) whose target is not proven | |
| `await hop_to_executor(generic)` | A switch to the generic (non-actor) executor. `MainActor` is the main actor's | |
| `await hop_to_executor(call(…))` | A switch to the executor that call returned | |
| `await hop_to_executor(?)` | A switch to an executor that is not proven | That there is no switch |
| `await [x method:block(invoke: thunk)]` then `swift_continuation_await(?)` | An Objective-C method imported as async: the send passes a completion block whose code is `thunk`, and the function suspends until the block resumes it | The result's name: it is read from the continuation's buffer |

## Coroutines (`_read`, `_modify`, `yield`)

| Mark | Says | Does not say |
|---|---|---|
| `yield &self.field` | An accessor's first half hands its caller the address of this field and suspends | That the function ends there: the caller resumes it |
| `yield ?` | The same, with the yielded value not proven | |
| `resume Type.property.modify(abort: false)` | A call to the second half of that accessor: it finishes the access. `abort: true` unwinds it without finishing | |
| `resume Type.property.yielding_mutate()` | The same for a `yielding` accessor, which takes no abort flag | |
| `… with unmangled suffix ".resume.0"` in a name | The second half itself, printed as its own function | |

## Blocks and closures

| Mark | Says | Does not say |
|---|---|---|
| `block(invoke: f)` | A block object whose code is `f` | What it captures |
| `b(recovered_args: [a, …])` | A call of the block `b`. The list is what the argument registers held after the block itself | That the block takes exactly those |
| `context[0x10]` | In a closure, the captured value at that offset of its context | The capture's name or type: neither is recorded in the image |
| `closure #1 (a, b, context[0x10])` | A call to a closure with these arguments | |
| `block_copy_helper(…)`, `block_destroy_helper(…)` | Calls to the helpers the compiler emits to copy and destroy a block's captures | |

## Header notes

Lines under a function's name, before its statements.

| Mark | Says |
|---|---|
| `// - (void)fetch:(long long)arg0 completion:(id /* block */)arg1;` | The Objective-C signature of this method, from its type encoding. `id /* block */` is an object the encoding marks as a block |
| `// replaces X  [dynamic replacement record]` | The image registers this function as the dynamic replacement for `X` |
| `// N symbols folded onto 0x… by identical code folding; none can be attributed`, then the symbols | Several functions with identical code share this address. The body is true of each; which one a caller meant is not known |
| `// reads at entry: x0, x1` | On a closure: before any call or branch the entry reads these argument registers without writing them first, and that is more of x0 to x7 than the name has parameters. A capture or the context arrives after the declared parameters and no name shows it. x8, the indirect result register, is listed and not counted (2027-01-01, 7a9e8bf5) | Which register is a capture, or its type. A closure without the line may still read one after its first call |

## Structure

| Mark | Says |
|---|---|
| `if (c) { … } else { … }`, `while`, `do { } while (c)`, `switch (?)` | Control flow rebuilt from the function's blocks. `if (?)` is a branch whose condition is not proven |
| `loc_<address>:`, `goto loc_<address>` | A label and a jump the structurer could not fold into a loop or an `if` |
| `break`, `continue` | Leaves or repeats the enclosing loop |

The flat view (`--pseudo`) lists statements in address order and prints no
branch structure, except a conditional branch out of the function. Read
`--structured` for which path a statement is on.

## Not written down yet

- Overflow checks in the flat view, which lists `trap()` at the trap
  block with no condition, and a multiply's check, which prints as its
  own `if`.
- A typed `throws(E)` function's exits beyond `throw` and
  `machine_return()`.
- The listing's annotation notes (`→ name`, `args(…)`, `self=…`, `cond: …`)
  and the JSON fields that carry them.
