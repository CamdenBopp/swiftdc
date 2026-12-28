# Forked dependencies

swiftdc builds against seven forks of its Mach-O and file-reading
dependencies. Each is pinned by revision in [Package.swift](../Package.swift),
which carries the full reasoning beside each pin; this is the list
[STABLE-1.0.md](STABLE-1.0.md) asks for, with what each fork changes and
its licence. Every fork lives under `github.com/CamdenBopp` on a
`swiftdc-interim/*` branch and goes back to an upstream version pin when
its changes ship there. `ForkListTests` holds this file to the revisions
in Package.swift.

All seven are MIT-licensed, as their upstreams are. Checked 2026-12-28
against the `LICENSE` file of each pinned checkout.

| Fork | Pinned revision | Upstream and base | Licence |
|---|---|---|---|
| MachOKit | `87e16e69ec43bb03b42a6b61481004ef4557db6f` | MxIris-Reverse-Engineering/MachOKit 0.55.102 (itself a fork of p-x9/MachOKit) | MIT, © 2023 p-x9 |
| MachOKitExtensions | `55f591047793b353a94d539142b381232c5d57d5` | MxIris-Reverse-Engineering/MachOKitExtensions 3.3.0 | MIT, © 2025 MxIris-Reverse-Engineering |
| MachOSwiftSection | `0833d0292273a23610232b66cc63439e2ffa9d13` | MxIris-Reverse-Engineering/MachOSwiftSection 0.26.0 | MIT, © 2025 MxIris-Reverse-Engineering |
| MachOObjCSection | `e55c0dbc863d74d56b2bf86b6603d7aabdded3e8` | MxIris-Reverse-Engineering/MachOObjCSection 0.8.208 (itself a fork of p-x9's) | MIT, © 2025 p-x9 |
| swift-binary-parse-support | `7334d3457d121ea9f629dee9694a36da88ca2df7` | p-x9/swift-binary-parse-support 0.3.0 | MIT, © 2026 p-x9 |
| swift-fileio | `a6ca6a863421bf4c418ccb794819a631bd0610ec` | p-x9/swift-fileio 0.16.1 | MIT, © 2025 p-x9 |
| swift-fileio-extra | `6ef740eac03748b6de54736e36ac71d7ffacf273` | p-x9/swift-fileio-extra 0.4.0 | MIT, © 2026 p-x9 |

## What each fork changes

**MachOKit** (branch `swiftdc-interim/0.55.102-hardened`)

- Fixup chains are read through the segment that starts at
  `segment_offset`, so a pointer's offset is a file offset in every image,
  and `fileOffset(of:)` refuses a target in zero fill.
- Reads of file bytes are unaligned.
- Six upstream p-x9 changes MxIris has not merged: bounded LEB128, trie
  and opcode reads (#358), the trap on a negative chained import addend
  (#357), two classic binding fixes (#354, #366), the chained pointer
  stride (#356) and the initializers their tests need (#352).

**MachOKitExtensions** (branch `swiftdc-interim/3.3.0-vm-relative`)

- `MachOSegmentMap`, the file-to-memory mapping the readers resolve
  through, and `address(forOffset:)` through the segment that holds the
  offset.
- Relative pointers are advanced in memory, not in the file.
- A zero-fill symbol is filed by its address. Reads are unaligned.

**MachOSwiftSection** (branch `swiftdc-interim/0.26.0-interface`, twelve
commits)

- A relative pointer's target is found through each end's own segment,
  and a target with no file bytes is an error. Upstream adds the delta to
  the file offset, which misreads an image whose segments have different
  slides.
- Reads are unaligned. `Swift.Float16` has a two-byte known layout.
- Five `interface` fixes: inferred attributes are marked, `let` and `var`
  are read from a global's section, a case or field count is printed
  where no record names them, a constrained existential prints as itself,
  and a vtable offset under a resilient superclass is called relative.
- A field descriptor or generic requirement of undefined kind is declined
  where upstream force-unwraps or traps.
- A function's value generic parameter prints with its `let` and type.
- The symbol-language registration entry point is public, which an
  optimized build otherwise strips and then fails to link.

**MachOObjCSection** (branch `swiftdc-interim/0.8.208-vm-relative`)

- A relative method list's fields are read through their segments. Reads
  are unaligned.
- Three upstream p-x9 fixes MxIris has not merged: a null relative method
  implementation reads as zero in a file and in a loaded image, and a
  protocol list pointer with the list-of-lists bit set is not read as a
  list.
- A list or element outside the file reads as empty or nil where upstream
  is `try!`, and a relative list of lists whose offsets name nothing is
  declined.
- The symbol-language registration entry point is public.
- It stays at 0.8.208: 0.8.209 declares a `TypeIndexing` target that
  collides with MachOSwiftSection 0.26.0's.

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
