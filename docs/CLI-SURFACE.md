# The stable command-line surface

What [STABLE-1.0.md](STABLE-1.0.md) promises to keep after 1.0
(decision 2): subcommand names, documented options and exit codes. A 1.x
release may add a subcommand or an option. It does not remove or rename
one, and it does not change what an exit code means.
`CLISurfaceTests` pins this file's tables against the built binary: a
removed option fails it, and so does a new one that is not written down
here first.

This is a draft until 1.0 freezes it. Text output is stable in grammar,
not in bytes ([NOTATION.md](NOTATION.md)); the JSON schema is versioned
separately and is not frozen yet.

## Subcommands and options

Every subcommand also takes `--help` and `--version`.

| Subcommand | Options |
|---|---|
| `analyze` (the default) | `--arch` `--binary` `--cache` `--demangle` `--image` `--image-path` `--json` `--list-binaries` `--list-images` `--memory-budget` `--output` `--probe` `--probe-filter` `--probe-names` `--probe-summary` |
| `dump` | `--arch` `--binary` `--cache` `--demangle` `--image` `--image-path` `--json` `--list-binaries` `--list-images` `--output` `--sections` |
| `interface` | `--arch` `--binary` `--cache` `--enum-layout` `--field-offsets` `--image` `--image-path` `--list-binaries` `--list-images` `--member-addresses` `--opaque-return-types` `--output` `--show-c-imported-types` `--sort-by-offset` `--type-layout` `--vtable-offsets` |
| `objc` | `--arch` `--binary` `--cache` `--function` `--image` `--image-path` `--json` `--list-binaries` `--list-images` `--metadata-only` `--methods` `--output` `--pseudo` `--structured` |
| `disasm` | `--arch` `--binary` `--cache` `--cfg` `--demangle` `--function` `--image` `--image-path` `--json` `--list-binaries` `--list-images` `--memory-budget` `--output` `--probe` `--probe-filter` `--probe-names` `--probe-summary` `--pseudo` `--structured` |
| `xrefs` | `--arch` `--binary` `--cache` `--data` `--demangle` `--function` `--image` `--image-path` `--json` `--list-images` `--output` `--probe` `--probe-filter` `--probe-names` `--probe-summary` `--selector` `--string` `--unreferenced` |
| `layout` | `--arch` `--at` `--binary` `--bytes` `--cache` `--image` `--image-path` `--json` `--list-images` `--output` `--self-index` `--type` |
| `swift-version` | `--arch` `--binary` `--cache` `--image` `--image-path` `--json` `--list-binaries` `--list-images` `--output` |
| `audit` | `--arch` `--fail-on-findings` `--json` `--limit` |
| `lab` | `--arch` `--function` |
| `score` | `--allow-incomplete` `--oracle` `--output` `--raw-register` `--trace` `--width-flags` |

`devices`, `apps` and `research` ship as experimental and are outside
this promise.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | The command ran. A filter that matches nothing is a run, not a failure: the output says nothing matched |
| 1 | The command failed: the input could not be loaded or is not something this decodes, analysis failed, or a whole-image run was refused by the memory budget. The reason is on standard error. Also: `audit --fail-on-findings` with findings, and `score` with a mismatch |
| 2 | `audit`, `lab` or `score` could not run on its input. These three keep 1 for a result the caller asked to be told about |
| 3 | `score` ran and its evidence is incomplete, without `--allow-incomplete` |
| 64 | The command line is wrong: an unknown option, a missing argument, an invalid value |

A crash or a signal is never a documented outcome. Malformed input fails
with 1 or 2.

## Environment

| Variable | Meaning |
|---|---|
| `SWIFTDC_MEMORY_BUDGET_MB` | The memory budget for a whole-image run, in megabytes; 0 for no limit. `--memory-budget` outranks it |
| `SWIFTDC_SERIAL` | `1` analyses functions one at a time. Output is the same either way |
