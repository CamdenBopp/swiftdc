import ArgumentParser
import Foundation
import MachOKit
import SwiftDecompilerCore

@main
struct SwiftDC: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "swiftdc",
        abstract: "A Swift-aware Mach-O decompiler: reconstructed declarations + annotated ARM64.",
        // The library version and the source revision the build came from.
        version: "\(SwiftDecompiler.version) (\(SourceRevision.value))",
        subcommands: [
            AnalyzeCommand.self, DumpCommand.self, InterfaceCommand.self, ObjCCommand.self,
            DisasmCommand.self, XrefsCommand.self, LayoutCommand.self, SwiftVersionCommand.self,
            DevicesCommand.self, AppsCommand.self, ScoreCommand.self, ResearchCommand.self, LabCommand.self,
            AuditCommand.self,
        ],
        defaultSubcommand: AnalyzeCommand.self
    )
}

struct ObjCCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "objc",
        abstract: "Reconstruct Objective-C headers and, optionally, metadata-named IMP method bodies."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Read this image from the dyld shared cache by name (e.g. Foundation, UIKit).")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Read this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name (e.g. a framework). Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON (headers array, or {headers,methods} when bodies are requested).")
    var json = false

    @Flag(name: .long, help: "Also recover Objective-C IMP method bodies, named from runtime metadata.")
    var methods = false

    @Flag(name: .long, help: "With --methods, render recovered call/message pseudocode instead of annotated assembly.")
    var pseudo = false

    @Flag(name: .long, help: "Like --pseudo, but fold recovered Objective-C bodies into structured if/else/while control flow.")
    var structured = false

    @Option(name: [.short, .long], help: "Only include Objective-C methods whose owner, selector, or signature contains this string. Implies --methods.")
    var function: String?

    @Flag(name: .customLong("metadata-only"), help: "Export declarations from metadata alone, without analyzing accessor bodies. Whether an accessor is synthesized or custom is then unknown, so each property accessor stays in the header, marked `// unclassified accessor: body not analyzed`. Not with --methods, --pseudo, --structured or --function.")
    var metadataOnly = false

    func validate() throws {
        try validateFunctionFilter(function)
        if metadataOnly, methods || pseudo || structured || function != nil {
            throw ValidationError("--metadata-only analyzes no bodies, so it cannot be combined with --methods, --pseudo, --structured or --function.")
        }
    }

    func run() async throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        let machO = try BinaryLoader.loadMachO(
            path: path,
            architecture: architecture,
            image: image,
            imagePath: imagePath,
            cachePath: cache,
            binary: binary
        )
        let blocks = metadataOnly
            ? ObjCDumper().metadataOnlyBlocks(machO)
            : await ObjCDumper().blocks(machO, disassembler: Disassembler(preset: .simplified))
        let includeMethods = methods || pseudo || structured || function != nil
        // Bodies need the decoder. Headers come from metadata, on any architecture.
        if includeMethods { try Disassembler.requireDecodableCode(machO) }
        guard includeMethods else {
            if json {
                try emit(objcHeadersJSON(blocks), to: output)
            } else {
                try emit(blocks.isEmpty ? "// No Objective-C metadata found." : blocks.joined(separator: "\n\n"), to: output)
            }
            return
        }

        let implementations = await Disassembler().disassemble(
            machO: machO,
            functionFilter: function
        ).filter { $0.objcMethod != nil }
        if json {
            try emit(objcReportJSON(headers: blocks, methods: implementations), to: output)
        } else {
            var sections: [String] = []
            if !blocks.isEmpty { sections.append(blocks.joined(separator: "\n\n")) }
            let body = implementations.map {
                if structured { return $0.renderStructured() }
                return pseudo ? $0.renderPseudo() : $0.render()
            }
                .joined(separator: "\n\n")
            if !body.isEmpty {
                sections.append("// OBJECTIVE-C METHOD IMPLEMENTATIONS\n\n" + body)
            }
            try emit(
                sections.isEmpty ? "// No Objective-C metadata or method implementations found." : sections.joined(separator: "\n\n"),
                to: output
            )
        }
    }
}

/// `kind  name  path` lines for the binaries inside a bundle/archive. Backs
/// `--list-binaries`.
private func binaryListing(for path: String?) throws -> String {
    guard let path else {
        throw BinaryLoadError("--list-binaries needs a path to a binary, .app, .framework, or .ipa.")
    }
    return try BinaryLoader.binaries(in: path)
        .map { "\($0.kind.rawValue)\t\($0.name)\t\($0.path)" }
        .joined(separator: "\n")
}

/// Writes `text` to `output` if given, otherwise prints to stdout.
func emit(_ text: String, to output: String?) throws {
    if let output {
        try text.write(toFile: output, atomically: true, encoding: .utf8)
        FileHandle.standardError.write(Data("Wrote \(output)\n".utf8))
    } else {
        print(text)
    }
}

struct AnalyzeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "analyze",
        abstract: "Full report: reconstructed declarations + disassembly grouped by type."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Analyze this image from the dyld shared cache by name (e.g. Foundation). Disassembly is decoded in-process with Capstone.")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Analyze this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: .long, help: "Demangle preset: default, simplified, interface.")
    var demangle: DemanglePreset = .default

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name (e.g. a framework). Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON instead of text.")
    var json = false

    @Option(name: .customLong("memory-budget"), help: "Megabytes a whole-image run may plan to use (default 4096, or SWIFTDC_MEMORY_BUDGET_MB; 0 for no limit). A run that holds every instruction at once and would pass it is refused.")
    var memoryBudget: Int?

    @OptionGroup var probe: ProbeOptions

    func run() async throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        try await probe.run { try await runAnalyze() }
    }

    private func runAnalyze() async throws {
        let report = AnalysisReport(preset: demangle)
        let budget = try MemoryBudget.resolve(option: memoryBudget, environment: ProcessInfo.processInfo.environment)
        let result: (text: String, disassemblyError: String?)
        if image != nil || imagePath != nil || cache != nil {
            let machO = try BinaryLoader.loadMachO(
                path: path, architecture: architecture, image: image, imagePath: imagePath, cachePath: cache, binary: binary
            )
            try budget.requireFits(instructions: Disassembler().instructionCount(of: machO), json: json)
            result = await report.report(machO: machO, json: json)
        } else if let path {
            // Accept an .app/.framework/.ipa, resolving to a real Mach-O for llvm-objdump.
            let resolved = try BinaryLoader.resolveBinaryInput(path, binary: binary)
            // The report holds every decoded instruction of the image.
            if let machO = try? BinaryLoader.load(path: resolved, architecture: architecture) {
                try budget.requireFits(instructions: Disassembler().instructionCount(of: machO), json: json)
            }
            result = try await report.report(path: resolved, architecture: architecture, json: json)
        } else {
            throw BinaryLoadError("Provide a binary path, or --image <name> to analyze a dyld shared-cache image.")
        }
        try emit(result.text, to: output)
        // The declarations printed; the failure must still fail the run.
        if let failure = result.disassemblyError {
            FileHandle.standardError.write(Data("error: disassembly failed: \(failure)\n".utf8))
            throw ExitCode.failure
        }
    }
}

struct DumpCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dump",
        abstract: "Reconstruct Swift declarations from a Mach-O binary — or a dyld shared-cache image."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Read this image from the dyld shared cache by name (e.g. Foundation, SwiftUI, libswiftCore).")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Read this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: .long, help: "Demangle preset: default, simplified, interface.")
    var demangle: DemanglePreset = .default

    @Option(
        name: [.short, .long],
        parsing: .upToNextOption,
        help: "Sections to dump: types, protocols, conformances, associatedTypes. Default: all."
    )
    var sections: [SwiftDeclarationDumper.Section] = []

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name (e.g. a framework). Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON (array of declaration blocks).")
    var json = false

    func run() async throws {
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        let machO = try BinaryLoader.loadMachO(
            path: path,
            architecture: architecture,
            image: image,
            imagePath: imagePath,
            cachePath: cache,
            binary: binary,
            allowingWideAddresses: true
        )
        try BinaryLoader.requireReadableSwiftMetadata(machO)
        let dumper = SwiftDeclarationDumper(preset: demangle)
        let selected = sections.isEmpty
            ? Set(SwiftDeclarationDumper.Section.allCases)
            : Set(sections)
        let text = await dumper.dump(machO, sections: selected)
        if json {
            try emit(declarationsJSON(text), to: output)
        } else {
            try emit(text.isEmpty ? "// No Swift metadata found for the selected sections." : text, to: output)
        }
    }
}

struct InterfaceCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "interface",
        abstract: "Reconstruct a Swift interface (.swiftinterface-style source) from a Mach-O — or a dyld shared-cache image."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Read this image from the dyld shared cache by name (e.g. Foundation, SwiftUI).")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Read this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Flag(name: .long, help: "Include types imported from C.")
    var showCImportedTypes = false

    @Flag(name: .long, help: "Emit field-offset comments for stored properties.")
    var fieldOffsets = false

    @Flag(name: .long, help: "Emit each member's binary address as a comment.")
    var memberAddresses = false

    @Flag(name: .long, help: "Emit vtable-offset comments for class methods and computed properties.")
    var vtableOffsets = false

    @Flag(name: .long, help: "Emit a memory-layout comment for each type.")
    var typeLayout = false

    @Flag(name: .long, help: "Emit a memory-layout comment for each enum (payload / spare-bit info).")
    var enumLayout = false

    @Flag(name: .long, help: "Order members by binary layout offset instead of grouping by category.")
    var sortByOffset = false

    @Flag(name: .long, help: "Parse opaque (some P) return types. Experimental — may error on complex types.")
    var opaqueReturnTypes = false

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name (e.g. a framework). Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    func run() async throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        let machO = try BinaryLoader.loadMachO(
            path: path,
            architecture: architecture,
            image: image,
            imagePath: imagePath,
            cachePath: cache,
            binary: binary
        )
        let options = InterfaceReconstructor.Options(
            showCImportedTypes: showCImportedTypes,
            fieldOffsets: fieldOffsets,
            memberAddresses: memberAddresses,
            vtableOffsets: vtableOffsets,
            typeLayout: typeLayout,
            enumLayout: enumLayout,
            sortByOffset: sortByOffset,
            parseOpaqueReturnTypes: opaqueReturnTypes
        )
        let text = try await InterfaceReconstructor(options: options).reconstruct(machO)
        try emit(text.isEmpty ? "// No Swift metadata found." : text, to: output)
    }
}

struct DisasmCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "disasm",
        abstract: "Disassemble function bodies to ARM64, annotated with demangled calls."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Disassemble this image from the dyld shared cache by name (e.g. Foundation). Decoded in-process with Capstone.")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Disassemble this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: [.short, .long], help: "Only show functions whose name (raw or demangled) contains this string, or, given 0x<hex>, the function that holds that address.")
    var function: String?

    func validate() throws { try validateFunctionFilter(function) }

    @Option(name: .long, help: "Demangle preset: default, simplified, interface.")
    var demangle: DemanglePreset = .default

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name (e.g. a framework). Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON instead of text.")
    var json = false

    @Flag(name: .long, help: "Render the control-flow graph (basic blocks + edges) instead of a flat listing.")
    var cfg = false

    @Flag(name: .long, help: "Render proto-pseudocode: recovered call statements per function (ARC/runtime noise hidden).")
    var pseudo = false

    @Flag(name: .long, help: "Like --pseudo, but folds the CFG into if/else structure (goto for loops).")
    var structured = false

    @Option(name: .customLong("memory-budget"), help: "Megabytes a whole-image run may plan to use (default 4096, or SWIFTDC_MEMORY_BUDGET_MB; 0 for no limit). A run that holds every instruction at once and would pass it is refused.")
    var memoryBudget: Int?

    @OptionGroup var probe: ProbeOptions

    func run() async throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        try await probe.run { try await runDisasm() }
    }

    /// The "unusually small" half of the empty-result rule (see CLAUDE.md). An
    /// empty parse already throws; a *partial* one is just as silent and far more
    /// plausible-looking, so an unfiltered run that recovers well under what the
    /// binary declares says so on stderr — stdout stays pipeable. A no-op for a
    /// filtered run (a filter is expected to match few functions).
    private func emitCoverageWarning(recovered: Int, declared: Int, filtered: Bool) {
        guard !filtered, declared > 0, recovered * 2 < declared else { return }
        let pct = recovered * 100 / declared
        FileHandle.standardError.write(Data("""
            warning: recovered \(recovered) of \(declared) function(s) \
            declared by LC_FUNCTION_STARTS (\(pct)%). This listing is incomplete — \
            treat it as a sample, not an inventory. Filtering with --function \
            resolves through metadata and is unaffected.

            """.utf8))
    }

    private func runDisasm() async throws {
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        let disassembler = Disassembler(preset: demangle)

        // Whole-image, unfiltered, text-like output: render streaming so peak
        // memory stays bounded to one function rather than the entire image's
        // decoded instructions (see disassembleStreamingRender). JSON, filtered,
        // and standalone-file paths keep the array API unchanged.
        let isCacheImage = image != nil || imagePath != nil || cache != nil
        // A standalone file streams too for the pseudocode views, which print
        // no instruction text: holding the whole image cost about 1 KB per
        // instruction, so a 7M-instruction debug app could not render in 4 GB.
        // The plain listing and --cfg print objdump's instruction text.
        let streamsStandalone = !isCacheImage && path != nil && (structured || pseudo)
        func loadDecodableImage() throws -> MachOFile {
            let machO = isCacheImage
                ? try BinaryLoader.loadMachO(
                    path: path, architecture: architecture, image: image, imagePath: imagePath, cachePath: cache, binary: binary)
                : try BinaryLoader.load(path: BinaryLoader.resolveBinaryInput(path ?? "", binary: binary),
                                        architecture: architecture)
            try Disassembler.requireDecodableCode(machO)
            return machO
        }
        if isCacheImage || streamsStandalone, (function ?? "").isEmpty, !json {
            let machO = try loadDecodableImage()
            let declared = disassembler.declaredFunctionCount(in: machO)
            let renderOne: (DisassembledFunction) -> String =
                structured ? { $0.renderStructured() }
                : pseudo ? { $0.renderPseudo() }
                : cfg ? { $0.renderCFG() }
                : { $0.render() }
            // A whole-image decode runs for minutes on a large framework. Show
            // live progress on stderr — but only to a terminal, so a redirected
            // or piped stderr stays clean for scripting. stdout is untouched.
            let stderrIsTerminal = isatty(FileHandle.standardError.fileDescriptor) != 0
            let progress: ((Int, Int) -> Void)? = stderrIsTerminal ? { done, total in
                FileHandle.standardError.write(Data("\rdecompiling \(done)/\(total) functions…".utf8))
            } : nil
            let blocks = await disassembler.disassembleStreamingRender(
                machO: machO, render: renderOne, progress: progress
            )
            // Erase the progress line (CR + ANSI clear-to-end) so it leaves no
            // residue before the coverage warning or the prompt.
            if stderrIsTerminal { FileHandle.standardError.write(Data("\r\u{1b}[K".utf8)) }
            emitCoverageWarning(recovered: blocks.count, declared: declared, filtered: false)
            if blocks.isEmpty {
                try emit("// This binary contains no recoverable functions.", to: output)
            } else {
                try emit(blocks.joined(separator: "\n\n"), to: output)
            }
            return
        }

        let functions: [DisassembledFunction]
        // Declared by the binary itself; 0 when the load command is absent.
        var declared = 0
        // From here every decoded instruction of what is disassembled is
        // held at once. Unfiltered, that is the whole image: refuse one
        // that is expected to pass the memory budget before decoding it.
        // A filter decodes only what it matches.
        let budget = try MemoryBudget.resolve(option: memoryBudget, environment: ProcessInfo.processInfo.environment)
        let holdsWholeImage = (function ?? "").isEmpty
        if isCacheImage {
            // dyld shared-cache image: no standalone file for llvm-objdump, so
            // decode in-process with Capstone.
            let machO = try loadDecodableImage()
            if holdsWholeImage { try budget.requireFits(instructions: disassembler.instructionCount(of: machO), json: json) }
            declared = disassembler.declaredFunctionCount(in: machO)
            functions = await disassembler.disassemble(machO: machO, functionFilter: function)
        } else if let path {
            // Accept an .app/.framework/.ipa, resolving to a real Mach-O for llvm-objdump.
            let resolved = try BinaryLoader.resolveBinaryInput(path, binary: binary)
            // A file this cannot load fails below with its own error.
            if holdsWholeImage, let machO = try? BinaryLoader.load(path: resolved, architecture: architecture) {
                try budget.requireFits(instructions: disassembler.instructionCount(of: machO), json: json)
            }
            do {
                functions = try await disassembler.disassemble(
                    path: resolved, architecture: architecture, functionFilter: function
                )
            } catch Disassembler.DisassembleError.unsupportedArchitecture(let name)
                where (function ?? "").isEmpty && !json && !cfg {
                // The plain listing is the one view that needs no analysis:
                // llvm-objdump reads the slice's real architecture. Everything
                // built on the ARM64 decoder stays refused.
                FileHandle.standardError.write(Data(
                    "warning: \(name) code is not analyzed: this is llvm-objdump's text, with no swiftdc annotations.\n".utf8))
                try emit(disassembler.objdumpListing(path: resolved, architecture: architecture), to: output)
                return
            }
        } else {
            throw BinaryLoadError("Provide a binary path, or --image <name> to disassemble a dyld shared-cache image.")
        }
        emitCoverageWarning(recovered: functions.count, declared: declared,
                            filtered: !(function ?? "").isEmpty)
        if json {
            try emit(functions.jsonString(), to: output)
        } else if functions.isEmpty {
            // Distinguish "your filter matched nothing" from "this binary has no
            // code" — the single ambiguous message used to cover both, and also
            // covered a parser failure, which is how that defect stayed invisible.
            if let function, !function.isEmpty {
                try emit("// No function matched '\(function)'.", to: output)
            } else {
                try emit("// This binary contains no recoverable functions.", to: output)
            }
        } else if structured {
            try emit(functions.map { $0.renderStructured() }.joined(separator: "\n\n"), to: output)
        } else if pseudo {
            try emit(functions.map { $0.renderPseudo() }.joined(separator: "\n\n"), to: output)
        } else if cfg {
            try emit(functions.map { $0.renderCFG() }.joined(separator: "\n\n"), to: output)
        } else {
            try emit(functions.map { $0.render() }.joined(separator: "\n\n"), to: output)
        }
    }
}

struct SwiftVersionCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "swift-version",
        abstract: "Detect the producing Swift version — reported only where the binary carries evidence."
    )

    @Argument(help: "Path to the Mach-O (or fat) binary. Omit when reading from the dyld shared cache with --image.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries (arm64, arm64e, x86_64).")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Read this image from the dyld shared cache by name (e.g. Foundation).")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Read this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file. Defaults to the running system's cache when --image is used.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: inspect this embedded binary by name. Default: the main executable.")
    var binary: String?

    @Flag(name: .customLong("list-binaries"), help: "List the Mach-O binaries inside an .app/.framework/.ipa (main + embedded frameworks/extensions) and exit.")
    var listBinaries = false

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON (confidence, version, evidence).")
    var json = false

    func run() async throws {
        if listBinaries { try emit(binaryListing(for: path), to: output); return }
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        let machO = try BinaryLoader.loadMachO(
            path: path,
            architecture: architecture,
            image: image,
            imagePath: imagePath,
            cachePath: cache,
            binary: binary,
            allowingWideAddresses: true
        )
        let report = SwiftVersionDetector.detect(machO)
        try emit(json ? report.jsonString() : report.text, to: output)
    }
}

extension DemanglePreset: ExpressibleByArgument {}
extension SwiftDeclarationDumper.Section: ExpressibleByArgument {}

/// An empty `--function` matched every function in `disasm` and `objc` and none
/// in `xrefs`, which then reported "No function matched" as if that were the
/// answer. Neither reading is what was asked, so it is a usage error.
func validateFunctionFilter(_ function: String?) throws {
    if let function, function.allSatisfy(\.isWhitespace) {
        throw ValidationError("--function needs a name to match.")
    }
}
