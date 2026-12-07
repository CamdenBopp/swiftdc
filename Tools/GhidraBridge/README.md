# swiftdc-ghidra

Runs Ghidra from Swift and writes swiftdc's analysis into it, so Ghidra's
output improves without a line of Java. Ghidra runs headless in the same
process, in a JVM started through
[swift-java](https://github.com/swiftlang/swift-java). Its API is declared
in Swift in `Sources/GhidraKit/Ghidra.swift` and called through JNI.

It is a separate package so the decompiler never depends on swift-java or
a JDK.

## Build

Ghidra 12.2 needs JDK 21 or newer. swift-java finds the JDK through
`JAVA_HOME`:

```bash
JAVA_HOME=$(brew --prefix openjdk@25)/libexec/openjdk.jdk/Contents/Home swift build --package-path Tools/GhidraBridge
```

The first build compiles swiftdc and its dependencies into
`Tools/GhidraBridge/.build` (about 3 minutes). The package names
swiftdc's interim forks itself, because a dependency's own pins do not
reach the package that uses it. `Package.resolved` must match the root
one, and this check prints the packages that differ (none, when they
agree):

```bash
python3 -c "import json; r=lambda f:{p['identity']:p['state'].get('revision') for p in json.load(open(f))['pins']}; a,b=r('Package.resolved'),r('Tools/GhidraBridge/Package.resolved'); print([k for k in a if a[k]!=b.get(k)])"
```

## Use

```bash
Tools/GhidraBridge/.build/debug/swiftdc-ghidra <binary> [-f <name>] [--project <dir>] [--quiet]
```

It imports the binary, runs Ghidra's auto-analysis, writes swiftdc's
facts in one transaction, and prints Ghidra's C for each function. A
count goes to stderr:

```
swiftdc-ghidra: commented 50, renamed 15, swiftdc-only 0, Ghidra-only 12
```

The facts it writes:

- **Plate comment.** Each function swiftdc also found gets swiftdc's
  structured render as its plate comment. Ghidra's decompiler prints that
  comment above its C.
- **Name.** A function whose name Ghidra made up (symbol source DEFAULT:
  a `FUN_…`, or a thunk shown under its target's name) takes swiftdc's
  name, marked IMPORTED. A name from a symbol or from Ghidra's own
  analysis is never replaced, and swiftdc's `sub_…` placeholders are
  never written.

Functions are matched only by identical entry address. `swiftdc-only`
counts functions Ghidra has nothing at; `Ghidra-only` counts the reverse,
mostly import stubs.

Options:

- `--plain` skips swiftdc and prints Ghidra's own output, for comparison.
- `--project <dir>` keeps the Ghidra project there and saves the
  annotated program into it. The Ghidra GUI can open it.
- `--reopen --project <dir> <binary>` decompiles the saved program as
  saved, with no import, analysis or new facts.
- `GHIDRA_INSTALL_DIR` or `--ghidra` points at a Ghidra other than
  Homebrew's.

## Measured (2026-12-07)

| Input | Result |
|---|---|
| `libTupleBuffer.dylib`, whole image | 14 commented, 0 renamed (every function has a symbol); 8.6 s, 389 MB peak footprint |
| `abi-source-oracle`, `strip`ped | 50 commented, 15 renamed. All 15 match the unstripped symbol table, except that 0xa60 reads `ABIRef.init` from its method descriptor where the symbol says `__allocating_init(Swift.Int)` |

Before the thunk rule, the two value-witness thunks at 0xe04 and 0xe08
showed their target's new name, `…ABITwoWords`. They are ABIVec2's
witnesses, and swiftdc names them that way.

## Adding an API

Check the Java signature with `javap` against the jar in Ghidra's
install. Then declare it in `Ghidra.swift`: `@JavaClass` for a class,
`@JavaInterface` for an interface, `@JavaMethod` for instance methods,
and an `extension JavaClass<…>` with `@JavaStaticMethod` or
`@JavaStaticField` for statics. Mark a method `throws` when the Java
method can throw. If it is not marked and Java throws, the process traps.

Only `Utility.jar` is on the JVM's classpath.
`GhidraLauncher.initializeGhidraEnvironment()` adds every module jar to
`GhidraClassLoader`, so it runs before any other Ghidra class is touched.
A JNI environment belongs to one thread, so keep every Ghidra call after
the last `await`.
