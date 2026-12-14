import Foundation
import MachOKit

/// A defined symbol in a variable section (`__data`, `__bss`, `__common`).
public struct DataSymbol: Sendable, Equatable {
    public let address: UInt64
    /// The symbol as the table spells it.
    public let symbol: String
    /// Its demangled name, or the symbol without its leading underscore.
    public let name: String
}

/// A function's accesses to a set of addresses (`DataCrossReferences.references`).
public struct FunctionDataReferences: Sendable {
    public struct Site: Sendable, Equatable {
        public let address: UInt64
        public let target: UInt64
        public let kind: DataReference.Kind
    }
    public let startAddress: UInt64
    public let name: String
    public let sites: [Site]
}

/// `xrefs --data`: which functions read, write or take the address of a
/// global. The symbol table says the global exists; the tracer says which
/// instructions touch exactly its address. An access at an offset inside
/// it, through an index, or through a pointer the tracer does not follow
/// is not listed, and the output says so.
public enum DataCrossReferences {
    /// Every symbol in a variable section, by address then symbol.
    public static func symbols(in machO: MachOFile, demangle: (String) -> String?) -> [DataSymbol] {
        Disassembler.DataSymbolNames.symbols(in: machO).flatMap { address, symbols in
            symbols.map { symbol in
                DataSymbol(address: address, symbol: symbol,
                           name: demangle(symbol) ?? (symbol.hasPrefix("_") ? String(symbol.dropFirst()) : symbol))
            }
        }.sorted { ($0.address, $0.symbol) < ($1.address, $1.symbol) }
    }

    /// The symbols a query selects: a case-insensitive substring of the
    /// symbol or of its name.
    public static func matches(_ symbols: [DataSymbol], needle: String) -> [DataSymbol] {
        let needle = needle.lowercased()
        return symbols.filter { $0.symbol.lowercased().contains(needle) || $0.name.lowercased().contains(needle) }
    }

    /// What `function` does at `targets`, in instruction order. Only the
    /// sites are kept, so a whole image streams through this.
    public static func references(of function: DisassembledFunction, to targets: Set<UInt64>) -> FunctionDataReferences {
        var sites: [FunctionDataReferences.Site] = []
        let analysis = Probe.muted { ValueTracer().analyze(function) }
        for insn in function.instructions {
            for reference in analysis.dataReferences[insn.address] ?? [] where targets.contains(reference.address) {
                sites.append(.init(address: insn.address, target: reference.address, kind: reference.kind))
            }
        }
        return FunctionDataReferences(startAddress: function.startAddress, name: function.displayName, sites: sites)
    }

    static let kinds: [(kind: DataReference.Kind, title: String, key: String)] = [
        (.write, "writes", "writes"), (.read, "reads", "reads"), (.address, "addresses taken", "addresses"),
    ]

    /// The report for `needle`. `symbols` is every data symbol of the
    /// image, so "no symbol matched" and "the image has no data symbols"
    /// read differently, and a matched symbol with no proven access is
    /// reported as existing.
    public static func render(needle: String, symbols: [DataSymbol], functions: [FunctionDataReferences],
                              json: Bool) -> String {
        let matched = matches(symbols, needle: needle)
        func hex(_ address: UInt64) -> String { "0x" + String(address, radix: 16) }
        func sites(at address: UInt64, _ kind: DataReference.Kind) -> [(site: UInt64, function: String)] {
            functions.flatMap { function in
                function.sites.filter { $0.target == address && $0.kind == kind }.map { ($0.address, function.name) }
            }.sorted { $0.site < $1.site }
        }
        if json {
            let rows = matched.map { symbol -> [String: Any] in
                var row: [String: Any] = ["address": hex(symbol.address), "name": symbol.name, "symbol": symbol.symbol]
                for entry in kinds {
                    row[entry.key] = sites(at: symbol.address, entry.kind).map { ["site": hex($0.site), "function": $0.function] }
                }
                return row
            }
            guard let data = try? JSONSerialization.data(
                withJSONObject: rows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return "[]" }
            return String(decoding: data, as: UTF8.self)
        }
        guard !matched.isEmpty else {
            return symbols.isEmpty
                ? "// No data symbol matched '\(needle)': the symbol table names nothing in __data, __bss or __common."
                : "// No data symbol matched '\(needle)' among \(symbols.count) in __data, __bss and __common."
        }
        var blocks: [String] = []
        for symbol in matched {
            var lines = ["\(symbol.name)  \(hex(symbol.address))  (\(symbol.symbol))"]
            let sharing = symbols.filter { $0.address == symbol.address && $0.symbol != symbol.symbol }.map(\.symbol)
            if !sharing.isEmpty { lines.append("  same address as \(sharing.joined(separator: ", "))") }
            for entry in kinds {
                let found = sites(at: symbol.address, entry.kind)
                lines.append("  \(entry.title) (\(found.count)):")
                for site in found { lines.append("    \(hex(site.site))  \(site.function)") }
            }
            blocks.append(lines.joined(separator: "\n"))
        }
        blocks.append("""
        // Listed: accesses at exactly the symbol's address. An access at an offset inside \
        it, through an index, or through a pointer is not listed, so an empty list is not proof of no access.
        """)
        return blocks.joined(separator: "\n\n")
    }
}
