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
| `instructions` | Each `address`, `text`, and where they apply `annotation`, `controlFlow`, `branchTarget`, `arguments`, `statement` |
| `blocks` | The control-flow graph: each block's `address` and `successors` |

`statement` is the pseudocode statement the flat view prints for that
instruction, in the notation of [NOTATION.md](NOTATION.md).

## Not in the JSON yet

- The typed facts the text views read (the callee, the receiver, whether
  a receiver is unplaced, a store that is not shown): only `annotation`
  and `statement` carry them, as text (F6 of STABLE-1.0.md).
- A function's count of stores not shown
  (`unexplained-store-note-not-in-json`, issues.md).
- `layout --at` prints text whether or not `--json` is given.
- `devices`, `apps` and `research` are experimental and unversioned.
