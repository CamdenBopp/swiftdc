// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "swiftdc",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .library(name: "SwiftDecompilerCore", targets: ["SwiftDecompilerCore"]),
        .library(name: "MobileDevice", targets: ["MobileDevice"]),
        .executable(name: "swiftdc", targets: ["swiftdc"]),
    ],
    dependencies: [
        // Pinned to 0.26.0 (was 0.24.0, 0.22.0, 0.19.0, 0.12.0). Each bump followed
        // swiftdc's own priority ladder, so upstream's fixes are our fixes:
        //   Soundness. 0.16.0 closed four silent wrong-result paths (opaque types
        //   printing illegal Swift, a multi-payload enum cache falling back to a
        //   wrong layout, reference-storage fields sized a word too narrow, first-hit
        //   dyld-cache image matches). 0.19.0 attributes a class vtable slot by its
        //   own method-descriptor symbol (SwiftUICore's `Symbol not found` count
        //   went 358 to 0). 0.21.0 names a type declared in another module's
        //   extension through the extended type, and builds class vtable members
        //   from their method descriptors, so a main executable's vtable slots are
        //   named. 0.22.0 reads an optional-returning accessor at the field's own
        //   width and lays out Swift 6.4's raw-layout and Builtin.Borrow storage.
        //   0.24.0 prints a protocol requirement's generic right-hand side as
        //   itself (0.22 printed `Element == Self.Payload` for `== Event<Payload>`,
        //   libProtocolRHS), and with MachOObjCSection 0.8.205 reads cache
        //   images' bare-colon Swift selectors (`enumerateRangesIn::`, printed
        //   `enumerateRangesIn:` before).
        //   Completeness. 0.23.0 names a local type by its declaring function when
        //   the binary records it (Apple's cache images), and the ObjC properties
        //   and protocols of cache classes, which 0.22 dropped. 0.16.0 makes legacy LC_DYLD_INFO binaries parse at all;
        //   0.21.0 prints `@objc(Name)` on classes renamed for the ObjC runtime
        //   and recovers their field offsets; 0.22.0 reads the ObjC classes a
        //   simulator runtime binds to itself.
        //   Memory/perf. 0.16.0's NodeStore migration cut steady-state memory from
        //   842 MB to 262 MB across five system images; 0.22.0 opens the system
        //   dyld cache once per process and builds each sub-cache once.
        // Exact-pinned, matching this project's reproducibility intent. Bumping it is
        // a deliberate change, not a floating one: 0.20.0 brought swift-capstone
        // (Capstone 6 built from source) into the graph, which is why swiftdc's own
        // decoder links the same `capstone` package below rather than Homebrew's
        // libcapstone 5; 0.22.0 raised the swift-demangling floor to 0.7.1 and
        // MachOKit's to 0.54.101 (see below). 0.24.0 moves to swift-capstone 7.0.0,
        // a rewrite of the Swift wrapper only: the C library under it is still
        // Capstone 6 (6.0.101), whose changes are an x86/Alpha fix, CS_OPT_OFF
        // clearing detail, and cs_disasm_iter flags, none of which swiftdc's
        // cs_disasm decoder reaches (listing and JSON of 192 fixtures:
        // byte-identical). 0.26.0 moves the reading layer into MachOKitExtensions
        // 3.x (readers take a `ReadingContext`, `machO.context`), makes a
        // method's and a requirement's kind optional, which swiftdc declines
        // on, and takes swift-demangling 0.7.4.
        // INTERIM FORK: 0.26.0 plus twelve commits, branch
        // swiftdc-interim/0.26.0-interface. A relative pointer's delta counts
        // in memory, so the file context goes file offset -> address -> file
        // offset through each end's own segment, and a target with no file
        // bytes reads as an error; upstream adds the delta to the file offset,
        // which misreads any image whose segments lie at different slides.
        // Unaligned reads of file bytes. A two-byte entry for `Swift.Float16`
        // in the known-layout table. Five `interface` commits: inferred
        // attributes marked and a wrapper recovered only from its backing
        // initializer, `let`/`var` read off a global's section, a case or
        // field count where no record names them, a constrained existential
        // printed as itself, and a vtable offset under a resilient superclass
        // called relative. And the symbol-language registration entry point
        // made public, which an optimized build otherwise strips and fails to
        // link. A field descriptor of undefined kind reads as `.unknown`
        // where upstream force-unwraps it, and a generic requirement, layout
        // or value parameter of undefined kind is declined where upstream
        // traps. A function's value generic parameter prints with its
        // `let` and type, where upstream printed `func vn<A>` for `vn<let A:
        // Int>`. The `@objc` thunk commit the 0.24.0 fork carried is upstream
        // in 0.26.0. Return to an upstream version pin once these ship there;
        // see docs/PRODUCTION-READINESS.md.
        .package(
            url: "https://github.com/CamdenBopp/MachOSwiftSection",
            revision: "0833d0292273a23610232b66cc63439e2ffa9d13"
        ),
        // INTERIM FORK: upstream 3.3.0 plus `MachOSegmentMap`, branch
        // swiftdc-interim/3.3.0-vm-relative. The file-to-memory mapping everything
        // above it resolves through, `address(forOffset:)` through the segment
        // holding the offset, relative pointers advanced through memory in the
        // file context (3.x owns the reading layer MachOSwiftSection used to
        // carry), a zero-fill symbol filed by its address, and unaligned reads. Declared so this revision overrides the transitive
        // one, and because SwiftDecompilerCore reads the map itself.
        .package(
            url: "https://github.com/CamdenBopp/MachOKitExtensions.git",
            revision: "55f591047793b353a94d539142b381232c5d57d5"
        ),
        // MachOKit is the Mach-O container parser MachOSwiftSection is built on.
        // It is NOT re-exported, so we depend on the same identity directly to name
        // `MachOFile` / `loadFromFile` without a package-identity conflict.
        //
        // INTERIM FORK: upstream 0.55.100 plus two changes. Fixup chains are read
        // through the segment that starts at `segment_offset`, an offset in
        // memory, so `pointer.offset` is a file offset in every image, and
        // `fileOffset(of:)` takes a rebase target and refuses zero fill. And a
        // memoized negative
        // result of `MachOFile.cache` (as 4c4738f was on 0.54.101 and 07d7633 on
        // 0.52.102; upstream MxIris-Reverse-Engineering/MachOKit#1 closed
        // unmerged). Without it a standalone binary re-opens and maps itself as
        // a would-be dyld cache on every `cache` access, which the class dumper
        // makes once per relative pointer. Memoized on 0.54.101: layout 69.9s ->
        // 4.4s, dump 168s -> 77s, interface 240s -> 74s. The 64-bit fat header
        // fix the old fork cherry-picked (p-x9 #340) is upstream in 0.55.0,
        // line for line, and FatArch64Tests passes on it.
        // Branch swiftdc-interim/0.55.102-hardened: MxIris 0.55.102, whose own
        // fix (a standalone file is given no dyld cache) replaces the memo
        // this fork carried, with the segment-relative fixups and unaligned
        // loads on top, and five upstream p-x9 changes MxIris has not merged:
        // bounded LEB128, trie and opcode reads (#358), the trap on a negative
        // chained import addend (#357), two classic binding fixes (#354,
        // #366), the chained pointer stride (#356) and the initializers their
        // tests need (#352).
        // As the root package this revision overrides the transitive range;
        // return to an upstream version pin once MxIris carries these and the
        // segment-relative reads.
        .package(
            url: "https://github.com/CamdenBopp/MachOKit.git",
            revision: "87e16e69ec43bb03b42a6b61481004ef4557db6f"
        ),
        // `Semantic` provides SemanticString, the return type of SwiftDump's
        // `.dump(...)`. Moves in lockstep with MachOSwiftSection: 0.15.0 raised its
        // floor to 0.3.0 (the transformer modules were re-homed across the two
        // packages), so a lower pin here fails resolution outright. `from:` rather
        // than `exact:` because MachOObjCSection also depends on it directly and two
        // exact pins on one package deadlock.
        .package(
            url: "https://github.com/MxIris-Reverse-Engineering/swift-semantic-string",
            from: "0.3.0"
        ),
        // Declared directly so our core can use the `Demangling` product for symbol
        // annotation (Disassembler's `demangleAsNode` + `Node.print(using:)`).
        // Bounded below 0.8.0 (MachOSwiftSection 0.26.0 resolves 0.7.4): the
        // 0.5.0 reshape of `NodePrinterTarget` (autoclosure witnesses, no default
        // implementations, `Node` no longer `Codable`) makes an open upper bound
        // unsafe. This is the pin that made a blind `swift package update` dangerous
        // while MachOSwiftSection stayed at 0.12.0; both move together now.
        .package(
            url: "https://github.com/MxIris-Reverse-Engineering/swift-demangling",
            "0.7.2" ..< "0.8.0"
        ),
        // Objective-C runtime metadata (classes/protocols/categories) for real
        // Swift+ObjC app binaries. Same fork URLs MachOSwiftSection resolves to,
        // so there's no package-identity conflict. ObjCDump renders the
        // `@interface … @end` headers (with decoded type encodings). Exact:
        // 0.8.201 and later require MachOKit 0.55.100, and a `from:` range
        // resolved to 0.8.200, which lacks the selector, signed-IMP and
        // relative-method-list fixes.
        // INTERIM FORK of 0.8.208, branch swiftdc-interim/0.8.208-vm-relative
        // (0.8.209 declares a `TypeIndexing` target that collides with
        // MachOSwiftSection 0.26.0's):
        // a relative method list's fields through their segments, unaligned
        // loads, and three upstream p-x9 fixes MxIris has not merged: a null
        // relative method implementation reads as zero, in a file and in a
        // loaded image, and a protocol's list pointer with the list-of-lists
        // bit set is not read as a list. A list or element outside the file
        // reads as empty or nil where upstream is `try!`, and a relative list
        // of lists whose offsets name nothing is declined. Its symbol-language registration
        // entry point is public, as in the MachOSwiftSection fork. An exact pin would be the upstream
        // one; see the note above on why it is not.
        .package(
            url: "https://github.com/CamdenBopp/MachOObjCSection.git",
            revision: "e55c0dbc863d74d56b2bf86b6603d7aabdded3e8"
        ),
        // INTERIM FORKS of p-x9's binary-parsing and file packages: their reads
        // of file bytes use loadUnaligned. swift-binary-parse-support is 0.3.0,
        // branch swiftdc-interim/unaligned-loads; swift-fileio is 0.16.1 and
        // swift-fileio-extra 0.4.0, branches
        // swiftdc-interim/0.16.1-unaligned-loads and
        // swiftdc-interim/0.4.0-unaligned-loads. 0.4.0's sized string read
        // stops at the end of its range and returns nil where 0.2.2 was a
        // `try!`; 0.16.1 throws on a size that does not fit Int. With aligned `load(as:)` a ThreadSanitizer
        // build trapped on its first read of any input. Declared here so these
        // identities resolve to the forks; return each to upstream when the
        // change ships there. The three Mach-O forks above carry the same change.
        .package(
            url: "https://github.com/CamdenBopp/swift-binary-parse-support.git",
            revision: "7334d3457d121ea9f629dee9694a36da88ca2df7"
        ),
        .package(
            url: "https://github.com/CamdenBopp/swift-fileio.git",
            revision: "a6ca6a863421bf4c418ccb794819a631bd0610ec"
        ),
        .package(
            url: "https://github.com/CamdenBopp/swift-fileio-extra.git",
            revision: "6ef740eac03748b6de54736e36ac71d7ffacf273"
        ),
        .package(
            url: "https://github.com/MxIris-Reverse-Engineering/swift-objc-dump",
            from: "0.8.101"
        ),
        // Capstone 6, compiled from source by MxIris's SwiftPM packaging of
        // capstone. This is the same package MachOSwiftSection 0.20+ links through
        // swift-capstone (SwiftDump -> SwiftThunkAnalysis -> Capstone), so the
        // in-process ARM64 decoder uses the one copy the process already carries.
        // It replaced the Homebrew libcapstone 5 system library: two Capstones in
        // one module graph fail to compile (both clang modules define `cs_insn`),
        // and would otherwise link one C symbol table against the other's headers.
        // Only the AARCH64 backend is enabled, matching MachOSwiftSection's trait.
        .package(
            url: "https://github.com/MxIris-Reverse-Engineering/capstone",
            // 6.0.102 is the first to decode `tchangef`, `tchangeb`, `tenter`
            // and `texit` (macOS 27's dyld and libobjc). An older one skips
            // the word, and the decoder carries on with no instruction there.
            from: "6.0.102",
            traits: [.trait(name: "AARCH64")]
        ),
        .package(
            url: "https://github.com/apple/swift-argument-parser",
            from: "1.5.0"
        ),
        // BitCollections.BitSet for the structurer's post-dominator sets.
        // Already in the graph through MachOSwiftSection.
        .package(
            url: "https://github.com/apple/swift-collections",
            from: "1.3.0"
        ),
        // Test-only. Lets the test target import `Dependencies` and pre-seed
        // `\.symbolIndexStore` into DependencyValues storage, which makes
        // swift-dependencies return it without building the per-test cache key
        // that segfaults under swift-testing on this toolchain (see SmokeTests).
        // Already resolved transitively via MachOSwiftSection.
        .package(
            url: "https://github.com/pointfreeco/swift-dependencies",
            from: "1.9.0"
        ),
    ],
    targets: [
        // Homebrew-installed OpenSSL (`brew install openssl@3`), surfaced via its
        // pkg-config file.
        //
        // Needed because lockdown upgrades a live plaintext socket to TLS
        // mid-stream, presenting a client certificate that exists only as a
        // detached PEM cert+key in the usbmux pair record. Network.framework
        // can't upgrade an existing connection, and SecureTransport needs a
        // `SecIdentity`, which can't be built from a detached cert+key without
        // a keychain round-trip or private API. OpenSSL's SSL_set_fd takes the
        // fd directly — the approach libimobiledevice uses.
        .systemLibrary(
            name: "COpenSSL",
            pkgConfig: "openssl",
            providers: [.brew(["openssl@3"])]
        ),
        // usbmux / lockdown / installation_proxy: talking to physical iOS
        // devices. Deliberately separate from SwiftDecompilerCore so the
        // decompiler itself stays free of an OpenSSL dependency.
        .target(
            name: "MobileDevice",
            dependencies: ["COpenSSL"]
        ),
        .target(
            name: "SwiftDecompilerCore",
            dependencies: [
                .product(name: "Ccapstone", package: "capstone"),
                .product(name: "MachOKit", package: "MachOKit"),
                .product(name: "MachOKitExtensions", package: "MachOKitExtensions"),
                .product(name: "MachOSwiftSection", package: "MachOSwiftSection"),
                .product(name: "SwiftDump", package: "MachOSwiftSection"),
                // 0.12.0 modularized MachOSwiftSection; the render configuration
                // moved out of SwiftDump into its own module, which SwiftDump
                // depends on but does not re-export.
                .product(name: "SwiftDeclarationRendering", package: "MachOSwiftSection"),
                // Full Swift-interface reconstruction (`.swiftinterface`-style),
                // higher fidelity than SwiftDump's declaration listing.
                .product(name: "SwiftInterface", package: "MachOSwiftSection"),
                // Static type layout: stored-property names, types, and byte
                // OFFSETS, computed offline from metadata. This is what turns
                // `ldr x8, [x0, #0x10]` into `self.name`, and it is the one
                // capability Ghidra structurally cannot have. 100% public API —
                // no SPI, no `package` walls.
                .product(name: "SwiftLayout", package: "MachOSwiftSection"),
                // Payload-enum case projection: `StaticLayoutCalculator`
                // (SwiftLayout) returns an `EnumLayoutCalculator.LayoutResult`
                // whose `EnumCaseProjection` type is vended here. Used to name a
                // returned/compared payload-enum *empty* case ONLY when its byte
                // pattern is statically resolved (`.exactBytes`) — the
                // extra-inhabitant-dependent cases stay declined, since only the
                // in-process runtime projector can resolve those.
                .product(name: "SwiftInspection", package: "MachOSwiftSection"),
                .product(name: "Semantic", package: "swift-semantic-string"),
                .product(name: "Demangling", package: "swift-demangling"),
                .product(name: "BitCollections", package: "swift-collections"),
                .product(name: "MachOObjCSection", package: "MachOObjCSection"),
                .product(name: "ObjCDump", package: "swift-objc-dump"),
            ]
        ),
        .executableTarget(
            name: "swiftdc",
            dependencies: [
                "SwiftDecompilerCore",
                "MobileDevice",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            // `swiftdc --version` names the source revision that built it.
            plugins: ["SourceRevision"]
        ),
        .plugin(name: "SourceRevision", capability: .buildTool()),
        .testTarget(
            name: "SwiftDecompilerCoreTests",
            dependencies: [
                "SwiftDecompilerCore",
                // For the swift-testing dependency-resolution workaround in
                // SmokeTests. As of MachOSwiftSection 0.16.0's self-contained ABI
                // layer, the symbol index is no longer re-exported through the
                // MachOSwiftSection umbrella; `MachOFoundation` is the library
                // product that re-exports MachOSymbols, whose `@_spi(Internals)`
                // surface vends `SymbolIndexStore` and `\.symbolIndexStore`.
                .product(name: "Dependencies", package: "swift-dependencies"),
                .product(name: "MachOFoundation", package: "MachOKitExtensions"),
                // `\.swiftSymbolIndexStore`, which `withStableDependencies` sets.
                .product(name: "SwiftSymbols", package: "MachOSwiftSection"),
            ]
        ),
    ]
)
