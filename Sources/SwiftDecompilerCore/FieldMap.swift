import Foundation
import MachOKit
import MachOSwiftSection
import SwiftLayout
// `SymbolicDemangler` is SPI, as in MetadataSymbolizer: safe while
// MachOSwiftSection is exact-pinned; re-check it at each bump.
@_spi(Internals) import SwiftInspection
import Demangling

/// What a memory access at a given offset into a Swift value resolves to.
public enum FieldHit: Sendable, Equatable {
    /// The access covers exactly one field.
    case whole(name: String, typeMangledName: String)
    /// The access lands strictly inside one field (a sub-word read of an Int, or
    /// one half of a two-word value).
    case part(name: String, typeMangledName: String, subOffset: Int, bytes: Int)
    /// The access spans more than one field. `Swift.String` is 16 bytes and
    /// arrives as `ldp x8, x9, [x0, #0x10]`, so this is not an edge case — a
    /// size-gated point lookup would reject its own headline example.
    case spans(names: [String])

    /// A rendered access path, e.g. `name` or `origin[0..8]`.
    public var rendered: String {
        switch self {
        case .whole(let name, _): return name
        case .part(let name, _, let subOffset, let bytes):
            return subOffset == 0 ? name : "\(name)[\(subOffset)..<\(subOffset + bytes)]"
        case .spans(let names): return names.joined(separator: "+")
        }
    }
}

/// Why an offset could not be named. Every one of these is a reason to print
/// nothing rather than to guess.
///
/// Modelled as a `Result` failure rather than an optional so that "I don't know"
/// is a value the type system forces every consumer to handle, with the concrete
/// reason attached. This is the one place `never invent` typechecks.
public enum FieldLookupFailure: Error, Sendable, Equatable {
    /// Past the end of the instance. Not decoration: `ManagedBuffer` and
    /// `_ContiguousArrayStorage` tail-allocate, so an access into the element
    /// area would otherwise land inside the header's last field range and
    /// resolve to a real field name of a real type.
    case pastInstanceSize(instanceSize: Int)
    /// At or past the first field this type could not lay out. Offsets are only
    /// trustworthy as a *prefix*: SwiftLayout stops computing at the first
    /// unresolvable field, and every subsequent offset is then unknown, not
    /// merely unlabelled.
    case pastTrustedPrefix(limit: Int, reason: String)
    /// Inside the instance and inside the trusted prefix, but in no field —
    /// alignment padding.
    case padding
    /// The type has no usable layout at all.
    case noLayout(reason: String)
}

/// A reverse index from byte offset to stored property, for one Swift type.
///
/// This is the primitive behind the project's one real differentiator: turning
/// `ldr x8, [x0, #0x10]` into `self.name`. The offsets come from
/// `__swift5_fieldmd` metadata and are computed offline — they are runtime-exact
/// and, unlike method signatures, they **survive stripping completely**.
///
/// For classes the offsets already include the superclass prefix, so a raw
/// `[x0, #N]` displacement maps directly with no adjustment.
public struct FieldMap: Sendable {
    public let typeName: String
    /// Total instance size in bytes.
    public let instanceSize: Int
    /// The first offset that is NOT trustworthy.
    ///
    /// SwiftLayout resolves fields in declaration order and gives up at the
    /// first one it cannot lay out (a resilient cross-module type, an
    /// existential, an unsubstituted generic). Every field after that has an
    /// offset that is *unknown*, not merely unnamed — so naming anything at or
    /// past this limit would be a fabrication.
    public let trustedOffsetLimit: Int
    /// Why the trusted prefix ends where it does, when it ends early.
    public let trustLimitReason: String?

    /// Sorted, non-overlapping `[start, end)` ranges of the trusted fields.
    private let ranges: [(range: Range<Int>, name: String, typeMangledName: String)]

    /// Each Swift field's type, printed from its field record with symbolic
    /// references resolved (`FieldWrites.FieldPair`), by field name. A field
    /// whose type does not demangle has none. Empty for Objective-C maps.
    public private(set) var fieldTypeNames: [String: String] = [:]

    /// Whether the type's descriptor is generic (its context flags say
    /// so). A method of a generic type takes the type's metadata after its
    /// formals, where a concrete value type's `self` words go. Nil for a map
    /// built without a descriptor.
    public internal(set) var isGeneric: Bool?

    /// Whether the type is a struct, as opposed to a class or an enum. Only
    /// a struct is passed as its fields: a class is a reference in x20, and
    /// its fields start at 0x10. Nil for a map built without a descriptor.
    public internal(set) var isStruct: Bool?

    /// Whether the type may be resilient: an exported struct its value
    /// witness table does not prove `@frozen`, or an enum with case
    /// descriptors, of an image compiled with library evolution
    /// (`LibraryEvolutionEvidence`). Such a type is passed and returned by
    /// address, so nothing lowers it to registers. Its field offsets are
    /// still exact: inside its own module the layout is fixed.
    public internal(set) var mayBeResilient = false

    /// A field's type for display: its mangled name (`Si`), unless the
    /// mangling holds a symbolic reference, a byte from 0x01 to 0x1F and a
    /// relative offset into the binary. Printed raw that was control bytes
    /// (61% of SwiftUI's fields, `center: ^A…` on the fixtures). Such a type
    /// shows the name the reference resolves to, or `?` when it does not.
    public static func printableTypeName(mangled: String, resolved: String?) -> String {
        guard mangled.unicodeScalars.contains(where: { (0x01...0x1F).contains($0.value) }) else { return mangled }
        return resolved ?? "?"
    }

    /// This map with the field types `FieldMapBuilder` resolved.
    func withFieldTypeNames(_ names: [String: String]) -> FieldMap {
        var map = self
        map.fieldTypeNames = names
        return map
    }

    /// Build from a resolved aggregate layout.
    ///
    /// Only `.computed` fields are indexed, and only the leading run of them:
    /// the first unresolved field closes the trusted prefix.
    public init(typeName: String, layout: AggregateFieldLayout) {
        self.typeName = typeName
        self.instanceSize = layout.size

        var ranges: [(Range<Int>, String, String)] = []
        var limit = layout.size
        var reason: String?
        for field in layout.fields {
            guard case .computed = field.resolution else {
                // The prefix ends here. Everything from this field onward has an
                // offset SwiftLayout could not compute.
                limit = field.offset
                reason = Self.describe(field.resolution)
                break
            }
            // A field with no size can't be given a range; treat it as opaque
            // but keep the prefix open, since its offset is still computed.
            guard let bytes = field.layout?.size, bytes > 0 else { continue }
            ranges.append((field.offset ..< (field.offset + bytes), field.fieldName, field.typeMangledName))
        }
        self.trustedOffsetLimit = limit
        self.trustLimitReason = reason
        self.ranges = ranges.sorted { $0.0.lowerBound < $1.0.lowerBound }
    }

    /// Build a fully-known field map from an ABI that publishes concrete field
    /// offsets and encodings directly. Objective-C ivar metadata is such an ABI:
    /// every `ivar_t` carries an absolute instance offset, and its encoded type
    /// gives the storage size for ordinary scalar, object, pointer, array, and
    /// aggregate ivars.
    ///
    /// Unlike the Swift-layout initializer, there is no unresolved suffix here:
    /// fields whose encoded size cannot be established are omitted individually
    /// instead of making later absolute offsets untrustworthy.
    init(
        typeName: String,
        instanceSize: Int,
        fields: [(offset: Int, bytes: Int, name: String, typeEncoding: String)]
    ) {
        self.typeName = typeName
        self.instanceSize = instanceSize
        self.trustedOffsetLimit = instanceSize
        self.trustLimitReason = nil
        self.ranges = fields.compactMap { field in
            // `bytes` comes from an encoding in the file and can be near
            // `Int.max`; comparing it to the room left cannot overflow.
            guard field.offset >= 0, field.bytes > 0,
                  field.offset < instanceSize,
                  field.bytes <= instanceSize - field.offset
            else { return nil }
            return (
                field.offset ..< (field.offset + field.bytes),
                field.name,
                field.typeEncoding
            )
        }.sorted { $0.0.lowerBound < $1.0.lowerBound }
    }

    /// Why an access to a field whose record has no name is not named.
    static let unnamedFieldReason = "the field's record has no name (reflection names are off)"

    /// Resolve a memory access.
    ///
    /// A **range** query, not a point query: the access width matters, because a
    /// 16-byte `Swift.String` is loaded as a register pair and a `ldrb` reads one
    /// byte out of the middle of an `Int`.
    public func lookup(offset: Int, bytes: Int) -> Result<FieldHit, FieldLookupFailure> {
        guard offset >= 0, bytes > 0 else { return .failure(.padding) }
        let (end, overflow) = offset.addingReportingOverflow(bytes)
        guard !overflow else { return .failure(.pastInstanceSize(instanceSize: instanceSize)) }
        // Trusted-prefix first, and deliberately so. When the layout gave up
        // early, `instanceSize` is itself understated (a Widget whose second
        // field is a resilient `Foundation.Date` reports size 16, not 48), so
        // blaming the instance size would name a number that is also wrong. The
        // actionable reason is the field that could not be laid out.
        if let reason = trustLimitReason, end > trustedOffsetLimit {
            return .failure(.pastTrustedPrefix(limit: trustedOffsetLimit, reason: reason))
        }
        guard end <= instanceSize else { return .failure(.pastInstanceSize(instanceSize: instanceSize)) }
        guard end <= trustedOffsetLimit else {
            return .failure(.pastTrustedPrefix(limit: trustedOffsetLimit, reason: trustLimitReason ?? "unresolved"))
        }
        guard !ranges.isEmpty else { return .failure(.noLayout(reason: trustLimitReason ?? "no fields")) }

        let access = offset ..< end
        let touched = ranges.filter { $0.range.overlaps(access) }
        guard let first = touched.first else { return .failure(.padding) }
        // A field whose record has no name cannot be named. An image built
        // with reflection names off (`-disable-reflection-names`) keeps each
        // field's offset and type and writes 0 for its name, which reads as
        // the empty string: `Double(a) + b + Double(c)` rendered three
        // different fields as `self.`, and a store `self. = …`.
        guard touched.allSatisfy({ !$0.name.isEmpty }) else {
            return .failure(.noLayout(reason: Self.unnamedFieldReason))
        }
        if touched.count > 1 {
            // A spanning name is meaningful only when the access covers whole,
            // adjacent fields. Otherwise it includes padding or only fragments
            // of fields, and joining their names would conceal those bytes.
            guard access.lowerBound == first.range.lowerBound,
                  access.upperBound == touched.last!.range.upperBound,
                  zip(touched, touched.dropFirst()).allSatisfy({ pair in
                      pair.0.range.upperBound == pair.1.range.lowerBound
                  })
            else { return .failure(.padding) }
            return .success(.spans(names: touched.map(\.name)))
        }

        // An access that starts inside a field but runs past its end reads
        // padding or the next field's bytes: it is not part of this one.
        guard first.range.lowerBound <= access.lowerBound,
              access.upperBound <= first.range.upperBound
        else { return .failure(.padding) }

        if access.lowerBound == first.range.lowerBound && access.upperBound == first.range.upperBound {
            return .success(.whole(name: first.name, typeMangledName: first.typeMangledName))
        }
        return .success(.part(
            name: first.name,
            typeMangledName: first.typeMangledName,
            subOffset: access.lowerBound - first.range.lowerBound,
            bytes: bytes
        ))
    }

    /// Every trusted field, in offset order — for `swiftdc layout`.
    public var fields: [(offset: Int, bytes: Int, name: String, typeMangledName: String)] {
        ranges.map { ($0.range.lowerBound, $0.range.count, $0.name, $0.typeMangledName) }
    }

    /// Field offsets when this type is a small homogeneous floating-point
    /// aggregate — 1–4 fields, all `Double` (or all `Float`), packed contiguously
    /// from offset 0 with no gaps. Such a value is passed in consecutive SIMD
    /// registers (an HFA), so a method can decompose `self`/an argument onto
    /// `d0…`. Nil for any other shape, so a non-HFA type never triggers the
    /// register-decomposition path.
    public var homogeneousFloatFieldOffsets: [Int]? {
        guard !mayBeResilient else { return nil }
        let members = fields.sorted { $0.offset < $1.offset }
        guard (1...4).contains(members.count) else { return nil }
        // Double mangles as `Sd`, Float as `Sf`; both are single scalars whose
        // storage size matches the element width.
        let elementBytes: Int
        if members.allSatisfy({ $0.typeMangledName == "Sd" && $0.bytes == 8 }) {
            elementBytes = 8
        } else if members.allSatisfy({ $0.typeMangledName == "Sf" && $0.bytes == 4 }) {
            elementBytes = 4
        } else {
            return nil
        }
        // Contiguous from 0, no padding — a genuine HFA, not a padded struct.
        for (index, member) in members.enumerated() where member.offset != index * elementBytes {
            return nil
        }
        return members.map(\.offset)
    }

    /// Field offsets when this type is a small struct passed in GENERAL registers:
    /// 1–4 word-sized (8-byte) `Int`/`UInt` fields packed contiguously from offset
    /// 0 (total ≤ 32 bytes). The Swift convention explodes such an all-integer
    /// value across the first four argument registers `x0…x3` — field at offset
    /// `8·n` arrives in `x{n}` (confirmed: a 4-field struct's `.failed.getter`,
    /// field +0x18, is `mov x0, x3; ret`). So a getter can read `self.field`
    /// directly from its register, and `Point.sum` reads `self.x + self.y`. The
    /// four-field cap is the ABI's own: a fifth word spills the whole value to an
    /// indirect `x20` pointer, which the `[x20]` guard in the decomposer catches.
    /// Nil for any other shape — sub-word packing, references (ARC), floats (an
    /// HFA), mixed integer/float (which would mis-map `x{n}` onto the SIMD bank),
    /// or a struct too large for registers all bail, so nothing outside this exact
    /// ABI shape triggers the decomposition.
    public var wordIntegerFieldOffsetsInRegisters: [Int]? {
        guard !mayBeResilient else { return nil }
        let members = fields.sorted { $0.offset < $1.offset }
        guard (1...4).contains(members.count),
              members.allSatisfy({ $0.bytes == 8 && ($0.typeMangledName == "Si" || $0.typeMangledName == "Su") })
        else { return nil }
        for (index, member) in members.enumerated() where member.offset != index * 8 {
            return nil
        }
        return members.map(\.offset)
    }

    /// Whether the fields of a layout, in offset order, leave no room for
    /// bytes this map does not describe in the 8-byte unit of the last one:
    /// the layout is complete, or its last field ends on a unit boundary.
    static func lastUnitIsWhole(_ members: [(offset: Int, bytes: Int)], stoppedEarly: Bool) -> Bool {
        guard stoppedEarly, let last = members.last else { return true }
        return (last.offset + last.bytes) % 8 == 0
    }

    /// Each field and its register bank when this struct is passed as
    /// separate scalars of mixed banks: 1–4 fields, each an integer, Bool,
    /// `Double` or `Float`, each alone in its own 8-byte unit. The Swift
    /// convention gives each field the next register of its own bank, after
    /// the formal parameters: `{ i: Int, d: Double, n: Int32 }` arrives as
    /// x0, d0, w1, and after formals `(k: Int, x: Double)` as x1, d1, w2
    /// (measured, `M.A.s()` and `M.A.t(_:_:)`). Two fields in one 8-byte
    /// unit are merged into one register (`{ Int32, Int32 }` is x0), and a
    /// fifth field passes the whole value by address in x20, so both decline.
    /// Nil for references, nested aggregates, and anything else.
    public var mixedScalarFieldBanksInRegisters: [(offset: Int, isFloat: Bool)]? {
        guard !mayBeResilient else { return nil }
        let members = fields.sorted { $0.offset < $1.offset }
        // A class instance goes in x20, never as its fields (`isStruct`).
        guard isStruct == true, (1...4).contains(members.count) else { return nil }
        // A layout that stopped early has bytes after its last trusted field
        // that nothing here describes, and the lowering merges integers by
        // 8-byte unit, not by field. A last field that ends inside a unit
        // may share its register with them: `SS { lo: Int32; r:
        // ClosedRange<Int8> }` is one register, r in its bits 32..47, and
        // `Int(r.upperBound)` rendered `(self.lo << 16) >>ˢ 56`.
        guard Self.lastUnitIsWhole(members.map { ($0.offset, $0.bytes) }, stoppedEarly: trustLimitReason != nil)
        else { return nil }
        let integers: Set<String> = [
            "Si", "Su", "Sb", "Swift.Int", "Swift.UInt", "Swift.Bool", "s5Int32V", "s6UInt32V", "s5Int16V",
            "s6UInt16V", "s4Int8V", "s5UInt8V", "Swift.Int32", "Swift.UInt32", "Swift.Int16", "Swift.UInt16", "Swift.Int8", "Swift.UInt8",
            // `Int64` and `UInt64` are one i64 each, as `Int` and `UInt` are.
            // Only the resolved spelling: no fixture's field record carries
            // the mangled one, so it stays declined until one does.
            "Swift.Int64", "Swift.UInt64",
        ]
        var units = Set<Int>()
        var result: [(offset: Int, isFloat: Bool)] = []
        for member in members {
            // A standard-library type can be a symbolic reference
            // (`Int32` is `\u{02}…`): read its resolved name.
            let type = Self.printableTypeName(mangled: member.typeMangledName, resolved: fieldTypeNames[member.name])
            let isFloat: Bool
            switch type {
            case "Sd" where member.bytes == 8, "Swift.Double" where member.bytes == 8,
                 "Sf" where member.bytes == 4, "Swift.Float" where member.bytes == 4: isFloat = true
            case let name where integers.contains(name) && member.bytes <= 8: isFloat = false
            default: return nil
            }
            let unit = member.offset / 8
            guard (member.offset + member.bytes - 1) / 8 == unit, units.insert(unit).inserted else { return nil }
            result.append((member.offset, isFloat))
        }
        return result
    }

    private static func describe(_ resolution: FieldResolution) -> String {
        guard case .unknown(let reason) = resolution else { return "computed" }
        return "\(reason)"
    }
}

/// Builds `FieldMap`s for every nominal type in an image.
public enum FieldMapBuilder {
    /// Index a binary's types by name.
    ///
    /// Single-image only. `ImageUniverse.dependencyClosure` exists to resolve
    /// resilient cross-module field types through the shared cache, and would in
    /// principle extend the trusted prefix past a `Foundation.Date` field — but
    /// it **traps** (`Fatal error: Not enough bits to represent the passed
    /// value`, an uncatchable fatalError) on exactly those inputs: measured on
    /// Foundation from the host cache, and on a local binary with a resilient
    /// `Date`/`UUID` field. Since it either crashes or changes nothing, it is
    /// not wired up. The single-image path degrades honestly instead, reporting
    /// the field it could not lay out.
    /// Whether a type with no laid-out fields is a struct that has none.
    /// The type's own context descriptor counts its stored properties
    /// (`NumFields`), whatever reflection metadata the image kept: a
    /// struct built without property reflection lays out no fields either
    /// and is not empty. A generic struct's layout depends on its
    /// arguments; a class is an instance; an enum has cases, not fields.
    static func isProvenEmptyStruct(_ type: TypeContextWrapper, layout: AggregateFieldLayout) -> Bool {
        guard case .struct(let model) = type else { return false }
        return isProvenEmptyStruct(
            fieldCount: Int(model.descriptor.layout.numFields), isGeneric: model.descriptor.layout.flags.isGeneric,
            laidOutFields: layout.fields.count, size: layout.size)
    }

    static func isProvenEmptyStruct(fieldCount: Int, isGeneric: Bool, laidOutFields: Int, size: Int) -> Bool {
        fieldCount == 0 && !isGeneric && laidOutFields == 0 && size == 0
    }

    public static func build(in machO: MachOFile) throws -> [String: FieldMap] {
        let calculator = try StaticLayoutCalculator(machO: machO)
        let exportedTypes = LibraryEvolutionEvidence.exportedTypes(in: machO)
        let resilientEnums = exportedTypes.isEmpty ? [] : LibraryEvolutionEvidence.resilientEnums(in: machO)
        let frozenStructs = exportedTypes.isEmpty
            ? [] : LibraryEvolutionEvidence.frozenStructs(among: exportedTypes, in: machO)

        var built: [(name: String, qualified: String?, map: FieldMap)] = []
        for type in UnrecordedTypes.all(in: machO) {
            guard let descriptor = Self.contextDescriptor(of: type),
                  let name = Self.name(of: type, in: machO)
            else { continue }
            // Per-type isolation: one type that fails to lay out must not take
            // the whole image with it.
            guard let layout = try? calculator.fieldLayout(of: descriptor),
                  !layout.fields.isEmpty || Self.isProvenEmptyStruct(type, layout: layout)
            else { continue }
            var map = FieldMap(typeName: name, layout: layout)
                .withFieldTypeNames(Self.fieldTypeNames(of: type, in: machO))
            map.isGeneric = switch type {
            case .enum(let model): model.descriptor.layout.flags.isGeneric
            case .struct(let model): model.descriptor.layout.flags.isGeneric
            case .class(let model): model.descriptor.layout.flags.isGeneric
            }
            if case .struct = type { map.isStruct = true } else { map.isStruct = false }
            let qualified = Self.qualifiedName(of: type, in: machO)
            switch type {
            // A class is a reference whatever its module's resilience.
            case .class: break
            // An exported struct is resilient unless its value witness
            // table proves it `@frozen`. Without a qualified name there is
            // no table to ask.
            case .struct:
                map.mayBeResilient = qualified.map { exportedTypes.contains($0) && !frozenStructs.contains($0) }
                    ?? !exportedTypes.isEmpty
            // An enum is resilient exactly when its cases have descriptors.
            case .enum: map.mayBeResilient = qualified.map(resilientEnums.contains) ?? !exportedTypes.isEmpty
            }
            built.append((name, qualified, map))
        }
        var maps = resolvingSimpleNameCollisions(built.map { ($0.name, $0.map) })
        // Also index each type by its FULLY-QUALIFIED name (`Module.Outer.Type`).
        // Qualified names are unique, so a caller that already resolved a qualified
        // self-type (the register-decomposition path names `Module.…​.Type`) finds
        // its OWN map even when the simple name collided and was dropped above —
        // recovering the correct fields the collision guard would otherwise decline.
        // The bare/simple-name path is unchanged: it never keys on a dotted name.
        for entry in built {
            guard let qualified = entry.qualified else { continue }
            maps[qualified] = entry.map
        }
        return maps
    }

    /// Index the built maps by simple name, DROPPING any name that two distinct
    /// nominal types claim with different layouts.
    ///
    /// Maps are keyed by the descriptor's SIMPLE name, and an unqualified
    /// receiver resolves through that key — so two
    /// distinct types sharing a simple name (`FatArch.Layout` vs `MachHeader.Layout`,
    /// a plain-struct `Options` vs a dependency's OptionSet `Options`) collide on one
    /// key. Whichever is built last would otherwise win, and a getter for any of the
    /// others then names the WRONG type's fields (`Options.showCImportedTypes` → the
    /// OptionSet's `self.rawValue`). A name that resolves to two DIFFERENT layouts is
    /// ambiguous and dropped, so an ambiguous self-type declines rather than
    /// fabricating one claimant's fields under another's name. Isolated here so the
    /// rule is testable without a binary.
    ///
    /// This is the simple-name half of the rule. The precise recovery shipped
    /// alongside it: `buildMaps` also installs a QUALIFIED key per type, so a
    /// receiver whose fully-qualified name is known resolves to its own layout
    /// even when its simple name collided and was dropped here. Dropping is
    /// therefore the fallback for an unqualified receiver, not the only outcome.
    /// See docs/research/field-map-name-collision.md.
    static func resolvingSimpleNameCollisions(
        _ built: [(name: String, map: FieldMap)]
    ) -> [String: FieldMap] {
        var maps: [String: FieldMap] = [:]
        var signature: [String: String] = [:]
        var ambiguous: Set<String> = []
        for (name, map) in built {
            let sig = "\(map.instanceSize):"
                + map.fields.map { "\($0.offset).\($0.name)" }.joined(separator: ",")
            if let previous = signature[name], previous != sig {
                ambiguous.insert(name)
            } else {
                signature[name] = sig
            }
            maps[name] = map
        }
        for name in ambiguous { maps.removeValue(forKey: name) }
        return maps
    }

    /// Each stored field's type as its record names it, symbolic references
    /// resolved: a field of a type in the same module records `\u{01}` and an
    /// offset, which is no name until resolved.
    private static func fieldTypeNames(of type: TypeContextWrapper, in machO: MachOFile) -> [String: String] {
        let records: [FieldRecord]
        switch type {
        case .struct(let model): records = (try? model.descriptor.fieldDescriptor(in: machO.context).records(in: machO.context)) ?? []
        case .class(let model): records = (try? model.descriptor.fieldDescriptor(in: machO.context).records(in: machO.context)) ?? []
        case .enum: return [:]
        }
        var names: [String: String] = [:]
        for record in records {
            // The types are kept by field name, so a record with no name
            // (reflection names off) has no entry: every such record shares
            // the empty name, and the last one's type stood for all of them.
            // `Box { a: Int8; p: Int; tint: Color }` listed `+0x10 1B :
            // NoNames.Color` for the Int8.
            guard let field = try? record.fieldName(in: machO.context), !field.isEmpty,
                  let mangled = try? record.mangledTypeName(in: machO.context),
                  let demangled = try? SymbolicDemangler.demangleType(for: mangled, in: machO.context),
                  let node = try? ExtendedExistentials.resolve(demangled)
            else { continue }
            let printed = node.print(using: .default)
            if !printed.isEmpty { names[field] = printed }
        }
        return names
    }

    private static func contextDescriptor(of type: TypeContextWrapper) -> TypeContextDescriptorWrapper? {
        switch type {
        case .enum(let model): return .enum(model.descriptor)
        case .struct(let model): return .struct(model.descriptor)
        case .class(let model): return .class(model.descriptor)
        }
    }

    private static func name(of type: TypeContextWrapper, in machO: MachOFile) -> String? {
        switch type {
        case .enum(let model): return try? model.descriptor.name(in: machO.context)
        case .struct(let model): return try? model.descriptor.name(in: machO.context)
        case .class(let model): return try? model.descriptor.name(in: machO.context)
        }
    }

    /// Fully-qualified name (`Module.Outer.Type`) by walking the descriptor's
    /// parent context chain to the module. Nil when a link is a symbol, an
    /// extension, or an anonymous/opaque context (no clean qualified name), so a
    /// caller falls back to the simple name rather than a fabricated one.
    static func qualifiedName(of type: TypeContextWrapper, in machO: MachOFile) -> String? {
        guard let own = name(of: type, in: machO) else { return nil }
        var components = [own]
        var next: SymbolOrElement<ContextWrapper>?
        switch type {
        case .enum(let m): next = try? m.parent(in: machO.context)
        case .struct(let m): next = try? m.parent(in: machO.context)
        case .class(let m): next = try? m.parent(in: machO.context)
        }
        var hops = 0
        while let link = next, hops < 16 {
            hops += 1
            guard case .element(let wrapper) = link else { return nil }
            switch wrapper {
            case .module(let module):
                guard let name = try? module.descriptor.name(in: machO.context) else { return nil }
                components.append(name)
                return components.reversed().joined(separator: ".")
            case .type(let parentType):
                guard let name = name(of: parentType, in: machO) else { return nil }
                components.append(name)
                next = try? wrapper.parent(in: machO.context)
            default:
                return nil   // extension / anonymous / protocol / opaque — can't qualify
            }
        }
        return nil
    }
}
