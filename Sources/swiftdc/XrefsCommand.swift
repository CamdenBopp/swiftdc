import ArgumentParser
import Foundation
import MachOKit
import SwiftDecompilerCore

struct XrefsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "xrefs",
        abstract: "Show who calls a function and what it calls, or who reads and writes a global.",
        discussion: """
        Builds a call graph from resolved branch targets across the whole \
        image, so unlike `disasm --function` it must disassemble everything — \
        expect it to be slow on a large binary.

        A `blr` through a concrete vtable/witness-table or GOT slot is included \
        when data flow and Mach-O fixups prove its function target. Generic \
        witness tables, unknown receivers, and block pointers remain unresolved; \
        their count is reported rather than pretending the graph is complete.
        """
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

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name. Default: the main executable.")
    var binary: String?

    @Option(name: [.short, .long], help: "Function to cross-reference: matches any function whose name (raw or demangled) contains this string.")
    var function: String?

    @Flag(name: .long, help: "List functions with no resolved caller in this image.")
    var unreferenced = false

    @Option(name: .long, help: "Global to cross-reference: matches any symbol in __data, __bss or __common whose name (raw or demangled) contains this string, and lists the functions that read it, write it or take its address.")
    var data: String?

    @Option(name: .long, help: "Objective-C selector to cross-reference, by its exact name (count:, setFrame:display:): lists the calls that send it through its selector stub or through objc_msgSend, and the loads of its selref.")
    var selector: String?

    @Option(name: .long, help: "C string literal to cross-reference, by its exact text: lists where its address is formed, where it sits in an argument register at a call, where its bytes are read, and the data slots that hold its address.")
    var string: String?

    @Option(name: .long, help: "Demangle preset: default, simplified, interface.")
    var demangle: DemanglePreset = .default

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON.")
    var json = false

    func validate() throws {
        try validateFunctionFilter(function)
        if let data, data.allSatisfy(\.isWhitespace) { throw ValidationError("--data needs a name to match.") }
        if data != nil, function != nil || unreferenced {
            throw ValidationError("--data is its own query: pass it without --function or --unreferenced.")
        }
        if let selector, selector.allSatisfy(\.isWhitespace) { throw ValidationError("--selector needs a selector name.") }
        if selector != nil, function != nil || unreferenced || data != nil {
            throw ValidationError("--selector is its own query: pass it without --function, --data or --unreferenced.")
        }
        if string?.isEmpty == true { throw ValidationError("--string needs the text to match.") }
        if string != nil, function != nil || unreferenced || data != nil || selector != nil {
            throw ValidationError("--string is its own query: pass it without --function, --data, --selector or --unreferenced.")
        }
    }

    /// The text-mode qualifier on one edge.
    static func edgeNote(_ edge: CallEdge) -> String {
        var notes: [String] = []
        if edge.isTailCall { notes.append("tail call") }
        if edge.isSelfDispatch { notes.append("dispatch through self: a subclass override may run instead") }
        return notes.isEmpty ? "" : "  (\(notes.joined(separator: "; ")))"
    }

    @OptionGroup var probe: ProbeOptions

    func run() async throws {
        try await probe.run { try await runXrefs() }
    }

    private func runXrefs() async throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        guard function != nil || unreferenced || data != nil || selector != nil || string != nil else {
            throw ValidationError("Pass --function <name>, --data <name>, --selector <name> or --string <text> to cross-reference, or --unreferenced.")
        }

        let disassembler = Disassembler(preset: demangle)
        let machO: MachOFile
        if image != nil || imagePath != nil || cache != nil {
            machO = try BinaryLoader.loadMachO(
                path: path, architecture: architecture, image: image, imagePath: imagePath, cachePath: cache, binary: binary
            )
        } else if let path {
            let resolved = try BinaryLoader.resolveBinaryInput(path, binary: binary)
            machO = try BinaryLoader.load(path: resolved, architecture: architecture)
        } else {
            throw BinaryLoadError("Provide a binary path, or --image <name> to read a dyld shared-cache image.")
        }
        try Disassembler.requireDecodableCode(machO)
        if let data {
            // The symbol table is the oracle for what exists; only the
            // matched addresses' sites are kept from each function.
            let symbols = DataCrossReferences.symbols(in: machO) { disassembler.demangledSymbol($0) }
            let targets = Set(DataCrossReferences.matches(symbols, needle: data).map(\.address))
            let functions = targets.isEmpty ? [] : await disassembler.disassembleStreaming(machO: machO) {
                DataCrossReferences.references(of: $0, to: targets)
            }
            try emit(DataCrossReferences.render(needle: data, symbols: symbols, functions: functions, json: json), to: output)
            return
        }
        if let selector {
            // The selrefs and stubs are the oracle for what the image
            // refers to; only the named selector's sites are kept.
            let index = SelectorCrossReferences.index(in: machO, disassembler: disassembler)
            let functions = !index.selectors.contains(selector) ? [] : await disassembler.disassembleStreaming(machO: machO) {
                SelectorCrossReferences.references(of: $0, index: index, selectors: [selector])
            }
            try emit(SelectorCrossReferences.render(needle: selector, index: index, functions: functions, json: json), to: output)
            return
        }
        if let string {
            // The C string sections are the oracle for which strings
            // exist; only the matched strings' sites are kept.
            let index = StringCrossReferences.index(of: string, in: machO, disassembler: disassembler)
            let functions = index.strings.isEmpty ? [] : await disassembler.disassembleStreaming(machO: machO) {
                StringCrossReferences.references(of: $0, index: index)
            }
            try emit(StringCrossReferences.render(needle: string, index: index, functions: functions, json: json), to: output)
            return
        }
        // One function at a time, keeping only its call sites: holding the
        // whole image's instructions took about 1 KB each.
        let sites = await disassembler.disassembleStreaming(machO: machO, transform: CallGraph.callSites(of:))

        let graph = CallGraph(sites: sites)
        if unreferenced {
            try emit(renderUnreferenced(graph), to: output)
            return
        }
        // A folded address is named `sub_<addr>` in the graph, so its own
        // symbols select it here, as they do for `disasm -f`: `xrefs
        // --function Box.plus` printed "No function matched" for a symbol
        // the binary exports.
        let folded = sites.filter { disassembler.foldedSymbolMatches(candidates: $0.foldedCandidates, needle: function!) }.map(\.startAddress)
        try emit(renderCrossReferences(graph, needle: function!, folded: folded), to: output)
    }

    private func renderUnreferenced(_ graph: CallGraph) -> String {
        let addresses = graph.unreferenced()
        if json {
            return jsonText(addresses.map {
                ["address": hex($0), "name": graph.name(of: $0)] as [String: Any]
            })
        }
        var lines = addresses.map { "\(hex($0))  \(graph.name(of: $0))" }
        lines.append("")
        lines.append("""
        \(addresses.count) of \(graph.functionAddresses.count) functions have no resolved \
        caller in this image — entry points, exported symbols, and anything reached only \
        by unresolved indirect dispatch look the same as dead code here.
        """)
        if graph.unresolvedCallSites > 0 {
            lines.append("""
            \(graph.unresolvedCallSites) call sites dispatch indirectly without a provable target; \
            any of these functions may be reached through one.
            """)
        }
        return lines.joined(separator: "\n")
    }

    private func renderCrossReferences(_ graph: CallGraph, needle: String, folded: [UInt64]) -> String {
        let matches = Set(graph.addresses(matching: needle) + folded).sorted()
        guard !matches.isEmpty else {
            return json ? "[]" : "// No function matched '\(needle)'."
        }

        if json {
            return jsonText(matches.map { address in
                [
                    "address": hex(address),
                    "name": graph.name(of: address),
                    "callers": graph.callers(of: address).map {
                        ["site": hex($0.site), "function": graph.name(of: $0.caller), "tailCall": $0.isTailCall,
                         "selfDispatch": $0.isSelfDispatch] as [String: Any]
                    },
                    "callees": graph.callees(of: address).map {
                        ["site": hex($0.site), "function": graph.name(of: $0.callee), "tailCall": $0.isTailCall,
                         "selfDispatch": $0.isSelfDispatch] as [String: Any]
                    },
                ] as [String: Any]
            })
        }

        var blocks: [String] = []
        for address in matches {
            var lines = ["\(graph.name(of: address))  \(hex(address))"]
            let callers = graph.callers(of: address)
            let callees = graph.callees(of: address)

            lines.append("  callers (\(callers.count)):")
            if callers.isEmpty {
                lines.append("    <none — an entry point, an export, or called only through unresolved dispatch>")
            }
            for edge in callers {
                lines.append("    \(hex(edge.site))  \(graph.name(of: edge.caller))\(Self.edgeNote(edge))")
            }

            // Deduplicate: a callee hit from several sites is one relationship,
            // and listing it once per site buries the rest.
            lines.append("  callees (\(Set(callees.map(\.callee)).count)):")
            var seen = Set<UInt64>()
            for edge in callees where seen.insert(edge.callee).inserted {
                lines.append("    \(hex(edge.site))  \(graph.name(of: edge.callee))\(Self.edgeNote(edge))")
            }
            blocks.append(lines.joined(separator: "\n"))
        }

        if graph.unresolvedCallSites > 0 {
            blocks.append("""
            // \(graph.unresolvedCallSites) call sites in this image still dispatch \
            indirectly without a provable target, so they are absent from the graph.
            """)
        }
        return blocks.joined(separator: "\n\n")
    }

    private func hex(_ address: UInt64) -> String { "0x" + String(address, radix: 16) }
}

private func jsonText(_ value: Any) -> String {
    guard let data = try? JSONSerialization.data(
        withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    ) else { return "[]" }
    return String(decoding: data, as: UTF8.self)
}
