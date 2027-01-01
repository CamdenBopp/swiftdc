# Changelog

swiftdc follows semantic versioning from 1.0.0. The CLI and the JSON
schema are the stable surface; [docs/STABLE-1.0.md](docs/STABLE-1.0.md)
says what that covers. A fix that turns a wrong render into a decline
is a patch release, even though the text changes.

## 1.0.0 (not released)

This is a draft. It is finished when the checklist in section 9 of
[docs/STABLE-1.0.md](docs/STABLE-1.0.md) passes and the release is
tagged. The first tagged release is source only; signed and notarized
binaries may follow.

### What 1.0 promises

1. Nothing shown is false. Every rendered value, callee, argument,
   condition, field name and return is provable from the binary.
   Anything else prints `?` or stays raw.
2. Nothing is silently missing. Where swiftdc omits or cannot analyse
   something, the text says so at that place.
3. Same input, same output, across processes, runs and core counts.
4. Bad input fails as an error: no trap, no hang, no unbounded memory.

It does not promise complete or pleasant output. A body full of `?`
keeps the promise. A body with one invented argument breaks it.

### Stable from this release

- The subcommands, their documented options and the exit codes:
  [docs/CLI-SURFACE.md](docs/CLI-SURFACE.md). `CLISurfaceTests` pins
  them.
- The JSON output. Every `--json` document carries a `schema` field,
  and a 1.x release only adds to it:
  [docs/JSON-SCHEMA.md](docs/JSON-SCHEMA.md).
- The meaning of every mark in the text views (`?`, `…`,
  `return // x0 = ?`, `mem64[…]`, the `//` notes):
  [docs/NOTATION.md](docs/NOTATION.md). A later release may render
  more. It may not change what a mark means. The bytes of a text view
  are not stable.
- `swiftdc --version` prints the version and the source revision.

### Not stable

- The `SwiftDecompilerCore` library API.
- `devices`, `apps` and `research`, which ship as experimental.

### Scope

- Swift and Objective-C code in arm64 Mach-O: thin and fat binaries,
  `.app`, `.framework`, `.ipa`, and images in the dyld shared cache, at
  `-Onone`, `-O` and `-Osize`.
- C functions inside such an image are held to promise 1 and not to
  completeness.
- Go, C++ beyond what declines honestly, x86_64 and arm64_32 code
  analysis, encrypted images and relocatable objects are out of scope.
  An encrypted image or a relocatable object is refused with an error.

### Requirements

- Apple Silicon, macOS 15 or later, Swift 6.4 or later to build.
- Five dependencies are pinned by revision to forks:
  [docs/FORKS.md](docs/FORKS.md) lists each fork's change and its
  upstream status.

### Known limits

Section 11 of [docs/STABLE-1.0.md](docs/STABLE-1.0.md) lists what 1.0
leaves out on purpose. The ones a reader meets first:

- A stripped free function, closure or specialization has no name
  unless a record in the binary names it.
- A value carried across an `await`, and a raw stack slot read at an
  exit, print `?`.
- No local variable names, source-level types or recompilable output.

What is open and what has landed:
[docs/issues.md](docs/issues.md) and [docs/fixed.md](docs/fixed.md).
