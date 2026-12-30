import Foundation
import MachOKit

/// Whether an image was compiled with library evolution
/// (`-enable-library-evolution`, `BUILD_LIBRARY_FOR_DISTRIBUTION`).
///
/// In such a module every public struct and enum that is not `@frozen` is
/// resilient, and a resilient type is address-only at every function
/// boundary, inside its own module too (swift/lib/SIL/IR/TypeLowering.cpp,
/// `handleResilience`): it is passed and returned through a pointer, never
/// as its fields in registers. `f(_ s: RS, _ k: Int) { k &* 3 }` takes k in
/// x1, and read with `s` exploded it rendered `return (arg0.b + (arg0.b <<
/// 1))`.
///
/// A resilient build has the same symbol NAMES as a plain one for structs.
/// The evidence, among the symbols the image defines, is what only a
/// resilient build emits:
/// - an `enum case for …` descriptor (`WC`), for a public enum's cases;
/// - a method dispatch thunk (`Tj`), for a public class or protocol;
/// - a property descriptor (`MV`) holding a stored struct or class
///   component (kinds 1 and 3). Without library evolution a stored
///   property's descriptor is the trivial zero word; a nonzero descriptor
///   alone proves nothing, since a plain module gives `public private(set)
///   var` a computed component (swift/lib/SILGen/SILGen.cpp,
///   `canStorageUseTrivialDescriptor`).
///
/// Which types are resilient, as far as the binary says:
/// - an enum is resilient exactly when its cases have `WC` descriptors: a
///   `@frozen` or internal enum of the same module has none
///   (`resilientself.swift`: `Mode` has three, the frozen `Fixed` none);
/// - a struct has no such mark among the symbols. One whose nominal type
///   descriptor is not exported is internal, and an internal type is
///   never resilient. An exported one is treated as possibly resilient
///   and declined unless its value witness table proves it `@frozen`
///   (`frozenStructs`).
/// Without evidence the image may still be resilient (public types with
/// no public stored property, enum, class or protocol): that case is not
/// detectable and is recorded as an assumption in
/// docs/PRODUCTION-READINESS.md.
enum LibraryEvolutionEvidence {
    /// The enums with `enum case for …` descriptors, by qualified name.
    static func resilientEnums(in machO: MachOFile) -> Set<String> {
        var names: Set<String> = []
        for symbol in machO.symbols where symbol.offset > 0 && symbol.name.hasSuffix("WC") {
            // `enum case for M.E.c(M.E.Type) -> M.E`, or `… -> (Payload) -> M.E`.
            guard let printed = ResilientWitnessIndex.demangled(symbol.name, dropping: "enum case for "),
                  let close = printed.range(of: ".Type) -> "),
                  let open = printed[..<close.lowerBound].range(of: "(", options: .backwards)
            else { continue }
            names.insert(String(printed[open.upperBound..<close.lowerBound]))
        }
        return names
    }

    /// The nominal types whose descriptor the image exports, by qualified
    /// name. Empty when the image shows no library-evolution evidence.
    static func exportedTypes(in machO: MachOFile) -> Set<String> {
        guard isPresent(in: machO) else { return [] }
        var names: Set<String> = []
        for symbol in machO.symbols where symbol.offset > 0 && symbol.name.hasSuffix("Mn") {
            guard symbol.nlist.flags?.contains(.ext) == true,
                  let name = ResilientWitnessIndex.demangled(symbol.name, dropping: "nominal type descriptor for ")
            else { continue }
            names.insert(name)
        }
        return names
    }

    /// Where a struct's metadata finds its value witness table.
    enum WitnessTable: Equatable, Sendable {
        /// A bind to another image's table: the runtime's table for a
        /// builtin of the same layout (`_$sBi64_WV` for one `Int`).
        case borrowed
        /// The image's own table, with its flags word.
        case own(flags: UInt32)
    }

    /// One type metadata record of the image.
    struct MetadataRecord: Equatable, Sendable {
        var name: String
        var isStruct: Bool
        var table: WitnessTable
        /// The module a qualified name starts with.
        var module: Substring { name.prefix { $0 != "." } }
    }

    /// Value witness flags (swift/include/swift/ABI/MetadataValues.h,
    /// `TargetValueWitnessFlags`), and where the flags word is in a table:
    /// after eight witnesses, the size and the stride.
    static let nonPODFlag: UInt32 = 0x0001_0000
    static let incompleteFlag: UInt32 = 0x0040_0000
    static let addressableForDependenciesFlag: UInt32 = 0x0200_0000
    static let witnessFlagsOffset: UInt64 = 0x50
    /// Metadata kinds (swift/include/swift/ABI/MetadataKind.def).
    static let structMetadataKind: UInt64 = 0x200
    static let enumMetadataKind: UInt64 = 0x201

    /// The exported structs whose value witness table proves them
    /// `@frozen`, by qualified name.
    ///
    /// A compiler that knows the addressable-for-dependencies flag sets it
    /// in the table of every resilient type, because it computes the flag
    /// at the minimal resilience expansion, where a resilient type is
    /// opaque (swift/lib/IRGen/GenValueWitness.cpp, `getValueWitnessFlags`;
    /// swift/lib/SIL/IR/TypeLowering.cpp, `handleResilience`;
    /// `SILTypeProperties::forOpaque`). The same compiler never lends such
    /// a type a runtime table (`getAddrOfKnownValueWitnessTable`). So an
    /// exported struct with a complete table of its own and the flag
    /// clear, or with a borrowed table, is not resilient: it is `@frozen`,
    /// and so is everything it stores.
    ///
    /// An older compiler never sets the flag and lends a resilient
    /// one-`Int` struct `_$sBi64_WV`, so a clear flag proves nothing
    /// there. The module must show the flag set in one of its own tables
    /// before any of its structs is believed. A struct whose table is
    /// incomplete (its layout waits for another module's resilient type)
    /// carries no such flag either way and is never proven.
    ///
    /// All of that is how one compiler computes one flag, read from its
    /// source and measured on its output. A later compiler may compute it
    /// otherwise, and a resilient struct read as frozen is a wrong
    /// render, so only an image stamped by a measured compiler is asked
    /// (`witnessFlagsAreMeasured`).
    static func frozenStructs(among exported: Set<String>, in machO: MachOFile) -> Set<String> {
        guard let stamp = machO.objc.imageInfo?.flags.swiftStableVersion,
              witnessFlagsAreMeasured(major: stamp.major, minor: stamp.minor)
        else { return [] }
        return frozenStructs(among: exported, records: metadataRecords(in: machO))
    }

    /// Whether the compiler an image's `__objc_imageinfo` names is one
    /// whose value witness flags were measured: Swift 6.4 (compiler
    /// commit 7e99e84070a computes the addressable-for-dependencies flag
    /// at the minimal expansion). Add a version only after measuring it.
    static func witnessFlagsAreMeasured(major: Int, minor: Int) -> Bool {
        major == 6 && minor == 4
    }

    static func frozenStructs(among exported: Set<String>, records: [MetadataRecord]) -> Set<String> {
        var marking: Set<Substring> = []
        for record in records {
            if case .own(let flags) = record.table, flags & addressableForDependenciesFlag != 0 {
                marking.insert(record.module)
            }
        }
        var frozen: Set<String> = [], seen: Set<String> = [], refused: Set<String> = []
        for record in records where record.isStruct && exported.contains(record.name) {
            // Two records of one name: which one a formal means is unknown.
            if !seen.insert(record.name).inserted { refused.insert(record.name) }
            guard marking.contains(record.module) else { continue }
            switch record.table {
            case .borrowed: frozen.insert(record.name)
            case .own(let flags):
                if flags & (addressableForDependenciesFlag | incompleteFlag) == 0 { frozen.insert(record.name) }
            }
        }
        return frozen.subtracting(refused)
    }

    /// The struct and enum metadata the image defines, each with the
    /// table its value witness slot (the word before the metadata) leads
    /// to. Standalone images with chained fixups only: elsewhere the slot
    /// is not read and no struct is proven.
    static func metadataRecords(in machO: MachOFile) -> [MetadataRecord] {
        guard let base = machO.segments.first(where: { $0.segmentName == "__TEXT" })?.virtualMemoryAddress
        else { return [] }
        let fixups = Disassembler.ChainedFixupTable()
        let disassembler = Disassembler()
        func word(at address: UInt64, bytes: Int) -> UInt64? {
            guard let data = disassembler.sectionBytes(address: address, size: bytes, in: machO), data.count == bytes
            else { return nil }
            return data.enumerated().reduce(UInt64(0)) { $0 | UInt64($1.element) << (8 * UInt64($1.offset)) }
        }
        var records: [MetadataRecord] = []
        for symbol in machO.symbols where symbol.offset > 8 {
            let isStruct = symbol.name.hasSuffix("VN")
            guard isStruct || symbol.name.hasSuffix("ON"),
                  let name = ResilientWitnessIndex.demangled(symbol.name, dropping: "type metadata for ")
            else { continue }
            let metadata = UInt64(symbol.offset)
            guard word(at: metadata, bytes: 8) == (isStruct ? structMetadataKind : enumMetadataKind),
                  let slot = machO.storedFileOffset(of: metadata - 8)
            else { continue }
            if let bound = fixups.symbol(at: slot, in: machO) {
                records.append(MetadataRecord(name: name, isStruct: isStruct, table: .borrowed))
            } else if let target = fixups.rebaseTarget(at: slot, in: machO),
                      let flags = word(at: UInt64(base) + target + witnessFlagsOffset, bytes: 4) {
                records.append(MetadataRecord(name: name, isStruct: isStruct, table: .own(flags: UInt32(flags))))
            }
        }
        return records
    }

    enum Kind: Hashable, Sendable { case enumCase, dispatchThunk, storedPropertyDescriptor, resilientWitnessTable }

    static func isPresent(in machO: MachOFile) -> Bool { !kinds(in: machO).isEmpty }

    /// Every kind of evidence the image shows.
    static func kinds(in machO: MachOFile) -> Set<Kind> {
        var found: Set<Kind> = []
        var propertyDescriptors: Set<UInt64> = []
        for symbol in machO.symbols {
            let name = symbol.name
            // Defined here: every image imports the standard library's own
            // dispatch thunks (`dispatch thunk of Swift.Collection.count.getter`).
            guard symbol.offset > 0, name.hasPrefix("_$s") || name.hasPrefix("$s") else { continue }
            if name.hasSuffix("WC") { found.insert(.enumCase) }
            if name.hasSuffix("Tj") { found.insert(.dispatchThunk) }
            if name.hasSuffix("MV") { propertyDescriptors.insert(UInt64(symbol.offset)) }
        }
        let disassembler = Disassembler()
        for address in propertyDescriptors.sorted() {
            guard let bytes = disassembler.sectionBytes(address: address, size: 4, in: machO), bytes.count == 4
            else { continue }
            let word = bytes.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }
            if isStoredComponent(word) {
                found.insert(.storedPropertyDescriptor)
                break
            }
        }
        // Swift 6.4 sets the addressable-for-dependencies flag in a
        // resilient type's own table (`frozenStructs`). It is the only mark
        // of a module whose public types have no public stored property,
        // enum, class or protocol (privateresilient.swift). A plain build
        // sets it too, on a type holding a String (`Reader { limit: Int,
        // name: String }`: 0x02010007), so only a trivially destroyable
        // type's flag counts: what else makes one addressable (an
        // imported C struct, an InlineArray, the attribute) costs
        // declines, never a wrong read. Any compiler's flag counts; only
        // the proof of `@frozen` needs the measured one.
        if metadataRecords(in: machO).contains(where: {
            guard case .own(let flags) = $0.table else { return false }
            return flags & addressableForDependenciesFlag != 0 && flags & nonPODFlag == 0
        }) {
            found.insert(.resilientWitnessTable)
        }
        return found
    }

    /// A key path component header's kind is bits 24–30
    /// (swift/stdlib/public/SwiftShims/swift/shims/KeyPath.h): 1 is a
    /// stored struct field, 3 a stored class field.
    static func isStoredComponent(_ header: UInt32) -> Bool {
        let kind = (header >> 24) & 0x7f
        return kind == 1 || kind == 3
    }
}
