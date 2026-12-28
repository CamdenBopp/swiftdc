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
| `…` in an argument list (`ext(…)`) | The callee takes arguments; how many and which is not proven | That it takes none |
| `self: ?` | The callee is an instance member, so the call has a receiver, and it is not proven (2026-12-27, `receiverIsUnplaced`) | Where the receiver is passed |
| `// N stores not shown and not explained (see swiftdc audit)` | The function has N stores to memory that the view prints nothing for and no rule explains hiding. `swiftdc audit` lists each by address (2026-12-27) | That the stores are dead, or that the count covers stores hidden by a named rule |
| `// value analysis stopped at its fixpoint cap: …` (or `state budget`) | The value tracer gave up on this function at one of its bounds and claims nothing: no value, argument or condition below is recovered (2026-12-27) | That the function is malformed. It is large |
| `// carried between passes, updates not shown: x19, x21` | In the structured view, before a loop: these registers hold a value from one pass to the next and are written in the loop, and the loop's text shows no update of any register (2026-12-27) | What the updates are, or that a loop without the line shows every update |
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
| `return // x0 = ?` | The same, with x0 unknown: after a call or a tail call to a callee that may return a value, whatever it leaves there (2026-12-28 for `bl callee; ret`) | That the function returns a value: a `void` function ending in such a call reads the same |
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
| `let r0 = callee(…)` | The result is bound once and read by name below, so the call is not spelled at every use |
| `return callee(…)` | A tail call whose result is proven to be the function's |
| `callee(…)` then `return ?` or `return // x0 = ?` | A tail call whose result is not proven to be the function's: the value is declined, the call is not printed as the returned expression |
| `if (c) { callee(…) … }` at a conditional branch out of the function | The taken path tail-calls `callee`. `goto 0x…` in its place is a jump to an address with no name (2026-12-27) |
| `[receiver selector:arg]`, `[super selector]` | An Objective-C send |
| `OUTLINED_FUNCTION_N(…)` | A call to a fragment the compiler outlined; its effect is the fragment's body |
| `sub_<address>` | A function with no name in the image |

Runtime bookkeeping (retain and release, metadata accessors, stack probes)
is hidden by named rules; `swiftdc audit` counts each rule.

## Values and operators

| Mark | Says |
|---|---|
| `arg0`, `arg1`, … | The function's parameters, in source order |
| `self`, `self.field`, `self->_ivar` | The receiver and its stored properties or ivars, named from metadata |
| `local_<hex>` | A slot of the function's frame, by offset |
| `mem64[address] = value` | A store of that width to that address, shown raw because no field or variable is proven for it |
| `&result` | The address the caller passed for an indirect result |
| `x8`, `w9` and other register names | The register's value at that point, not followed to its source. Two tests of one register name can test different values when the register is written between them and the write is not printed |
| `<`, `>=` and friends | Signed comparison |
| `<ᵁ`, `>ᵁ`, `>=ᵁ`, `<=ᵁ` | Unsigned comparison |
| `>>ˢ`, `>>ᵁ` | Arithmetic and logical right shift |
| `bit N of x set`, `bit N of x clear` | A single-bit test |
| `+`, `-`, `*` | Two's-complement arithmetic. By itself it says nothing about overflow checking |
| `// traps on overflow: (a + b)`, `// traps on unsigned overflow: (a - b)` | In the structured view: the operation named is overflow-checked and traps when it overflows. The check's own `if … trap()` is folded into this line (2026-12-27). With no operation after the colon the operands were not spelled |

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
- Async notation (`await`, executor hops, continuations), coroutine
  notation beyond `yield`, and block and closure-context notation
  (`block(invoke: …)`, `context[0x10]`).
- The header notes other than the store count (the Objective-C signature
  line, the async chain line, dynamic replacement, folded symbols).
- The listing's annotation notes (`→ name`, `args(…)`, `self=…`, `cond: …`)
  and the JSON fields that carry them.
