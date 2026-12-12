import Foundation
import MachOKit

/// A function's uses of a set of selectors (`SelectorCrossReferences.references`).
public struct FunctionSelectorReferences: Sendable {
    public enum Kind: Sendable, Equatable {
        /// A call or tail call to the selector's `objc_msgSend$…` stub.
        case stubSend
        /// A call or tail call to `objc_msgSend` with the selector's
        /// selref loaded into x1.
        case selrefSend
        /// A call to `objc_msgSendSuper2` with the selector's selref
        /// loaded into x1: `[super …]`.
        case superSend
        /// A load of the selector's selref.
        case load
    }
    public struct Site: Sendable, Equatable {
        public let address: UInt64
        public let selector: String
        public let kind: Kind
    }
    public let startAddress: UInt64
    public let name: String
    public let sites: [Site]
}

/// `xrefs --selector`: where a selector is sent and where it is only
/// loaded. `__objc_selrefs` and the selector stubs say which selectors the
/// image refers to; the tracer says which calls reach the messenger with
/// one of them in x1. A selector loaded and handed to anything else (a
/// call through an unnamed pointer, a return, `performSelector:`) is a
/// load and no send.
public enum SelectorCrossReferences {
    /// The image's selector references: selref slots and stub addresses.
    public struct Index: Sendable {
        /// `__objc_selrefs` slot → selector.
        public let bySelref: [UInt64: String]
        /// `objc_msgSend$selector` stub address → selector.
        public let byStub: [UInt64: String]
        /// The selectors something in the image can refer to, sorted.
        public var selectors: [String] { Set(bySelref.values).union(byStub.values).sorted() }
    }

    static let stubPrefix = "objc_msgSend$"

    /// The messengers that take their selector in x1, and what a call to
    /// each is.
    static let messengers: [String: FunctionSelectorReferences.Kind] = [
        "objc_msgSend": .selrefSend, "objc_msgSendSuper2": .superSend,
    ]
    static let sendKinds: [(kind: FunctionSelectorReferences.Kind, label: String)] = [
        (.stubSend, "stub"), (.selrefSend, "selref"), (.superSend, "super"),
    ]

    public static func index(in machO: MachOFile, disassembler: Disassembler) -> Index {
        let stubs = disassembler.objcStubNames(in: machO).compactMapValues { name in
            name.hasPrefix(stubPrefix) ? String(name.dropFirst(stubPrefix.count)) : nil
        }
        return Index(bySelref: ObjCSelectors.selectorTable(in: machO).bySelref, byStub: stubs)
    }

    /// What `function` does with `selectors`, in instruction order. Only
    /// the sites are kept, so a whole image streams through this.
    public static func references(of function: DisassembledFunction, index: Index,
                                  selectors: Set<String>) -> FunctionSelectorReferences {
        var sites: [FunctionSelectorReferences.Site] = []
        let analysis = Probe.muted { ValueTracer().analyze(function) }
        for insn in function.instructions {
            for reference in analysis.dataReferences[insn.address] ?? [] where reference.kind == .read {
                if let selector = index.bySelref[reference.address], selectors.contains(selector) {
                    sites.append(.init(address: insn.address, selector: selector, kind: .load))
                }
            }
            guard insn.controlFlow == .call || insn.controlFlow == .branch else { continue }
            if let target = insn.branchTarget, let selector = index.byStub[target] {
                if selectors.contains(selector) {
                    sites.append(.init(address: insn.address, selector: selector, kind: .stubSend))
                }
            } else if let kind = messengers[insn.callee ?? ""],
                      let site = analysis.callSites[insn.address] ?? analysis.branchSites[insn.address],
                      site.arguments.count > 1, case .loaded(let slot) = site.arguments[1],
                      let selector = index.bySelref[slot], selectors.contains(selector) {
                sites.append(.init(address: insn.address, selector: selector, kind: kind))
            }
        }
        return FunctionSelectorReferences(startAddress: function.startAddress, name: function.displayName, sites: sites)
    }

    /// The report for `needle`, which names one selector exactly. A
    /// selector the image does not refer to reads differently from an
    /// image with no selector references. A method the image defines has
    /// a selref (its method list names it through one), so a defined and
    /// never sent selector is matched and lists no sites.
    public static func render(needle: String, index: Index, functions: [FunctionSelectorReferences],
                              json: Bool) -> String {
        let known = index.selectors
        let matched = known.contains(needle)
        func hex(_ address: UInt64) -> String { "0x" + String(address, radix: 16) }
        func sites(_ kinds: [FunctionSelectorReferences.Kind]) -> [(site: FunctionSelectorReferences.Site, function: String)] {
            functions.flatMap { function in
                function.sites.filter { $0.selector == needle && kinds.contains($0.kind) }.map { ($0, function.name) }
            }.sorted { $0.site.address < $1.site.address }
        }
        let sends = sites(sendKinds.map(\.kind)), loads = sites([.load])
        func label(_ kind: FunctionSelectorReferences.Kind) -> String { sendKinds.first { $0.kind == kind }?.label ?? "" }
        let selrefs = index.bySelref.filter { $0.value == needle }.keys.sorted()
        let stubs = index.byStub.filter { $0.value == needle }.keys.sorted()
        if json {
            var row: [String: Any] = ["selector": needle, "referenced": matched]
            row["selrefs"] = selrefs.map(hex)
            row["stubs"] = stubs.map(hex)
            row["sends"] = sends.map {
                ["site": hex($0.site.address), "function": $0.function, "via": label($0.site.kind)]
            }
            row["loads"] = loads.map { ["site": hex($0.site.address), "function": $0.function] }
            guard let data = try? JSONSerialization.data(
                withJSONObject: row, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return "{}" }
            return String(decoding: data, as: UTF8.self)
        }
        guard matched else {
            if known.isEmpty {
                return "// No selector matched '\(needle)': the image has no selector references (__objc_selrefs or selector stubs)."
            }
            let near = known.filter { $0.lowercased().contains(needle.lowercased()) }.prefix(nearLimit)
            let hint = near.isEmpty ? "" : " Containing it: \(near.joined(separator: ", "))."
            return "// No selector '\(needle)' among the \(known.count) this image refers to. The name must match exactly.\(hint)"
        }
        var lines = [needle]
        if !selrefs.isEmpty { lines.append("  selref \(selrefs.map(hex).joined(separator: ", "))") }
        if !stubs.isEmpty { lines.append("  stub \(stubs.map(hex).joined(separator: ", "))") }
        lines.append("  sends (\(sends.count)):")
        for send in sends {
            lines.append("    \(hex(send.site.address))  \(send.function)  (\(label(send.site.kind)))")
        }
        lines.append("  selref loads (\(loads.count)):")
        for load in loads { lines.append("    \(hex(load.site.address))  \(load.function)") }
        return lines.joined(separator: "\n") + "\n\n" + footer
    }

    /// How many selectors a failed exact match suggests.
    static let nearLimit = 5

    static let footer = """
    // Listed: sends through the selector's stub, sends through objc_msgSend or objc_msgSendSuper2 with its \
    selref loaded into x1, and every load of its selref (a selref or super send's own load included). A \
    selector that reaches the messenger another way (through memory, a call's result, or formed by address \
    as in a dyld shared-cache image) is not listed, so an empty list is not proof of no send.
    """
}
