import Foundation
import MachOKit

/// One dynamic replacement the image registers when it loads: a
/// `DynamicReplacementDescriptor` (swift/include/swift/ABI/Metadata.h).
struct DynamicReplacementRecord: Equatable, Sendable {
    /// The replaced function's key, or the pointer slot that holds its
    /// address when `keyIsIndirect`.
    let key: UInt64
    let keyIsIndirect: Bool
    /// The replacement's code. For an async or coroutine key this is a
    /// function pointer record, which no function starts at.
    let function: UInt64
    /// The replacement's own link entry, which its thunk asks
    /// `swift_getOrigOfReplaceable` about.
    let chainEntry: UInt64
    let flags: UInt32
}

/// The `__swift5_replace` section: `@_dynamicReplacement(for:)` is in no
/// symbol, so these records are the only statement of which declaration
/// a replacement replaces.
enum DynamicReplacementRecords {
    static let sectionName = "__swift5_replace"
    /// `AutomaticDynamicReplacements`: flags, scope count, then a
    /// relative scope pointer and flags for each scope.
    static let listHeaderBytes: UInt64 = 8, listEntryBytes: UInt64 = 8
    /// `DynamicReplacementScope`: flags, count, then the descriptors.
    static let scopeHeaderBytes: UInt64 = 8, descriptorBytes: UInt64 = 16
    /// More descriptors than this in one scope is no real image: the
    /// count is a word of something else, and nothing is claimed.
    static let maximumDescriptorsPerScope: UInt32 = 1 << 20
    static let indirectBit: UInt32 = 1

    /// Every record the section's one list reaches, as the runtime walks
    /// it (`addImageDynamicReplacementBlockCallback` reads a single list
    /// at the section's start). Nil where a count runs past the section
    /// or a word cannot be read: a malformed list claims nothing.
    static func records(
        sectionStart: UInt64, sectionSize: UInt64, word: (UInt64) -> UInt32?
    ) -> [DynamicReplacementRecord]? {
        guard sectionSize >= listHeaderBytes, let scopeCount = word(sectionStart &+ 4),
              UInt64(scopeCount) <= (sectionSize - listHeaderBytes) / listEntryBytes
        else { return nil }
        func target(of field: UInt64, clearing mask: UInt32 = 0) -> UInt64? {
            guard let raw = word(field) else { return nil }
            return field &+ UInt64(bitPattern: Int64(Int32(bitPattern: raw & ~mask)))
        }
        var records: [DynamicReplacementRecord] = []
        for scopeIndex in 0 ..< UInt64(scopeCount) {
            guard let scope = target(of: sectionStart &+ listHeaderBytes &+ scopeIndex &* listEntryBytes),
                  let count = word(scope &+ 4), count <= maximumDescriptorsPerScope
            else { return nil }
            for index in 0 ..< UInt64(count) {
                let descriptor = scope &+ scopeHeaderBytes &+ index &* descriptorBytes
                guard let rawKey = word(descriptor), let key = target(of: descriptor, clearing: indirectBit),
                      let function = target(of: descriptor &+ 4), let chainEntry = target(of: descriptor &+ 8),
                      let flags = word(descriptor &+ 12)
                else { return nil }
                records.append(DynamicReplacementRecord(
                    key: key, keyIsIndirect: rawKey & indirectBit != 0, function: function,
                    chainEntry: chainEntry, flags: flags))
            }
        }
        return records
    }

    static let keyPrefix = "dynamically replaceable key for "

    /// The declaration a key symbol stands for, by its demangling. Nil
    /// for any symbol that is no replacement key.
    static func declaration(ofKeySymbol symbol: String, demangle: (String) -> String?) -> String? {
        guard symbol.hasSuffix("Tx"), let demangled = demangle(symbol), demangled.hasPrefix(keyPrefix)
        else { return nil }
        return String(demangled.dropFirst(keyPrefix.count))
    }

    /// Replacement code address (or, by `address`, link entry) → the
    /// declaration it replaces. An address two records claim for
    /// different declarations, or with a key that has no name, has none.
    static func declarations(
        of records: [DynamicReplacementRecord],
        by address: (DynamicReplacementRecord, String?) -> UInt64? = { record, _ in record.function },
        keyDeclaration: (DynamicReplacementRecord) -> String?
    ) -> [UInt64: String] {
        var named: [UInt64: String] = [:]
        var declined: Set<UInt64> = []
        for record in records {
            let replaced = keyDeclaration(record)
            // A record with no address claims nothing and declines nothing.
            guard let site = address(record, replaced) else { continue }
            guard let declaration = replaced else {
                declined.insert(site)
                continue
            }
            if let earlier = named[site], earlier != declaration { declined.insert(site) }
            named[site] = declaration
        }
        for function in declined { named[function] = nil }
        return named
    }

    /// The code a record's replacement field stands for. For an async
    /// declaration the field is the replacement's async function pointer
    /// record, and the code is where that points; nil where the bytes
    /// there are no such record. A key with no name is taken as the field.
    static func code(
        of record: DynamicReplacementRecord, replacing declaration: String?, asyncTarget: (UInt64) -> UInt64?
    ) -> UInt64? {
        guard let declaration, Disassembler.namesAsyncFunction(declaration) else { return record.function }
        return asyncTarget(record.function)
    }

    /// The key symbols this image defines, by address.
    static func keySymbols(in machO: MachOFile) -> [UInt64: String] {
        unambiguous(machO.symbols.lazy.filter { $0.name.hasSuffix("Tx") }.compactMap { symbol in
            Disassembler.sectionAddress(of: symbol).map { (address: $0, name: symbol.name) }
        })
    }

    /// One name for each address. An address two names share has neither.
    static func unambiguous(_ symbols: some Sequence<(address: UInt64, name: String)>) -> [UInt64: String] {
        var names: [UInt64: Set<String>] = [:]
        for symbol in symbols { names[symbol.address, default: []].insert(symbol.name) }
        return names.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    static let wordBytes: UInt64 = 4

    /// Whether the four bytes at `address` lie inside a `__TEXT` section,
    /// which the loader never fixes up: the records and their scopes are
    /// relative words there. A word of any other segment may be a
    /// pointer the loader rewrites, and is not read.
    static func isTextWord(
        _ address: UInt64, sections: some Sequence<(segment: String, address: UInt64, size: UInt64)>
    ) -> Bool {
        sections.contains {
            $0.segment == "__TEXT" && $0.address <= address && $0.size >= wordBytes
                && address - $0.address <= $0.size - wordBytes
        }
    }
}

/// An image's replacement records, read on the first lookup and shared
/// by every copy of the resolver.
final class DynamicReplacementIndex: @unchecked Sendable {
    private let lock = NSLock()
    typealias Tables = (byFunction: [UInt64: String], byLinkEntry: [UInt64: String])
    private var tables: Tables?

    /// The declaration the replacement whose code is at `function`, or
    /// whose link entry is at `linkEntry`, replaces.
    func replacedDeclaration(by function: UInt64? = nil, linkEntry: UInt64? = nil, build: () -> Tables) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if tables == nil { tables = build() }
        return function.flatMap { tables?.byFunction[$0] } ?? linkEntry.flatMap { tables?.byLinkEntry[$0] }
    }

    /// Whether `declaration` is a module's own function with nothing but
    /// its formals to take: `Module.name(…) -> …`, not a method (a
    /// receiver in x20), and neither async nor throwing.
    static func isPlainFreeFunction(_ declaration: String) -> Bool {
        guard let open = declaration.firstIndex(of: "(") else { return false }
        let base = declaration[..<open]
        return base.filter({ $0 == "." }).count == 1 && !base.contains(" ")
            && !declaration.contains(" async") && !declaration.contains(" throws")
    }
}
