# Forked dependencies

swiftdc builds against five forks of its Mach-O and file-reading
dependencies. Each is pinned by revision in [Package.swift](../Package.swift),
which carries the full reasoning beside each pin; this is the list
[STABLE-1.0.md](STABLE-1.0.md) asks for, with what each fork changes and
its licence. Every fork lives under `github.com/CamdenBopp` on a
`swiftdc-interim/*` branch and goes back to an upstream version pin when
its changes ship there. `ForkListTests` holds this file to the revisions
in Package.swift.

All five are MIT-licensed, as their upstreams are. Checked 2026-12-29
against the `LICENSE` file of each pinned checkout.

| Fork | Pinned revision | Upstream and base | Licence |
|---|---|---|---|
| MachOKitExtensions | `1f719a0365fa9bf5b3bef203b4de5043ad485c52` | MxIris-Reverse-Engineering/MachOKitExtensions 3.13.0 | MIT, © 2025 MxIris-Reverse-Engineering |
| MachOSwiftSection | `fcd59bd0c972387e43c948d65c4d0e501f6e5695` | MxIris-Reverse-Engineering/MachOSwiftSection 0.30.0 | MIT, © 2025 MxIris-Reverse-Engineering |
| swift-binary-parse-support | `7334d3457d121ea9f629dee9694a36da88ca2df7` | p-x9/swift-binary-parse-support 0.3.0 | MIT, © 2026 p-x9 |
| swift-fileio | `a6ca6a863421bf4c418ccb794819a631bd0610ec` | p-x9/swift-fileio 0.16.1 | MIT, © 2025 p-x9 |
| swift-fileio-extra | `6ef740eac03748b6de54736e36ac71d7ffacf273` | p-x9/swift-fileio-extra 0.4.0 | MIT, © 2026 p-x9 |

## What each fork changes

**MachOKitExtensions** (branch `swiftdc-interim/3.13.0-zero-fill`, one
commit)

- A relative pointer or an address that leads into zero-filled memory, or
  into no stored segment, answers an offset past any file, so a read
  there throws. Upstream answers the file offset plus the delta, which
  names the bytes of whatever segment the file holds next.

**MachOSwiftSection** (branch `swiftdc-interim/0.30.0-interface`, seven
commits)

- `Swift.Float16` has a two-byte known layout.
- Four `interface` fixes: inferred attributes are marked and a wrapper is
  recovered only from its backing initializer, `let` and `var` are read
  from a global's section, a case or field count is printed where no
  record names them, and a constrained existential prints as itself.
- A generic requirement of undefined kind is read without throwing.
- A function's value generic parameter prints with its `let` and type.

## Returned to upstream on 2026-12-29

MachOKit is upstream 0.57.100 and MachOObjCSection upstream 0.10.109,
both by version. What their forks carried, and where it went:

- Fixup chains and relative pointers through segments, and relative
  method lists through memory: upstream reads them in memory now. A
  chained fixup's offset is a memory offset there, and
  `ChainedFixupSlots.swift` converts it. `Tools/lief-check.py` compares
  the segments, symbols, binds and rebases swiftdc reads with LIEF's.
- The memo of a standalone file having no dyld cache: upstream does not
  open a standalone file as a cache.
- The bounded LEB128, trie and opcode reads, the negative import addend,
  the classic binding fixes and the chained pointer stride: upstream has
  each (`git cherry` against 0.57.100).
- A relative list of lists whose offsets name nothing: upstream checks
  the sum.
- Unaligned reads: upstream MachOKit still uses aligned `load(as:)` in
  `FileHandle+.swift` and `ThreadCommand.swift`, and MachOObjCSection in
  one ivar read. The file reads load from the start of a fresh buffer.
  An optimized ThreadSanitizer build ran six commands on eight inputs
  (2026-12-29, 48 runs): all exit 0, no race, no misaligned load, each
  output byte-identical to the plain release build's.

**swift-binary-parse-support**, **swift-fileio**, **swift-fileio-extra**
(branches `swiftdc-interim/unaligned-loads`,
`swiftdc-interim/0.16.1-unaligned-loads`,
`swiftdc-interim/0.4.0-unaligned-loads`)

- Reads of file bytes use `loadUnaligned`. With the aligned `load(as:)` a
  ThreadSanitizer build trapped on its first read of any input.

## Not forked by this project

Capstone 6 builds from source through
`MxIris-Reverse-Engineering/capstone`, their SwiftPM packaging of
Capstone, pinned by version. swift-semantic-string, swift-demangling and
swift-objc-dump are upstream MxIris packages pinned by version, and
swift-argument-parser is Apple's and swift-dependencies is Point-Free's, both by version. [Package.resolved](../Package.resolved)
records the exact revision of every dependency, these included.
