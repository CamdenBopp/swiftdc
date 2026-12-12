import Foundation
import MachOKit

/// A function's references to a set of string literals (`StringCrossReferences.references`).
public struct FunctionStringReferences: Sendable {
    public enum Kind: Sendable, Equatable {
        /// The string's address is formed here (`adrp` + `add`).
        case address
        /// A load from exactly the string's first byte.
        case read
        /// The string's address is in argument register `register` at
        /// this call to `callee` (nil where the target has no name).
        case argument(register: Int, callee: String?)
        /// A load of the data slot `slot`, which holds the string's address.
        case slotLoad(slot: UInt64)
        /// The address of a constant string object built on the string is
        /// formed here.
        case objectAddress
        /// That object's address is in argument register `register` at
        /// this call.
        case objectArgument(register: Int, callee: String?)
    }
    public struct Site: Sendable, Equatable {
        public let address: UInt64
        /// The string's own address.
        public let string: UInt64
        public let kind: Kind
    }
    public let startAddress: UInt64
    public let name: String
    public let sites: [Site]
}

/// `xrefs --string`: where a C string literal is referred to. The C string
/// sections say which strings exist and where each starts; the tracer says
/// which instructions form exactly that address, read from it, or hold it
/// in an argument register at a call, and the fixups say which data slots
/// hold it. A reference is to a string by its start: an address inside a
/// longer string is no reference to the text that begins there.
public enum StringCrossReferences {
    /// A data slot that holds a string's address.
    public struct Slot: Sendable, Equatable {
        public let address: UInt64
        public let string: UInt64
        /// `segment,section` of the slot.
        public let section: String
        /// Every symbol at the slot, sorted, without the leading underscore.
        public let names: [String]
    }

    /// What the image says about one text.
    public struct Index: Sendable {
        /// The strings that are exactly the text: address → `segment,section`.
        public let strings: [UInt64: String]
        /// How many strings the C string sections hold in all.
        public let stringCount: Int
        /// Whether the image has a C string section at all.
        public let hasStringSections: Bool
        /// Other strings that contain the text, the first few in address order.
        public let containing: [String]
        /// The data slots that hold one of `strings`, by slot address.
        public let slots: [UInt64: Slot]
        /// The constant string objects (`@"…"`, `CFSTR`) built on one of
        /// `strings`: object address → the string's address. An object is
        /// a 32-byte `__cfstring` record whose third word is a slot above
        /// and whose fourth is the string's length in bytes.
        public let objects: [UInt64: UInt64]
    }

    /// A constant string object: isa, flags, the bytes' address, the length.
    static let objectSize: UInt64 = 32, objectBytesOffset: UInt64 = 16, objectLengthOffset = 24

    /// The address of the constant string object whose bytes pointer is
    /// `slot`, in a `__cfstring` section starting at `sectionStart` with
    /// contents `records`. Nil for a slot that is not a record's third
    /// word, and for a record whose length is not `length`: such a record
    /// is not an object of the string.
    static func objectAddress(ofSlot slot: UInt64, sectionStart: UInt64, records: [UInt8], length: Int) -> UInt64? {
        guard slot >= sectionStart, (slot - sectionStart) % objectSize == objectBytesOffset else { return nil }
        let record = Int(slot - sectionStart - objectBytesOffset)
        guard record + Int(objectSize) <= records.count else { return nil }
        let stored = records[record + objectLengthOffset ..< record + Int(objectSize)].reversed()
            .reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return stored == UInt64(length) ? slot - objectBytesOffset : nil
    }

    /// How many containing strings a failed exact match suggests.
    static let nearLimit = 5

    public static func index(of needle: String, in machO: MachOFile, disassembler: Disassembler) -> Index {
        var strings: [UInt64: String] = [:]
        var containing: [String] = []
        var count = 0, hasSections = false
        let wanted = Array(needle.utf8)
        for section in machO.sections.sorted(by: { $0.address < $1.address })
        where section.flags.type == .cstring_literals && section.size > 0 {
            hasSections = true
            guard let bytes = disassembler.sectionBytes(address: UInt64(section.address), size: section.size, in: machO)
            else { continue }
            let all = [UInt8](bytes)
            var start = 0
            // A string runs to its terminator: bytes after the last one are no string.
            while let end = all[start...].firstIndex(of: 0) {
                count += 1
                let text = all[start ..< end]
                if text.elementsEqual(wanted) {
                    strings[UInt64(section.address) + UInt64(start)] = "\(section.segmentName),\(section.sectionName)"
                } else if containing.count < nearLimit,
                          let string = String(bytes: text, encoding: .utf8), string.contains(needle),
                          !containing.contains(string) {
                    containing.append(string)
                }
                start = end + 1
            }
        }
        var slots: [UInt64: Slot] = [:]
        if !strings.isEmpty, let rebases = ChainedRebases(fileOffsets: 0 ..< Int.max, in: machO) {
            let base = machO.address(forOffset: 0)
            let names = Disassembler.DataSymbolNames.symbols(in: machO)
            let sections = machO.sections.filter { $0.size > 0 && $0.offset > 0 }
            for (fileOffset, target) in rebases.targets where strings[base &+ target] != nil {
                guard let section = sections.first(where: { fileOffset >= $0.offset && fileOffset < $0.offset + $0.size })
                else { continue }
                let address = UInt64(section.address) + UInt64(fileOffset - section.offset)
                slots[address] = Slot(
                    address: address, string: base &+ target, section: "\(section.segmentName),\(section.sectionName)",
                    names: (names[address] ?? []).sorted().map { $0.hasPrefix("_") ? String($0.dropFirst()) : $0 })
            }
        }
        var objects: [UInt64: UInt64] = [:]
        for section in machO.sections where section.sectionName == "__cfstring" && !slots.isEmpty {
            let start = UInt64(section.address)
            guard let bytes = disassembler.sectionBytes(address: start, size: section.size, in: machO) else { continue }
            let records = [UInt8](bytes)
            for slot in slots.values {
                if let object = objectAddress(ofSlot: slot.address, sectionStart: start, records: records, length: wanted.count) {
                    objects[object] = slot.string
                }
            }
        }
        return Index(strings: strings, stringCount: count, hasStringSections: hasSections,
                     containing: containing, slots: slots, objects: objects)
    }

    /// What `function` does with the index's strings, in instruction
    /// order. Only the sites are kept, so a whole image streams through this.
    public static func references(of function: DisassembledFunction, index: Index) -> FunctionStringReferences {
        var sites: [FunctionStringReferences.Site] = []
        let analysis = Probe.muted { ValueTracer().analyze(function) }
        for insn in function.instructions {
            for reference in analysis.dataReferences[insn.address] ?? [] {
                if index.strings[reference.address] != nil {
                    // A store at the string is neither a formation nor a read.
                    let kind: FunctionStringReferences.Kind? = switch reference.kind {
                    case .address: .address
                    case .read: .read
                    case .write: nil
                    }
                    if let kind { sites.append(.init(address: insn.address, string: reference.address, kind: kind)) }
                } else if let string = index.objects[reference.address], reference.kind == .address {
                    sites.append(.init(address: insn.address, string: string, kind: .objectAddress))
                } else if let slot = index.slots[reference.address], reference.kind == .read {
                    sites.append(.init(address: insn.address, string: slot.string, kind: .slotLoad(slot: slot.address)))
                }
            }
            guard let site = analysis.callSites[insn.address] ?? analysis.branchSites[insn.address] else { continue }
            for (register, value) in site.arguments.enumerated() {
                guard case .address(let address) = value else { continue }
                if index.strings[address] != nil {
                    sites.append(.init(address: insn.address, string: address,
                                       kind: .argument(register: register, callee: insn.callee)))
                } else if let string = index.objects[address] {
                    sites.append(.init(address: insn.address, string: string,
                                       kind: .objectArgument(register: register, callee: insn.callee)))
                }
            }
        }
        return FunctionStringReferences(startAddress: function.startAddress, name: function.displayName, sites: sites)
    }

    /// The report for `needle`. A text no string is exactly, and an image
    /// with no C strings, read differently, and a string nothing refers to
    /// is reported as existing.
    public static func render(needle: String, index: Index, functions: [FunctionStringReferences], json: Bool) -> String {
        func hex(_ address: UInt64) -> String { "0x" + String(address, radix: 16) }
        typealias Found = (site: FunctionStringReferences.Site, function: String)
        func sites(of string: UInt64) -> [Found] {
            functions.flatMap { function in function.sites.filter { $0.string == string }.map { ($0, function.name) } }
                .sorted { $0.site.address < $1.site.address }
        }
        func isArgument(_ kind: FunctionStringReferences.Kind) -> Bool { if case .argument = kind { true } else { false } }
        func isSlotLoad(_ kind: FunctionStringReferences.Kind) -> Bool { if case .slotLoad = kind { true } else { false } }
        func isObjectArgument(_ kind: FunctionStringReferences.Kind) -> Bool { if case .objectArgument = kind { true } else { false } }
        func argumentNote(_ kind: FunctionStringReferences.Kind) -> String {
            switch kind {
            case .argument(let register, let callee), .objectArgument(let register, let callee):
                "x\(register) at \(callee ?? "an unnamed target")"
            default: ""
            }
        }
        let addresses = index.strings.keys.sorted()
        if json {
            let rows = addresses.map { address -> [String: Any] in
                let found = sites(of: address)
                func plain(_ kind: FunctionStringReferences.Kind) -> [[String: String]] {
                    found.filter { $0.site.kind == kind }.map { ["site": hex($0.site.address), "function": $0.function] }
                }
                return [
                    "address": hex(address), "section": index.strings[address] ?? "", "text": needle,
                    "addresses": plain(.address), "reads": plain(.read),
                    "arguments": found.filter { isArgument($0.site.kind) }.map {
                        ["site": hex($0.site.address), "function": $0.function, "use": argumentNote($0.site.kind)]
                    },
                    "slots": index.slots.values.filter { $0.string == address }.sorted { $0.address < $1.address }.map {
                        ["address": hex($0.address), "section": $0.section, "names": $0.names]
                    },
                    "slotLoads": found.filter { isSlotLoad($0.site.kind) }.map {
                        ["site": hex($0.site.address), "function": $0.function]
                    },
                    "objects": index.objects.filter { $0.value == address }.keys.sorted().map(hex),
                    "objectAddresses": plain(.objectAddress),
                    "objectArguments": found.filter { isObjectArgument($0.site.kind) }.map {
                        ["site": hex($0.site.address), "function": $0.function, "use": argumentNote($0.site.kind)]
                    },
                ]
            }
            guard let data = try? JSONSerialization.data(
                withJSONObject: rows, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            else { return "[]" }
            return String(decoding: data, as: UTF8.self)
        }
        guard !addresses.isEmpty else {
            guard index.hasStringSections else {
                return "// No string matched: the image has no C string section."
            }
            let hint = index.containing.isEmpty ? ""
                : " Containing it: " + index.containing.map { "\"\($0)\"" }.joined(separator: ", ") + "."
            return "// No C string is exactly the text given, among \(index.stringCount) in the image's C string sections.\(hint)"
        }
        var blocks: [String] = []
        for address in addresses {
            let found = sites(of: address)
            var lines = ["\"\(needle)\"  \(hex(address))  (\(index.strings[address] ?? ""))"]
            func list(_ title: String, _ entries: [Found], note: (FunctionStringReferences.Kind) -> String = { _ in "" }) {
                lines.append("  \(title) (\(entries.count)):")
                for entry in entries {
                    let extra = note(entry.site.kind)
                    lines.append("    \(hex(entry.site.address))  \(entry.function)" + (extra.isEmpty ? "" : "  \(extra)"))
                }
            }
            list("address formed", found.filter { $0.site.kind == .address })
            list("in an argument register at a call", found.filter { isArgument($0.site.kind) }, note: argumentNote)
            list("bytes read", found.filter { $0.site.kind == .read })
            let slots = index.slots.values.filter { $0.string == address }.sorted { $0.address < $1.address }
            lines.append("  data slots holding its address (\(slots.count)):")
            for slot in slots {
                lines.append("    \(hex(slot.address))  \(slot.names.map { "\($0)  " }.joined())(\(slot.section))")
            }
            list("loads of those slots", found.filter { isSlotLoad($0.site.kind) })
            let objects = index.objects.filter { $0.value == address }.keys.sorted()
            lines.append("  constant string objects built on it (\(objects.count)):" + objects.map { "  " + hex($0) }.joined())
            list("object address formed", found.filter { $0.site.kind == .objectAddress })
            list("object in an argument register at a call", found.filter { isObjectArgument($0.site.kind) }, note: argumentNote)
            blocks.append(lines.joined(separator: "\n"))
        }
        blocks.append(footer)
        return blocks.joined(separator: "\n\n")
    }

    static let footer = """
    // Listed: references to the string by its first byte. An address inside it, an address computed at run \
    time, a Swift string built on it, a constant string object reached through a pointer to it, and a pointer \
    loaded from a slot and then used are not followed, so an empty list is not proof of no use.
    """
}
