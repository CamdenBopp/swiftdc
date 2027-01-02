# The JSON outputs

Every `--json` output is one JSON object with a `schema` field,
`swiftdc-<kind>/<major>` (decision 2 of [STABLE-1.0.md](STABLE-1.0.md)).
Within a major version a release only adds fields. Read the kind and the
major, and ignore a field you do not know. `JSONSchemaTests` runs each
command below and checks the schema and the fields named here.

This is a draft until 1.0 freezes it. Before 2026-12-27 nine of these
outputs were bare arrays and none but `score` carried a version.

Addresses are strings, `"0x…"`. A field marked optional is absent, not
null, when it does not apply, unless the table says null.

| Command | `schema` | Fields |
|---|---|---|
| `disasm --json` (with or without `--function`, `--cfg`) | `swiftdc-disasm/1` | `functions`: an array of functions (below) |
| `analyze --json` | `swiftdc-analyze/1` | `declarations`: strings; `objc`: strings; `functions`; `disassemblyError` (optional): why disassembly failed, never an empty `functions` alone |
| `dump --json` | `swiftdc-dump/1` | `declarations`: one string a declaration block |
| `objc --json` | `swiftdc-objc/1` | `headers`: strings; `methods` (with `--methods`, `--function`, `--pseudo` or `--structured`): functions |
| `layout --json` | `swiftdc-layout/1` | `types`: each `type`, `instanceSize` (null when not trusted), `trustedOffsetLimit`, `trustLimitReason`, `fields` (`offset`, `bytes`, `name`, `type`), or `type` and `unnamedStorage` |
| `layout --self-index --json` | `swiftdc-layout-self-index/1` | `bindings`: each `address`, `selfType`, `kind`, `isInstance`, `source` |
| `xrefs --function … --json` | `swiftdc-xrefs/1` | `functions`: each `address`, `name`, `callers`, `callees` (`site`, `function`, `tailCall`, `selfDispatch`) |
| `xrefs --unreferenced --json` | `swiftdc-xrefs-unreferenced/1` | `functions`: each `address`, `name` |
| `xrefs --data … --json` | `swiftdc-xrefs-data/1` | `symbols`: each `address`, `name`, `symbol` and its sites by kind |
| `xrefs --selector … --json` | `swiftdc-xrefs-selector/1` | `selector`, `referenced`, `selrefs`, `stubs`, `sends`, `loads` |
| `xrefs --string … --json` | `swiftdc-xrefs-string/1` | `strings`: each `address`, `section`, `text` and its sites by kind |
| `swift-version --json` | `swiftdc-swift-version/1` | `confidence`, `summary`, `evidence`, `context`, `hasSwiftMetadata`, `swiftSections`, and where known `producingVersion`, `versionSource`, `abiGeneration`, `buildToolSwift`, `platform`, `minOS`, `sdk` |
| `audit --json` | `swiftdc-audit/1` | `analysed`, `functions`, `calls`, `stores`, `unexplained`, `findings` (`address`, `function`, `operation`, `reason`) |
| `score` | `swiftdc-score/1` | its report (`mode`, `counts`, `cases`, `evaluated`, `agreement`, `coverage`, `results`) |

## A function

| Field | Meaning |
|---|---|
| `name`, `symbol`, `address` | The printed name, the raw symbol, the start address |
| `source` | How the name and boundary were recovered: `symbol`, `metadata`, `objc-metadata`, `address`, `folded-symbols` or `async-funclet` |
| `objectiveC` (optional) | For an Objective-C IMP: `owner`, `class`, `category`, `selector`, `kind`, `typeEncoding`, `signature` |
| `async` (optional) | Its place in an async function's funclet chain |
| `replaces` (optional) | The declaration this function dynamically replaces |
| `unexplainedStores` (optional) | How many of its stores the pseudocode views do not show and no rule explains hiding: the count their note gives. Absent for none |
| `analysisStoppedAt` (optional) | The bound at which the value tracer gave up on the function (`fixpoint cap`, `state budget`): nothing in it was analysed |
| `instructions` | Each `address`, `text`, and where they apply `annotation`, `controlFlow`, `branchTarget`, `arguments`, `statement`, and the facts below |
| `blocks` | The control-flow graph: each block's `address` and `successors` |

`statement` is the pseudocode statement the flat view prints for that
instruction, in the notation of [NOTATION.md](NOTATION.md).

`branchTarget` is the address a call or branch is proven to reach. A
`virtual` call (NOTATION.md: a vtable slot of a receiver that is not the
function's own `self`) has none: its `callee` names the declared method,
and the code reached is that method or an override (2027-01-02). Before,
it carried the declared implementation's address.

The facts the text views read are fields of an instruction too, each
absent where it does not apply:

| Field | Meaning |
|---|---|
| `callee` | For a call, or a branch to a named function: its printed name |
| `receiver` | The receiver a layout placed for the call, as the views print it |
| `receiverUnplaced` | `true` for a call to an instance member whose receiver no layout placed: the views print `self: ?` |
| `condition` | For a conditional branch whose comparison was rebuilt: the comparison, true when the branch is taken |
| `storeUnexplained` | `true` for a store the pseudocode views show nothing for and no rule explains hiding |

## Not in the JSON yet

- The other typed facts (an exit and its value, a binding, the loop
  notes, a field read): only `annotation` and `statement` carry them, as
  text.
- `layout --at` prints text only. With `--json` it is refused as a usage error (exit 64).
- `devices`, `apps` and `research` are experimental and unversioned.
