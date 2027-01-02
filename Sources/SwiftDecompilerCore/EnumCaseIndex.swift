import Foundation
import MachOKit
import MachOKitExtensions
import MachOSwiftSection
import Demangling
import SwiftLayout
// `SymbolicDemangler` is SPI, as in FieldMap and MetadataSymbolizer.
@_spi(Internals) import SwiftInspection

/// Maps a **no-payload** Swift enum to its case names in tag order.
///
/// For an enum with no payload cases, the runtime assigns each case a tag equal
/// to its declaration index (`0, 1, 2, …`), and `__swift5_fieldmd` lists the
/// cases in that same declaration order. So `records[tag].fieldName` is the case
/// name for a returned or compared tag value — recoverable with no symbols, and
/// surviving `strip` completely (field-reflection metadata is not stripped).
///
/// Deliberately excludes payload enums. Their tag encoding interleaves payload
/// cases (low tags) with empty cases spilled across the payload's spare bits and
/// an extra discriminator, so a bare immediate does *not* index the record list
/// in declaration order. Naming a payload-enum case from a raw tag would be a
/// guess, so this declines and the raw value is printed instead — the project's
/// "never invent" rule, enforced by a table rather than by vigilance.
public struct EnumCaseIndex: Sendable {
    /// Simple enum name → case names in tag/declaration order. A name maps to
    /// `nil` when it is *ambiguous* — two distinct no-payload enums in the image
    /// share the simple name with different case lists — which forces a decline
    /// rather than a coin-flip between two candidates.
    private let byName: [String: [String]?]
    /// Full descriptor identity, including module and enclosing types.
    private let byQualifiedName: [String: [String]]
    /// Imported C types (`__C.NSComparisonResult`) whose value witness table
    /// the loader binds to a builtin integer's (`$sBi64_WV`), by qualified
    /// name: each is that integer, in one register.
    private let importedIntegerBits: [String: Int]
    /// The image's resilient enums, by qualified name
    /// (`LibraryEvolutionEvidence.resilientEnums`). One is passed by
    /// address at every function boundary, so it travels neither in one
    /// register nor in none. Its cases still name a tag read from memory,
    /// which is how its own members see it through x20.
    private let resilientEnums: Set<String>

    /// The payload enums that are one word, by qualified name
    /// (`oneWordPayloadEnums(in:)`).
    private let oneWordPayloadEnums: Set<String>

    /// The payload enums that are one word-sized integer payload and a
    /// ninth tag byte, by qualified name (`wordAndTagPayloadEnums(in:)`).
    private let wordAndTagPayloadEnums: Set<String>

    /// Whether `typeName` is passed by address whatever its cases.
    func isResilient(_ typeName: String) -> Bool { resilientEnums.contains(typeName) }

    /// Whether `typeName` names a payload enum this image proves is one
    /// word with its tag inside that word: it lowers to one i64, one
    /// integer register.
    func isOneWordPayloadEnum(_ typeName: String) -> Bool {
        oneWordPayloadEnums.contains(typeName) && !resilientEnums.contains(typeName)
    }

    /// Whether `typeName` names a single-payload enum this image proves is
    /// a word-sized integer payload and then a tag byte: it lowers to
    /// `{ i64, i8 }`, the payload in one integer register and the tag in
    /// the next.
    func isWordAndTagPayloadEnum(_ typeName: String) -> Bool {
        wordAndTagPayloadEnums.contains(typeName) && !resilientEnums.contains(typeName)
    }

    public init(byName: [String: [String]?] = [:], byQualifiedName: [String: [String]] = [:],
                importedIntegerBits: [String: Int] = [:], resilientEnums: Set<String> = [],
                oneWordPayloadEnums: Set<String> = [], wordAndTagPayloadEnums: Set<String> = []) {
        self.byName = byName
        self.byQualifiedName = byQualifiedName
        self.importedIntegerBits = importedIntegerBits
        self.resilientEnums = resilientEnums
        self.oneWordPayloadEnums = oneWordPayloadEnums
        self.wordAndTagPayloadEnums = wordAndTagPayloadEnums
    }

    /// Whether `typeName` is an imported C type this image proves an integer
    /// of at most 64 bits: an `NS_ENUM` or `NS_OPTIONS` passes as its raw
    /// value, one register.
    public func isImportedInteger(_ typeName: String) -> Bool {
        importedIntegerBits[typeName] != nil
    }

    private func cases(for typeName: String) -> [String]? {
        // A qualified type may belong to another image. Falling back to a
        // same-named local enum would attach that enum's cases to the foreign
        // type, even though the return signature names the foreign module.
        if typeName.contains(".") { return byQualifiedName[typeName] }
        return byName[typeName] ?? nil
    }

    /// The case name for `tag` of the enum named by `typeName` (which may be
    /// module-qualified, e.g. `Module.Color` or `Module.Outer.Color`), or `nil`
    /// when the enum is unknown, ambiguous, carries payloads, or `tag` is out of
    /// range. The out-of-range guard matters: an unrelated integer that merely
    /// happens to sit in the result register of an enum-typed function must not
    /// be dressed up as a case.
    public func caseName(ofEnum typeName: String, tag: Int) -> String? {
        guard let cases = cases(for: typeName) else { return nil }
        guard tag >= 0, tag < cases.count else { return nil }
        // A record with no name has no case to print. An image built with
        // reflection names off (`-disable-reflection-names`) keeps every
        // record and writes 0 for its name, which reads as the empty string:
        // `k > 3 ? .blue : .green` rendered `(arg0 > 3) ? NoNames.Color. :
        // NoNames.Color.`, one operand for tags 2 and 1. The cases are still
        // counted, so the enum is still one register.
        guard !cases[tag].isEmpty else { return nil }
        return cases[tag]
    }

    /// Whether `typeName` (possibly module-qualified) names a no-payload enum
    /// this image publishes unambiguously — i.e. one whose cases this index can
    /// name — that takes a register. A no-payload enum of two or more cases
    /// is a trivial integer tag in a single register, so this is also the safe
    /// gate for seeding such a parameter as a scalar. One case is zero-sized
    /// and takes none: `oneMid(_ a: Int, _ o: One, _ b: Int)` takes b in x1,
    /// and counted as a register it read `7 * arg0 - arg1` for `a * 7 - b`.
    public func isNoPayloadEnum(_ typeName: String) -> Bool {
        (cases(for: typeName)?.count ?? 0) >= 2
    }

    /// Whether `typeName` names a no-payload enum of exactly one case, which
    /// is zero-sized and passed in no register.
    func isSingleCaseEnum(_ typeName: String) -> Bool {
        cases(for: typeName)?.count == 1
    }

    /// All valid tags must survive a proposed integer projection before that
    /// projection can be hidden in source-level enum comparisons.
    func tagsFit(_ typeName: String, unsignedBits: Int) -> Bool {
        guard unsignedBits > 0, unsignedBits <= 64 else { return false }
        guard let cases = cases(for: typeName), !cases.isEmpty else { return false }
        return unsignedBits == 64 || UInt64(cases.count - 1) < (UInt64(1) << unsignedBits)
    }

    /// The number of enums indexed (unambiguous + ambiguous), for diagnostics.
    public var count: Int { byName.count }

    public static func build(in machO: MachOFile) -> EnumCaseIndex {
        var seen: [String: [String]] = [:]
        var ambiguous: Set<String> = []
        var byQualifiedName: [String: [String]] = [:]
        var ambiguousQualifiedNames: Set<String> = []
        for type in UnrecordedTypes.all(in: machO) {
            guard case .enum(let model) = type else { continue }
            let descriptor = model.descriptor
            // No-payload enums only: a payload enum's tags don't index the case
            // list, so its bare immediate is not a declaration index.
            guard descriptor.numberOfPayloadCases == 0 else { continue }
            guard let name = try? descriptor.name(in: machO.context),
                  let records = try? descriptor.fieldDescriptor(in: machO.context).records(in: machO.context)
            else { continue }
            let cases = records.compactMap { try? $0.fieldName(in: machO.context) }
            // Every case name must have resolved and the count must match the
            // descriptor, or the tag→index mapping has a hole and can't be
            // trusted for any index.
            guard cases.count == records.count,
                  cases.count == descriptor.numberOfCases,
                  !cases.isEmpty
            else { continue }
            if let existing = seen[name], existing != cases {
                ambiguous.insert(name)
            } else {
                seen[name] = cases
            }
            if let qualified = FieldMapBuilder.qualifiedName(of: type, in: machO) {
                if let existing = byQualifiedName[qualified], existing != cases {
                    ambiguousQualifiedNames.insert(qualified)
                }
                byQualifiedName[qualified] = cases
            }
        }
        var byName: [String: [String]?] = [:]
        for (name, cases) in seen {
            byName[name] = ambiguous.contains(name) ? nil : cases
        }
        for name in ambiguousQualifiedNames { byQualifiedName.removeValue(forKey: name) }
        return EnumCaseIndex(byName: byName, byQualifiedName: byQualifiedName,
                             importedIntegerBits: importedIntegerBits(in: machO),
                             resilientEnums: LibraryEvolutionEvidence.resilientEnums(in: machO),
                             oneWordPayloadEnums: oneWordPayloadEnums(in: machO),
                             wordAndTagPayloadEnums: wordAndTagPayloadEnums(in: machO))
    }

    /// The bytes of one integer register.
    static let wordBytes = 8

    /// The qualified names of the payload enums that are one word.
    ///
    /// A payload enum lowers to its payload area as integers and then any
    /// extra tag bits as one more (GenEnum.cpp, the payload strategies'
    /// explosion schema): `Wide { signed(Int); unsigned(UInt) }` is
    /// `{ i64, i8 }`, two registers. One whose whole size is a word and
    /// that has a payload of a whole word has no room for extra tag bits:
    /// the tag is in the payload's spare bits or extra inhabitants, the
    /// value is one i64, and it is one integer register. An `indirect`
    /// case's payload is its box, one pointer, whatever it holds.
    ///
    /// Left out: a one-case enum, which lowers as its payload and so may
    /// be a floating register (`Lone { only(Double) }` is d0), and two
    /// enums that share a qualified name. A generic enum's name here has
    /// no arguments, so no formal's type (`Tree<Swift.Int>`) matches it.
    static func oneWordPayloadEnums(in machO: MachOFile) -> Set<String> {
        var candidates: [(name: String, descriptor: EnumDescriptor)] = []
        for type in UnrecordedTypes.all(in: machO) {
            guard case .enum(let model) = type else { continue }
            let descriptor = model.descriptor
            guard descriptor.numberOfPayloadCases > 0, descriptor.numberOfCases >= 2,
                  let records = try? descriptor.fieldDescriptor(in: machO.context).records(in: machO.context),
                  records.contains(where: { record in
                      record.layout.flags.contains(.isIndirectCase)
                          || (try? record.mangledTypeName(in: machO.context)).flatMap {
                              PayloadEnumCaseIndex.wordScalarTupleArity(mangled: $0.typeString)
                          } == 1
                  }),
                  let qualified = FieldMapBuilder.qualifiedName(of: type, in: machO)
            else { continue }
            candidates.append((qualified, descriptor))
        }
        // Most images have none, and the calculator is not free to build.
        guard !candidates.isEmpty, let calculator = try? StaticLayoutCalculator(machO: machO) else { return [] }
        return oneWordNames(candidates.map { name, descriptor in
            (name, (try? calculator.typeLayout(forDescriptor: .enum(descriptor)))?.size)
        })
    }

    /// The candidates whose size is one word, less any name two of them
    /// share: which enum a formal of that name is cannot be told.
    static func oneWordNames(_ candidates: [(name: String, size: Int?)]) -> Set<String> {
        names(candidates, ofSize: wordBytes)
    }

    /// The candidates of exactly `bytes` bytes, less any name two of them
    /// share.
    static func names(_ candidates: [(name: String, size: Int?)], ofSize bytes: Int) -> Set<String> {
        var found: Set<String> = [], seen: Set<String> = [], repeated: Set<String> = []
        for (name, size) in candidates {
            if !seen.insert(name).inserted { repeated.insert(name) }
            if size == bytes { found.insert(name) }
        }
        return found.subtracting(repeated)
    }

    /// The standard word scalars a payload record may name through a
    /// symbolic reference.
    static let wordScalarPayloadTypes: Set<String> = [
        "Swift.Int", "Swift.UInt", "Swift.Int64", "Swift.UInt64", "Swift.Double",
    ]

    /// The qualified names of the payload enums that are a word and a tag
    /// byte.
    ///
    /// One payload case whose payload is a single word-sized standard
    /// scalar, any number of empty cases, and a size of nine bytes: the
    /// payload has no extra inhabitant to spend (an `Int`, a `UInt64`, a
    /// `Double`), so the empty cases take one extra tag byte after it
    /// (GenEnum.cpp, the single-payload strategy: the payload's bits as one
    /// integer, then the extra tag bits). `E { value(UInt64); absent }`
    /// is `{ i64, i8 }`, as `UInt64?` is: x0 and w1, and the formal after
    /// it is x2. The size is the proof. A pointer payload has extra
    /// inhabitants and the enum is eight bytes; an `indirect` case is its
    /// box.
    ///
    /// Several payload cases, each a word scalar, lower the same way
    /// (the multi-payload strategy: the payload area as integer chunks,
    /// then the extra tag byte, with no common spare bits to use):
    /// `Pair { a(UInt64); b(UInt64); empty }` is `{ i64, i8 }` too. Only
    /// the footprint is claimed; the tag's meaning differs between the
    /// two strategies. A narrower payload beside a word one is left out.
    ///
    /// Left out, as `oneWordPayloadEnums(in:)` leaves them: two enums that
    /// share a qualified name, and a generic enum.
    static func wordAndTagPayloadEnums(in machO: MachOFile) -> Set<String> {
        // A payload record names its type in mangled text (`Sd`) or, for a
        // type another image defines (`Swift.UInt64`), through a symbolic
        // reference, which is resolved before its name is compared.
        func isWordScalarPayload(_ record: FieldRecord) -> Bool {
            guard let mangled = try? record.mangledTypeName(in: machO.context) else { return false }
            if PayloadEnumCaseIndex.wordScalarTupleArity(mangled: mangled.typeString) == 1 { return true }
            guard let node = try? SymbolicDemangler.demangleType(for: mangled, in: machO.context) else { return false }
            return wordScalarPayloadTypes.contains(node.print(using: .default))
        }
        var candidates: [(name: String, descriptor: EnumDescriptor)] = []
        for type in UnrecordedTypes.all(in: machO) {
            guard case .enum(let model) = type else { continue }
            let descriptor = model.descriptor
            guard descriptor.numberOfPayloadCases >= 1, descriptor.numberOfCases >= 2,
                  let records = try? descriptor.fieldDescriptor(in: machO.context).records(in: machO.context),
                  records.count == descriptor.numberOfCases,
                  !records.contains(where: { $0.layout.flags.contains(.isIndirectCase) }),
                  records.count(where: { isWordScalarPayload($0) }) == descriptor.numberOfPayloadCases,
                  let qualified = FieldMapBuilder.qualifiedName(of: type, in: machO)
            else { continue }
            candidates.append((qualified, descriptor))
        }
        guard !candidates.isEmpty, let calculator = try? StaticLayoutCalculator(machO: machO) else { return [] }
        return names(candidates.map { name, descriptor in
            (name, (try? calculator.typeLayout(forDescriptor: .enum(descriptor)))?.size)
        }, ofSize: wordBytes + 1)
    }

    /// Imported types the image's foreign metadata proves integers. A foreign
    /// type's metadata candidate is its value witness table pointer, then its
    /// kind, then its descriptor (swift/include/swift/ABI/Metadata.h,
    /// `TargetForeignTypeMetadata`); an imported integer enum or option set
    /// shares the builtin integer's table, which the loader binds:
    /// `_$sBi64_WV` for `NSComparisonResult`, an `NSInteger`. Standalone files
    /// with chained fixups only; a name two candidates give different widths
    /// is left out.
    static func importedIntegerBits(in machO: MachOFile) -> [String: Int] {
        guard machO.cache == nil, let fixups = machO.dyldChainedFixups, let starts = fixups.startsInImage,
              let base = machO.segments.first(where: { $0.segmentName == "__TEXT" })?.virtualMemoryAddress
        else { return [:] }
        // Keyed by the name a signature demangles to, which for an imported
        // type is its C name (`__C.NSComparisonResult`), where the
        // descriptor's own name is the Swift one (`ComparisonResult`).
        var descriptors: [Int: String] = [:]
        for type in UnrecordedTypes.all(in: machO) {
            let wrapper: TypeContextDescriptorWrapper = switch type {
            case .enum(let m): .enum(m.descriptor)
            case .struct(let m): .struct(m.descriptor)
            case .class(let m): .class(m.descriptor)
            }
            guard let node = try? SymbolicDemangler.demangleContext(for: .type(wrapper), in: machO.context)
            else { continue }
            let name = node.print(using: .default)
            guard name.hasPrefix("__C.") else { continue }
            descriptors[SwiftDeclarationDumper.descriptorOffset(of: type)] = name
        }
        guard !descriptors.isEmpty else { return [:] }
        let table = Disassembler.ChainedFixupTable()
        var bits: [String: Int] = [:]
        var conflicting: Set<String> = []
        let imports = fixups.imports
        let slotOffsets = ChainedFixupSlotOffsets(of: machO)
        for segment in fixups.startsInSegments(of: starts) {
            for (offset, pointer) in fixups.slots(of: segment, in: machO, at: slotOffsets) {
                guard pointer.fixupInfo.bind != nil,
                      let (ordinal, _) = pointer.bindOrdinalAndAddend(for: machO),
                      imports.indices.contains(ordinal),
                      let symbol = fixups.symbolName(for: imports[ordinal].info.nameOffset),
                      let width = builtinIntegerWidth(ofWitnessTable: symbol)
                else { continue }
                // Struct (0x200) or enum (0x201) metadata.
                guard let kind = UnrecordedTypes.read(offset + 8, as: UInt64.self, in: machO),
                      kind == 0x200 || kind == 0x201,
                      let target = table.rebaseTarget(at: UInt64(offset + 16), in: machO),
                      let fileOffset = machO.storedFileOffset(of: UInt64(base) + target),
                      let name = descriptors[Int(fileOffset)]
                else { continue }
                if let existing = bits[name], existing != width { conflicting.insert(name) }
                bits[name] = width
            }
        }
        for name in conflicting { bits.removeValue(forKey: name) }
        return bits
    }

    /// N for `_$sBiN_WV` (the value witness table of `Builtin.IntN`), N a
    /// power of two from 8 to 64.
    static func builtinIntegerWidth(ofWitnessTable symbol: String) -> Int? {
        guard symbol.hasPrefix("_$sBi"), symbol.hasSuffix("_WV"),
              let width = Int(symbol.dropFirst("_$sBi".count).dropLast("_WV".count)),
              [8, 16, 32, 64].contains(width)
        else { return nil }
        return width
    }
}
