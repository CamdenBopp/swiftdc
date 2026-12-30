import Foundation
import MachOKit
import MachOKitExtensions
import MachOObjCSection
import ObjCDump

/// A concrete Objective-C method implementation recovered from runtime
/// metadata. Unlike a protocol method description, this has a non-zero IMP and
/// therefore names executable code even after the symbol table is stripped.
public struct ObjCMethodBinding: Sendable, Equatable {
    /// Runtime class receiving the method. Categories keep this separate from
    /// `ownerName` so ivars can still be looked up on the underlying class.
    public let className: String
    public let categoryName: String?
    public let selector: String
    public let typeEncoding: String
    public let isClassMethod: Bool
    /// Header-style declaration decoded from the Objective-C type encoding.
    public let signature: String

    public init(
        className: String,
        categoryName: String? = nil,
        selector: String,
        typeEncoding: String,
        isClassMethod: Bool,
        signature: String
    ) {
        self.className = className
        self.categoryName = categoryName
        self.selector = selector
        self.typeEncoding = typeEncoding
        self.isClassMethod = isClassMethod
        self.signature = signature
    }

    /// `Class(Category)` for a category, otherwise `Class`.
    public var ownerName: String {
        categoryName.map { "\(className)(\($0))" } ?? className
    }

    /// The conventional debugger/class-dump spelling, e.g.
    /// `-[SDWidget setLabel:]` or `+[Factory make]`.
    public var displayName: String {
        "\(isClassMethod ? "+" : "-")[\(ownerName) \(selector)]"
    }

    /// Objective-C's two hidden arguments are `self` and `_cmd`; explicit
    /// arguments are exactly the selector's colon count.
    public var argumentCount: Int { selector.filter { $0 == ":" }.count }

    /// Whether the runtime method encoding declares a void return. Qualifiers
    /// may precede the first type code; stack offsets begin only after it.
    public var returnsVoid: Bool {
        typeEncoding.first { !"rnNoORVA".contains($0) } == "v"
    }

    /// Whether the encoding declares a floating scalar returned whole in v0.
    /// Darwin arm64's `long double` (`D`) has the same 64-bit ABI as `double`.
    var returnsOneFloat: Bool {
        let code = typeEncoding.first { !"rnNoORVA".contains($0) }
        return code == "d" || code == "f" || code == "D"
    }

    /// Whether the encoding declares a struct returned in v registers (one
    /// of one to four floats), of which v0 is only the first field, or a
    /// struct this cannot classify.
    var returnsFloatAggregate: Bool {
        guard let type = ObjCArgumentABI.returnType(encoding: typeEncoding),
              type.hasPrefix("{") || type.hasPrefix("(")
        else { return false }
        switch ObjCArgumentABI.aggregate(type) {
        case .composite?, .byReference?: return false
        default: return true
        }
    }

    /// Objective-C initializer families are defined by selector spelling. This
    /// metadata fact is enough to model `self = [super init…]` without relying
    /// on a symbol-table name that stripping removes.
    public var isInitializer: Bool {
        selector == "init" || (selector.hasPrefix("init")
            && selector.dropFirst(4).first.map { !$0.isLowercase } == true)
    }
}

/// Classes/categories parsed once from the runtime sections. Keeping this
/// model separate lets both header emission and code indexing consume the same
/// normalized ObjCDump models.
struct ObjCMetadataSnapshot {
    var classes: [ObjCClassInfo] = []
    var protocols: [ObjCProtocolInfo] = []
    var categories: [ObjCCategoryInfo] = []
    /// Class name → superclass name recovered from dyld bind opcodes, for classes
    /// whose superclass lives in another image and so is left unnamed by the
    /// metadata (see `resolveExternalSuperclasses`). Empty on chained-fixup or
    /// shared-cache inputs, where the superclass is already resolved.
    var superclassBinds: [String: String] = [:]
    /// The address of each Objective-C class object this image defines
    /// (what `__objc_classlist` points to) → its class. An address two
    /// classes claim names neither. Standalone images only.
    var classObjects: [UInt64: String] = [:]

    /// Class object address → class, from each class's address and name.
    /// An address two classes claim names neither.
    static func classObjects(_ claims: [(address: UInt64, name: String)]) -> [UInt64: String] {
        var names: [UInt64: Set<String>] = [:]
        for claim in claims { names[claim.address, default: []].insert(claim.name) }
        return names.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    /// Whether reading this class would take MachOObjCSection down its
    /// shared-cache "relative list list" path — which, on a binary that is not a
    /// cache image, traps.
    ///
    /// The low bit of `baseMethods`/`baseProperties`/`baseProtocols` marks a
    /// cache-merged list-of-lists (ObjCClassRODataProtocol.swift:339/370/401:
    /// `guard layout.baseX & 1 == 1`). But those fields hold the RAW on-disk
    /// value, and under chained fixups that is a fixup encoding rather than a
    /// pointer — so outside a shared cache the bit means nothing. When it
    /// happens to be set, the library reads an element count out of a
    /// misinterpreted header and `try!`s the resulting out-of-bounds read
    /// (_FileIOProtocol+.swift:52). That is a fatalError: uncatchable, so the
    /// only way to survive it is not to make the call.
    ///
    /// This is not hypothetical or rare. 39 of the 506 classes in the iOS
    /// simulator's UIKit.axbundle have the bit set spuriously; every one of them
    /// kills the process, and with it a `disasm` run that wanted nothing from
    /// ObjC metadata at all. Stickies has 0, which is why standalone binaries
    /// generally look fine.
    ///
    /// Skipping the class loses its methods and properties. That is a real loss,
    /// and it is the *only* option here — `info(in:)` returns an Optional, so
    /// `compactMap` looks like it provides per-class resilience, but a trap
    /// cannot return nil.
    static func readsCacheOnlyRelativeLists(_ machO: MachOFile, _ classData: ObjCClass64) -> Bool {
        // Inside a real shared cache the marker is meaningful; honour it.
        guard machO.cache == nil, let ro = classData.classROData(in: machO) else { return false }
        func marked(_ pointer: UInt64) -> Bool { pointer > 0 && pointer & 1 == 1 }
        return marked(numericCast(ro.layout.baseMethods))
            || marked(numericCast(ro.layout.baseProperties))
            || marked(numericCast(ro.layout.baseProtocols))
    }

    /// The offset recorded for an ivar whose offset variable is zero-fill. A
    /// Swift class's stored property that follows a resilient-size one (a
    /// Foundation `Date`) gets its offset at load time, so the image holds no
    /// value for it. Never a field-map entry.
    public static let runtimeIvarOffset = -1

    /// Chained-fixup rebase targets (runtime offsets) of every class's ivar
    /// offset slots, from one walk over the chains. MachOKit's
    /// `resolveRebase(at:)` re-walks a page's chain on each call: per ivar,
    /// that was 75% of `objc` on Prime Video (`sample`, 1142 of 1515).
    static func ivarOffsetRebaseTargets(
        of classes: [ObjCClass64], in machO: MachOFile
    ) -> [Int: UInt64] {
        guard let fixups = machO.dyldChainedFixups, let starts = fixups.startsInImage else { return [:] }
        var slots = Set<Int>()
        for raw in classes {
            for ivar in raw.classROData(in: machO)?.ivarList(in: machO)?.ivars(in: machO) ?? [] {
                slots.insert(ivar.unresolvedValue(of: .offset).fieldOffset)
            }
        }
        guard !slots.isEmpty else { return [:] }
        var targets: [Int: UInt64] = [:]
        let slotOffsets = ChainedFixupSlotOffsets(of: machO)
        for segment in fixups.startsInSegments(of: starts) {
            for (offset, pointer) in fixups.slots(of: segment, in: machO, at: slotOffsets)
            where slots.contains(offset) && pointer.fixupInfo.rebase != nil {
                targets[offset] = pointer.rebaseTargetRuntimeOffset(for: machO)
            }
        }
        return targets
    }

    /// Indices of the ivars whose offset variable has no bytes in the file.
    /// ObjCDump reads it anyway, through a `try!`: past the end of the file
    /// that traps (Prime Video's `AmazonVideo.DownloadPageDataSource` killed
    /// `objc` and `xrefs`), inside the file it returns whatever bytes are
    /// there (zero-fill padding read as offset 0).
    static func runtimeOffsetIvarIndices(
        _ ivars: [ObjCIvar64], in machO: MachOFile,
        ranges: FileBackedRanges, rebaseTargets: [Int: UInt64]
    ) -> Set<Int> {
        var result = Set<Int>()
        for (index, ivar) in ivars.enumerated() {
            let slot = ivar.unresolvedValue(of: .offset)
            let address: UInt64
            if let runtimeOffset = rebaseTargets[slot.fieldOffset] {
                address = ranges.base &+ runtimeOffset
            } else if machO.dyldChainedFixups == nil, slot.value != 0 {
                // LC_DYLD_INFO: a rebased slot holds the unslid address itself.
                address = slot.value
            } else {
                // A bind or a null slot: ObjCDump resolves or declines it itself.
                continue
            }
            if !ranges.holdsBytes(at: address, count: 4) { result.insert(index) }
        }
        return result
    }

    /// `ObjCClassProtocol.info(in:)`, except that an ivar whose offset is
    /// computed at load time is recorded at `runtimeIvarOffset` instead of
    /// being read. Only outside a shared cache (`ranges` nil inside one).
    static func classInfo(
        _ raw: ObjCClass64, in machO: MachOFile,
        ranges: FileBackedRanges?, rebaseTargets: [Int: UInt64]
    ) -> ObjCClassInfo? {
        guard let ranges, let data = raw.classROData(in: machO) else { return raw.info(in: machO) }
        let ivars = data.ivarList(in: machO)?.ivars(in: machO) ?? []
        let runtime = runtimeOffsetIvarIndices(
            ivars, in: machO, ranges: ranges, rebaseTargets: rebaseTargets
        )
        guard !runtime.isEmpty else { return raw.info(in: machO) }
        // The rest mirrors ObjCDump for a file outside a shared cache, which
        // has no relative method lists (`readsCacheOnlyRelativeLists` filtered
        // the classes that look as if they do), with protocols expanded
        // recursively, its default.
        guard let (targetMachO, meta) = raw.metaClass(in: machO),
              let metaData = meta.classROData(in: targetMachO),
              let name = data.name(in: machO)
        else { return nil }
        let ivarInfos = ivars.enumerated().compactMap { index, ivar -> ObjCIvarInfo? in
            guard runtime.contains(index) else { return ivar.info(in: machO) }
            guard let name = ivar.name(in: machO), let type = ivar.type(in: machO) else { return nil }
            return ObjCIvarInfo(name: name, typeEncoding: type, offset: runtimeIvarOffset)
        }
        return ObjCClassInfo(
            name: name,
            version: raw.version(for: data),
            imageName: machO.imagePath,
            instanceSize: numericCast(data.instanceSize),
            superClassName: raw.superClassName(in: machO),
            protocols: data.protocolList(in: machO)?.protocols(in: machO)?
                .compactMap { $1.info(in: $0) } ?? [],
            ivars: ivarInfos,
            classProperties: metaData.propertyList(in: targetMachO)?.properties(in: targetMachO)
                .map { $0.info(isClassProperty: true) } ?? [],
            properties: data.propertyList(in: machO)?.properties(in: machO)
                .map { $0.info(isClassProperty: false) } ?? [],
            classMethods: metaData.methodList(in: targetMachO)?.methods(in: targetMachO)?
                .map { $0.info(isClassMethod: true) } ?? [],
            methods: data.methodList(in: machO)?.methods(in: machO)?
                .map { $0.info(isClassMethod: false) } ?? []
        )
    }

    static func build(
        in machO: MachOFile,
        includeProtocols: Bool = true
    ) -> ObjCMetadataSnapshot {
        let objc = machO.objc
        var snapshot = ObjCMetadataSnapshot()
        if machO.is64Bit {
            // Bound-slot → symbol map, shared by superclass and category recovery.
            // A shared-cache image already has its cross-image references named.
            let boundSlots = machO.cache == nil ? externalBindSlots(in: machO) : [:]
            // Keep each raw class paired with its decoded info: the raw struct's
            // file offset is what locates the superclass field for bind recovery.
            let candidates = (objc.classes64 ?? []).filter { !readsCacheOnlyRelativeLists(machO, $0) }
            let ranges = machO.cache == nil ? FileBackedRanges(standalone: machO) : nil
            let rebaseTargets = ranges == nil ? [:] : ivarOffsetRebaseTargets(of: candidates, in: machO)
            let pairs = candidates.compactMap { raw in
                classInfo(raw, in: machO, ranges: ranges, rebaseTargets: rebaseTargets).map { (raw, $0) }
            }
            snapshot.classes = pairs.map(\.1)
            snapshot.superclassBinds = resolveExternalSuperclasses(
                classes: pairs, boundSlots: boundSlots, in: machO
            )
            if machO.cache == nil {
                // A Swift class's object is its type metadata, which a
                // metadata accessor returns: named by the class's runtime
                // name it read `return _TtC14Reconstruction3Dog`, or the
                // `@objc` name of a Swift class. Objective-C classes only.
                snapshot.classObjects = classObjects(pairs.compactMap { raw, info in
                    raw.isSwift ? nil : machO.imageAddress(ofOffset: raw.offset).map { ($0, info.name) }
                })
            }
            if includeProtocols {
                snapshot.protocols = (objc.protocols64 ?? []).compactMap { $0.info(in: machO) }
            }
            snapshot.categories = (objc.categories64 ?? []).compactMap { raw in
                // A category on an external class has an unnamed `cls` bind, which
                // makes ObjCDump drop it (info returns nil). Rebuild it with the
                // class name resolved from the same bind table.
                raw.info(in: machO) ?? reconstructCategory(raw, boundSlots: boundSlots, in: machO)
            }
        } else {
            snapshot.classes = (objc.classes32 ?? []).compactMap { $0.info(in: machO) }
            if includeProtocols {
                snapshot.protocols = (objc.protocols32 ?? []).compactMap { $0.info(in: machO) }
            }
            snapshot.categories = (objc.categories32 ?? []).compactMap { $0.info(in: machO) }
        }
        snapshot.protocols = snapshot.protocols.map(separatingOptionalProperties)
        return snapshot.boundingTypeNesting()
    }

    /// A protocol with each property moved to the optional lists when its
    /// getter is listed only among the optional methods. A protocol's
    /// property list carries no optional flag, so ObjCDump leaves every
    /// property required: `@optional @property NSString *nickname` rendered
    /// under `@required`. A getter listed in both method lists, or in
    /// neither, leaves its property where it was.
    static func separatingOptionalProperties(_ p: ObjCProtocolInfo) -> ObjCProtocolInfo {
        func getter(_ property: ObjCPropertyInfo) -> String {
            for attribute in property.attributesString.split(separator: ",") where attribute.hasPrefix("G") {
                return String(attribute.dropFirst())
            }
            return property.name
        }
        func split(_ properties: [ObjCPropertyInfo], required: [ObjCMethodInfo], optional: [ObjCMethodInfo])
            -> (required: [ObjCPropertyInfo], optional: [ObjCPropertyInfo]) {
            let requiredNames = Set(required.map(\.name)), optionalNames = Set(optional.map(\.name))
            var kept: [ObjCPropertyInfo] = [], moved: [ObjCPropertyInfo] = []
            for property in properties {
                let name = getter(property)
                if optionalNames.contains(name), !requiredNames.contains(name) {
                    moved.append(property)
                } else {
                    kept.append(property)
                }
            }
            return (kept, moved)
        }
        let instance = split(p.properties, required: p.methods, optional: p.optionalMethods)
        let classSide = split(p.classProperties, required: p.classMethods, optional: p.optionalClassMethods)
        return ObjCProtocolInfo(
            name: p.name, protocols: p.protocols.map(separatingOptionalProperties),
            classProperties: classSide.required, properties: instance.required,
            classMethods: p.classMethods, methods: p.methods,
            optionalClassProperties: p.optionalClassProperties + classSide.optional,
            optionalProperties: p.optionalProperties + instance.optional,
            optionalClassMethods: p.optionalClassMethods, optionalMethods: p.optionalMethods)
    }

    /// The deepest recursion an encoding can drive a recursive decoder to,
    /// over-estimated: every pointer or qualifier prefix in the string plus
    /// the deepest bracket nesting. A decoder's depth at any point is the
    /// open brackets plus the prefixes on the path to it, which this bounds.
    /// A struct or union's name (up to its `=`) and a quoted name are text,
    /// not type codes, so their letters are not counted.
    static func nestingBound(of encoding: String) -> Int {
        var prefixes = 0, depth = 0, deepest = 0
        var inName = false, inQuote = false
        for byte in encoding.utf8 {
            if inQuote {
                if byte == UInt8(ascii: "\"") { inQuote = false }
                continue
            }
            if inName {
                switch byte {
                case UInt8(ascii: "="): inName = false
                case UInt8(ascii: "}"), UInt8(ascii: ")"): inName = false; depth = max(0, depth - 1)
                case UInt8(ascii: "{"), UInt8(ascii: "("): depth += 1; deepest = max(deepest, depth)
                default: break
                }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""):
                inQuote = true
            case UInt8(ascii: "^"), UInt8(ascii: "r"), UInt8(ascii: "n"), UInt8(ascii: "N"),
                 UInt8(ascii: "o"), UInt8(ascii: "O"), UInt8(ascii: "R"), UInt8(ascii: "V"),
                 UInt8(ascii: "A"):
                prefixes += 1
            case UInt8(ascii: "{"), UInt8(ascii: "("):
                depth += 1
                deepest = max(deepest, depth)
                inName = true
            case UInt8(ascii: "["):
                depth += 1
                deepest = max(deepest, depth)
            case UInt8(ascii: "}"), UInt8(ascii: "]"), UInt8(ascii: ")"):
                depth = max(0, depth - 1)
            default:
                break
            }
        }
        return prefixes + deepest
    }

    /// Past this bound an encoding is not handed to ObjCDump, whose
    /// `ObjCTypeDecoder` recurses once per level with no limit of its own:
    /// 4,000 `^` or 3,000 nested `[1` in one ivar's type overflowed the
    /// stack (SIGBUS). The deepest real encoding among 197,428 measured
    /// nests 11 levels; a long struct of pointer fields adds one prefix per
    /// field, so the bound leaves room for those.
    static let maximumDecodedNesting = 512

    /// The snapshot with every type encoding too deep to decode safely
    /// replaced by the unknown type `?`. A method keeps its selector, one
    /// unknown per argument, so its header line keeps every label; a
    /// property keeps its attributes after the type, which never contains
    /// a comma. Nothing that decodes within the bound changes.
    func boundingTypeNesting() -> ObjCMetadataSnapshot {
        func tooDeep(_ encoding: String) -> Bool {
            encoding.utf8.count > Self.maximumDecodedNesting && Self.nestingBound(of: encoding) > Self.maximumDecodedNesting
        }
        func ivar(_ ivar: ObjCIvarInfo) -> ObjCIvarInfo {
            tooDeep(ivar.typeEncoding) ? ObjCIvarInfo(name: ivar.name, typeEncoding: "?", offset: ivar.offset) : ivar
        }
        func method(_ method: ObjCMethodInfo) -> ObjCMethodInfo {
            guard tooDeep(method.typeEncoding) else { return method }
            let arguments = method.name.utf8.filter { $0 == UInt8(ascii: ":") }.count
            // Every type carries an offset, as compiled encodings do.
            let unknowns = String(repeating: "?0", count: arguments)
            return ObjCMethodInfo(name: method.name, typeEncoding: "?0@0:0" + unknowns,
                                  isClassMethod: method.isClassMethod, imp: method.imp)
        }
        func property(_ property: ObjCPropertyInfo) -> ObjCPropertyInfo {
            guard tooDeep(property.attributesString) else { return property }
            let rest = property.attributesString.firstIndex(of: ",").map { String(property.attributesString[$0...]) } ?? ""
            return ObjCPropertyInfo(name: property.name, attributesString: "T?" + rest,
                                    isClassProperty: property.isClassProperty)
        }
        func proto(_ p: ObjCProtocolInfo) -> ObjCProtocolInfo {
            ObjCProtocolInfo(
                name: p.name, protocols: p.protocols.map(proto),
                classProperties: p.classProperties.map(property), properties: p.properties.map(property),
                classMethods: p.classMethods.map(method), methods: p.methods.map(method),
                optionalClassProperties: p.optionalClassProperties.map(property),
                optionalProperties: p.optionalProperties.map(property),
                optionalClassMethods: p.optionalClassMethods.map(method), optionalMethods: p.optionalMethods.map(method))
        }
        func deep(_ properties: [ObjCPropertyInfo], _ methods: [ObjCMethodInfo]) -> Bool {
            properties.contains { tooDeep($0.attributesString) } || methods.contains { tooDeep($0.typeEncoding) }
        }
        func protoNeedsRewrite(_ p: ObjCProtocolInfo) -> Bool {
            deep(p.classProperties + p.properties + p.optionalClassProperties + p.optionalProperties,
                 p.classMethods + p.methods + p.optionalClassMethods + p.optionalMethods)
                || p.protocols.contains(where: protoNeedsRewrite)
        }
        var result = self
        result.classes = classes.map { c in
            guard c.ivars.contains(where: { tooDeep($0.typeEncoding) })
                    || deep(c.classProperties + c.properties, c.classMethods + c.methods)
                    || c.protocols.contains(where: protoNeedsRewrite)
            else { return c }
            return ObjCClassInfo(
                name: c.name, version: c.version, imageName: c.imageName, instanceSize: c.instanceSize,
                superClassName: c.superClassName, protocols: c.protocols.map(proto), ivars: c.ivars.map(ivar),
                classProperties: c.classProperties.map(property), properties: c.properties.map(property),
                classMethods: c.classMethods.map(method), methods: c.methods.map(method))
        }
        result.protocols = protocols.map { protoNeedsRewrite($0) ? proto($0) : $0 }
        result.categories = categories.map { c in
            guard deep(c.classProperties + c.properties, c.classMethods + c.methods)
                    || c.protocols.contains(where: protoNeedsRewrite)
            else { return c }
            return ObjCCategoryInfo(
                name: c.name, className: c.className, protocols: c.protocols.map(proto),
                classProperties: c.classProperties.map(property), properties: c.properties.map(property),
                classMethods: c.classMethods.map(method), methods: c.methods.map(method))
        }
        return result
    }

    /// Recover superclass names that the metadata leaves nil because the
    /// superclass is defined in another image.
    ///
    /// On chained-fixup and shared-cache inputs MachOObjCSection already resolves
    /// these. But on a classic `LC_DYLD_INFO` binary — every Intel app and many
    /// older dylibs — a class's `superclass` field is an ordinary dyld bind that
    /// it does not follow, so `superClassName` is nil and the class renders with
    /// no `: Super` at all (invalid ObjC). We interpret the bind opcodes ourselves
    /// to map each bound slot to its `_OBJC_CLASS_$_Name` symbol, then read the
    /// slot at `objc_class + 8` (the `superclass` field) for each unnamed class.
    private static func resolveExternalSuperclasses(
        classes: [(ObjCClass64, ObjCClassInfo)],
        boundSlots: [UInt64: String],
        in machO: MachOFile
    ) -> [String: String] {
        guard !boundSlots.isEmpty else { return [:] }
        var result: [String: String] = [:]
        for (raw, info) in classes where info.superClassName == nil {
            // objc_class layout: isa @ 0, superclass @ 8 (pointer-sized).
            guard let slot = machO.imageAddress(ofOffset: raw.offset + 8),
                  let symbol = boundSlots[slot] else { continue }
            result[info.name] = objcClassName(fromBindSymbol: symbol)
        }
        return result
    }

    /// Rebuild a category that ObjCDump dropped because its owning class is an
    /// external bind it could not name. Resolves the class name from the `cls`
    /// field's bind (category_t: name @ 0, cls @ 8), then assembles the same
    /// `ObjCCategoryInfo` the library would have, using its public list readers.
    private static func reconstructCategory(
        _ raw: ObjCCategory64,
        boundSlots: [UInt64: String],
        in machO: MachOFile
    ) -> ObjCCategoryInfo? {
        guard let name = raw.name(in: machO) else { return nil }
        guard let slot = machO.imageAddress(ofOffset: raw.offset + 8),
              let symbol = boundSlots[slot] else { return nil }
        let className = objcClassName(fromBindSymbol: symbol)

        let protocols = raw.protocolList(in: machO)?.protocols(in: machO)?
            .compactMap { $1.info(in: $0) } ?? []
        let properties = raw.instancePropertyList(in: machO)?.properties(in: machO)
            .compactMap { $0.info(isClassProperty: false) } ?? []
        let methods = raw.instanceMethodList(in: machO)?.methods(in: machO)?
            .compactMap { $0.info(isClassMethod: false) } ?? []
        let classProperties = raw.classPropertyList(in: machO)?.properties(in: machO)
            .compactMap { $0.info(isClassProperty: true) } ?? []
        let classMethods = raw.classMethodList(in: machO)?.methods(in: machO)?
            .compactMap { $0.info(isClassMethod: true) } ?? []

        return ObjCCategoryInfo(
            name: name,
            className: className,
            protocols: protocols,
            classProperties: classProperties,
            properties: properties,
            classMethods: classMethods,
            methods: methods
        )
    }

    /// `{ bound slot VM address → symbol name }` from the LC_DYLD_INFO bind
    /// opcode stream. A minimal interpreter of the standard dyld algorithm — only
    /// the opcodes that move the cursor or emit a binding — since MachOKit exposes
    /// the raw `BindOperation`s but not a resolved symbol/address list publicly.
    static func externalBindSlots(in machO: MachOFile) -> [UInt64: String] {
        guard let operations = machO.bindOperations else { return [:] }
        let segments = machO.segments
        let pointerSize: UInt = 8
        var symbol = ""
        var segmentIndex = 0
        var segmentOffset: UInt = 0
        var slots: [UInt64: String] = [:]
        // A repetition binds at most one slot per pointer of the segments:
        // one that would do more is malformed and binds nothing.
        // `DO_BIND_ULEB_TIMES_SKIPPING_ULEB` with a count of 2^40 grew past
        // 3 GB, and one whose skip wraps the cursor in place never ended.
        // Every other opcode binds at most once, so the stream's length
        // bounds it.
        let budget = segments.reduce(UInt64(1024)) { $0 &+ UInt64(max($1.virtualMemorySize, 0)) / 8 }

        func record() {
            guard !symbol.isEmpty, segments.indices.contains(segmentIndex) else { return }
            let address = UInt64(segments[segmentIndex].virtualMemoryAddress) &+ UInt64(segmentOffset)
            slots[address] = symbol
        }

        for operation in operations {
            switch operation {
            case .set_symbol_trailing_flags_imm(_, let name):
                symbol = name
            case .set_segment_and_offset_uleb(let segment, let offset):
                segmentIndex = Int(segment)
                segmentOffset = offset
            case .add_addr_uleb(let offset):
                segmentOffset = segmentOffset &+ offset
            case .do_bind:
                record()
                segmentOffset = segmentOffset &+ pointerSize
            case .do_bind_add_addr_uleb(let offset):
                record()
                segmentOffset = segmentOffset &+ pointerSize &+ offset
            case .do_bind_add_addr_imm_scaled(let scale):
                record()
                segmentOffset = segmentOffset &+ pointerSize &+ scale &* pointerSize
            case .do_bind_uleb_times_skipping_uleb(let count, let skip):
                guard UInt64(count) <= budget else { return [:] }
                for _ in 0 ..< count {
                    record()
                    segmentOffset = segmentOffset &+ pointerSize &+ skip
                }
            case .done:
                return slots
            default:
                break
            }
        }
        return slots
    }

    /// `_OBJC_CLASS_$_NSObject` → `NSObject`.
    private static func objcClassName(fromBindSymbol symbol: String) -> String {
        for prefix in ["_OBJC_CLASS_$_", "OBJC_CLASS_$_"] where symbol.hasPrefix(prefix) {
            return String(symbol.dropFirst(prefix.count))
        }
        return symbol
    }
}

/// IMP address → Objective-C owner/selector/signature, plus per-class ivar
/// layouts. This is the Objective-C counterpart to `SelfTypeIndex`: metadata,
/// rather than symbols, establishes both where a method begins and what `self`
/// means there.
public struct ObjCMetadataIndex: Sendable {
    private let methods: [UInt64: [ObjCMethodBinding]]
    let fieldMaps: [String: FieldMap]
    /// The class each of this image's class objects is, by address. A value
    /// that is one of these addresses is the class itself: `adrp x8, …; add
    /// x0, x8, #0x180` before `objc_alloc` is `[SDFactory alloc]`.
    private(set) var classObjectNames: [UInt64: String] = [:]
    /// Each class of this image by name, with the superclass its metadata
    /// names. The superclass may be one of another image, which has no
    /// entry of its own here.
    var superclasses: [String: String] = [:]
    /// Every binding of each selector, in implementation-address order. A send
    /// asks for its selector's implementations; scanning every method of the
    /// image per send was 2,521 of 8,875 analysis samples on Fiery Feeds
    /// `xrefs`, and its dictionary order made "the first declaration" vary
    /// between runs.
    private let bySelector: [String: [ObjCMethodBinding]]
    /// One aggregate declaration vetoes a scalar result. Record that union
    /// once: popular selectors may have hundreds of scalar declarations,
    /// and proving the absence of an aggregate must not rescan them per send.
    private let aggregateReturnSelectors: Set<String>
    /// What every send of a selector asks of all its implementations, worked
    /// out once. `-owner` implemented by 1,600 classes and sent from 3,200
    /// methods parsed 1,600 type encodings per send: 3,066 of 4,244 samples.
    private let sendFacts = SelectorSendFacts()
    /// The addresses some instruction of the image branches straight to,
    /// scanned on first use. Nil for an index built without its image.
    private(set) var directBranches: DirectBranchTargets? = nil

    /// Whether a `bl` or `b` in the image's code targets `address`. A
    /// direct method is called by its symbol, so somewhere one does. An
    /// implementation that is only installed at runtime is reached through
    /// its address as data, and nothing branches to it.
    func isBranchedToDirectly(_ address: UInt64) -> Bool {
        directBranches?.contains(address) ?? false
    }

    /// Every target of a direct `b` or `bl` in the image's executable
    /// sections, read as words: no decode, no function boundaries, so the
    /// answer is the same on every entry path, filtered or not.
    final class DirectBranchTargets: @unchecked Sendable {
        private let lock = NSLock()
        private var targets: Set<UInt64>?
        private let machO: MachOFile

        init(_ machO: MachOFile) { self.machO = machO }

        func contains(_ address: UInt64) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if targets == nil { targets = Self.scan(machO) }
            return targets?.contains(address) ?? false
        }

        /// `b` is `000101 imm26` and `bl` is `100101 imm26`: bits 30…26 are
        /// `00101` for both, and the target is the word's address plus the
        /// sign-extended offset times four.
        static func targets(inWords words: [UInt32], at base: UInt64) -> Set<UInt64> {
            var result = Set<UInt64>()
            for (index, word) in words.enumerated() where word & 0x7C00_0000 == 0x1400_0000 {
                let offset = Int64(Int32(bitPattern: word << 6) >> 6) * 4
                let (site, carry) = base.addingReportingOverflow(UInt64(index) * 4)
                guard !carry else { continue }
                result.insert(UInt64(bitPattern: Int64(bitPattern: site) &+ offset))
            }
            return result
        }

        private static func scan(_ machO: MachOFile) -> Set<UInt64> {
            var result = Set<UInt64>()
            for section in machO.sections where section.segmentName == "__TEXT" && section.size >= 4 {
                let attributes = section.flags.attributes
                guard section.sectionName == "__text" || attributes.contains(.pure_instructions)
                        || attributes.contains(.some_instructions) else { continue }
                let base = UInt64(section.address)
                guard let words = words(at: base, count: section.size / 4, in: machO) else { continue }
                result.formUnion(targets(inWords: words, at: base))
            }
            return result
        }

        private static func words(at address: UInt64, count: Int, in machO: MachOFile) -> [UInt32]? {
            if machO.isLoadedFromDyldCache, let full = machO.fullCache,
               let fullOffset = full.fileOffset(of: address),
               let subcache = full.cache(forFileOffset: fullOffset),
               let url = full.url(forFileOffset: fullOffset),
               let localOffset = subcache.fileOffset(of: address),
               let handle = try? FileHandle(forReadingFrom: url) {
                defer { try? handle.close() }
                guard (try? handle.seek(toOffset: localOffset)) != nil,
                      let data = try? handle.readDrained(upToCount: count * 4), data.count == count * 4
                else { return nil }
                return data.withUnsafeBytes { raw in
                    (0..<count).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }
                }
            }
            return try? machO.readElements(offset: machO.resolveOffset(at: address), numberOfElements: count)
        }
    }

    /// The facts of one selector's instance or class methods.
    private struct SendFacts {
        /// The first declaration of each class, in `bySelector` order.
        let firstByClass: [String: ObjCMethodBinding]
        /// The parameter types every declaration has, or nil when they
        /// disagree or one does not parse.
        let agreedTypes: [String]?
        let classesReturningVoid: Set<String>
        let allReturnVoid: Bool
        let classesReturningTwoWords: Set<String>
        let allReturnTwoWords: Bool
        let classesReturningTwoDoubles: Set<String>
        let allReturnTwoDoubles: Bool
    }

    private final class SelectorSendFacts: @unchecked Sendable {
        private let lock = NSLock()
        private var facts: [String: [Bool: SendFacts]] = [:]
        private var prefixes: [String: Int?] = [:]

        func sendFacts(_ selector: String, isClassMethod: Bool, build: () -> SendFacts) -> SendFacts {
            lock.lock()
            defer { lock.unlock() }
            if let known = facts[selector]?[isClassMethod] { return known }
            let built = build()
            facts[selector, default: [:]][isClassMethod] = built
            return built
        }

        func positionalPrefix(_ selector: String, build: () -> Int?) -> Int? {
            lock.lock()
            defer { lock.unlock() }
            if let known = prefixes[selector] { return known }
            let built = build()
            prefixes[selector] = .some(built)
            return built
        }
    }

    private func sendFacts(_ selector: String, isClassMethod: Bool) -> SendFacts {
        sendFacts.sendFacts(selector, isClassMethod: isClassMethod) {
            let matching = (bySelector[selector] ?? []).filter { $0.isClassMethod == isClassMethod }
            let types = matching.map {
                ObjCArgumentABI.parameterTypes(encoding: $0.typeEncoding, argumentCount: $0.argumentCount)
            }
            let twoWords = matching.filter {
                ObjCArgumentABI.returnType(encoding: $0.typeEncoding).map(ObjCArgumentABI.isTwoIntegerWords) == true
            }
            let twoDoubles = matching.filter {
                ObjCArgumentABI.returnType(encoding: $0.typeEncoding).map(ObjCArgumentABI.isTwoDoubles) == true
            }
            return SendFacts(
                firstByClass: Dictionary(matching.map { ($0.className, $0) }, uniquingKeysWith: { first, _ in first }),
                agreedTypes: types.first.flatMap { first in types.allSatisfy { $0 == first } ? first : nil },
                classesReturningVoid: Set(matching.filter(\.returnsVoid).map(\.className)),
                allReturnVoid: matching.allSatisfy(\.returnsVoid),
                classesReturningTwoWords: Set(twoWords.map(\.className)),
                allReturnTwoWords: twoWords.count == matching.count,
                classesReturningTwoDoubles: Set(twoDoubles.map(\.className)),
                allReturnTwoDoubles: twoDoubles.count == matching.count)
        }
    }

    init(methods: [UInt64: [ObjCMethodBinding]], fieldMaps: [String: FieldMap]) {
        self.methods = methods
        self.fieldMaps = fieldMaps
        var bySelector: [String: [ObjCMethodBinding]] = [:]
        var aggregateReturnSelectors = Set<String>()
        for address in methods.keys.sorted() {
            for binding in methods[address] ?? [] {
                bySelector[binding.selector, default: []].append(binding)
                if let code = binding.typeEncoding.first(where: { !"rnNoORVA".contains($0) }),
                   "{([j".contains(code) {
                    aggregateReturnSelectors.insert(binding.selector)
                }
            }
        }
        self.bySelector = bySelector
        self.aggregateReturnSelectors = aggregateReturnSelectors
    }

    /// Primary binding at an implementation address. Multiple selectors may
    /// legally share one IMP; class methods are inserted before category
    /// methods and therefore remain the stable primary name.
    public func binding(for implementationAddress: UInt64) -> ObjCMethodBinding? {
        methods[implementationAddress]?.first
    }

    /// Every selector alias for an IMP.
    public func bindings(for implementationAddress: UInt64) -> [ObjCMethodBinding] {
        methods[implementationAddress] ?? []
    }

    public var count: Int { methods.count }

    public var all: [(address: UInt64, binding: ObjCMethodBinding)] {
        methods.compactMap { address, bindings in
            bindings.first.map { (address, $0) }
        }.sorted { $0.address < $1.address }
    }

    var addresses: Set<UInt64> { Set(methods.keys) }

    enum OutgoingSignature: Equatable {
        case unavailable
        case declined
        case known(encoding: String, types: [String])
    }

    /// The argument types a send of `selector` to an instance (or the class)
    /// of `className` passes: that class's own declaration, or the nearest
    /// one it inherits through superclasses of this image, provided every
    /// indexed implementation of the selector agrees on the argument ABI
    /// (category aliases and subclass overrides included). An absent
    /// declaration is not an all-integer signature, and a disagreement
    /// declines. Recovered from the pre-merge stash (983aa25).
    ///
    /// The ancestry is the receiver's own: `Sub : Base` sends what `Base`
    /// declares. A class that does not descend from a declaring one gets
    /// nothing from the selector being declared somewhere, and a
    /// superclass in another image ends the walk, since its declarations
    /// are not indexed.
    func outgoingSignature(selector: String, className: String, isClassMethod: Bool) -> OutgoingSignature {
        let facts = sendFacts(selector, isClassMethod: isClassMethod)
        var declaring = className
        var visited: Set<String> = [className]
        while facts.firstByClass[declaring] == nil {
            guard let parent = superclasses[declaring], visited.insert(parent).inserted else { return .unavailable }
            declaring = parent
        }
        guard let declared = facts.firstByClass[declaring] else { return .unavailable }
        guard let types = facts.agreedTypes else { return .declined }
        return .known(encoding: declared.typeEncoding, types: types)
    }

    /// Return agreement is independent of argument layout: two declarations
    /// can pass the same parameters but disagree on whether there is a result.
    /// Require the receiver's declaration and every indexed implementation to
    /// say void, including category aliases and dynamic overrides.
    /// Whether a send of `selector` whose v0 the code reads leaves its whole
    /// result there. Code reads v0 after a send only when the declaration it
    /// was compiled against returns in v registers: one float whole, or a
    /// struct of floats of which v0 is the first field. So v0 is the result
    /// when some declaration, in the image or a public SDK framework
    /// (`SDKSelectorReturns`), returns one float and none returns such a
    /// struct: the image's `- (double)size` beside NSImage's NSSize `size`
    /// leaves `[x size]`'s v0 ambiguous.
    /// A send to a receiver of known class takes that class's declaration.
    func selectorReturnsOneFloat(_ selector: String, className: String, isClassMethod: Bool) -> Bool? {
        let declared = (bySelector[selector] ?? [])
            .filter { $0.className == className && $0.isClassMethod == isClassMethod }
        guard !declared.isEmpty else { return nil }
        return declared.allSatisfy { $0.returnsOneFloat }
    }

    func selectorReturnsOneFloat(_ selector: String) -> Bool {
        let matching = bySelector[selector] ?? []
        let sdk = SDKSelectorReturns.table[selector]
        guard sdk != "h", sdk != "a", !matching.contains(where: \.returnsFloatAggregate) else { return false }
        return sdk == "f" || matching.contains(where: \.returnsOneFloat)
    }

    /// One aggregate declaration is enough to doubt a scalar interpretation
    /// of this selector's result. Argument agreement proves no return layout,
    /// and an unknown receiver can select any indexed implementation. Even a
    /// one-word struct is not its scalar field as a source-level value.
    func selectorMayReturnAggregate(_ selector: String) -> Bool {
        ["h", "a"].contains(SDKSelectorReturns.table[selector]) || selectorHasAggregateDeclaration(selector)
    }

    /// Indexed aggregate declarations remain a veto even when a receiver's
    /// own declaration could override an unrelated SDK-wide selector hint.
    func selectorHasAggregateDeclaration(_ selector: String) -> Bool {
        aggregateReturnSelectors.contains(selector)
    }

    func outgoingReturnsVoid(selector: String, className: String, isClassMethod: Bool) -> Bool {
        let facts = sendFacts(selector, isClassMethod: isClassMethod)
        return facts.classesReturningVoid.contains(className) && facts.allReturnVoid
    }

    /// Whether a send to a receiver of `className` returns a struct of two
    /// 64-bit integers, one in x0 and one in x1: that class implements the
    /// selector so, and no implementation in the image returns anything
    /// else. Two implementations that disagree prove neither.
    func outgoingReturnsTwoIntegerWords(selector: String, className: String, isClassMethod: Bool) -> Bool {
        let facts = sendFacts(selector, isClassMethod: isClassMethod)
        return facts.classesReturningTwoWords.contains(className) && facts.allReturnTwoWords
    }

    /// The same for a struct of two doubles, one in d0 and one in d1.
    func outgoingReturnsTwoDoubles(selector: String, className: String, isClassMethod: Bool) -> Bool {
        let facts = sendFacts(selector, isClassMethod: isClassMethod)
        return facts.classesReturningTwoDoubles.contains(className) && facts.allReturnTwoDoubles
    }

    /// With no receiver identity, the explicit arguments are read one x
    /// register each from x2. One indexed implementation whose arguments do
    /// not all travel that way is enough to doubt the layout from its first
    /// such argument on: a floating-point value arrives in v0 while x2 holds
    /// something stale, and an NSRange takes x2-x3, so `[u span:r count:5]`
    /// rendered the range's location and length as `span:3 count:4`. The
    /// arguments before it are where the layout reads them, because each
    /// argument's register depends only on the ones before it.
    ///
    /// The public frameworks' declarations count too, because a send's
    /// registers follow the declaration its compiler saw: `[v
    /// setNeedsDisplayInRect:r]` passes the rect in d0-d3, and with no
    /// implementation in the image it rendered whatever x2 held as the rect
    /// (`SDKSelectorPrefixes`).
    ///
    /// The number of leading arguments every implementation and public
    /// declaration passes in one x register each, or nil when they all pass
    /// every argument so.
    func positionalArgumentPrefix(_ selector: String) -> Int? {
        sendFacts.positionalPrefix(selector) {
            let image = (bySelector[selector] ?? []).compactMap { method in
                ObjCArgumentABI.parameterTypes(encoding: method.typeEncoding, argumentCount: method.argumentCount)?
                    .firstIndex { !ObjCArgumentABI.takesOneXRegister($0) }
            }.min()
            return [image, SDKSelectorPrefixes.table[selector]].compactMap { $0 }.min()
        }
    }

    /// The runtime `__text` address of a method IMP as it appears in the ObjC
    /// metadata. MachOObjCSection normalizes file-backed IMPs to offsets, so the
    /// same file→address resolution the index uses is exposed here for callers
    /// that hold a raw `ObjCMethodInfo.imp` and need the address to disassemble.
    public static func implementationAddress(of imp: UInt64, in machO: MachOFile) -> UInt64? {
        guard imp > 0,
              let text = machO.sections.first(where: {
                  $0.segmentName == "__TEXT" && $0.sectionName == "__text" && $0.size > 0
              })
        else { return nil }
        let textRange = UInt64(text.address) ..< UInt64(text.address + text.size)
        var candidates = [imp]
        if let offset = Int(exactly: imp), let address = machO.imageAddress(ofOffset: offset) {
            candidates.insert(address, at: 0)
        }
        return candidates.first(where: textRange.contains)
    }

    /// Build from class and category method lists. Protocol declarations are
    /// intentionally absent: they describe requirements and have no IMP.
    public static func build(in machO: MachOFile) -> ObjCMetadataIndex {
        // Protocol requirements have no IMP. Avoid resolving the whole protocol
        // graph on the disassembly path; header emission still includes it.
        build(snapshot: .build(in: machO, includeProtocols: false), in: machO)
    }

    static func build(snapshot: ObjCMetadataSnapshot, in machO: MachOFile) -> ObjCMetadataIndex {
        guard let text = machO.sections.first(where: {
            $0.segmentName == "__TEXT" && $0.sectionName == "__text" && $0.size > 0
        }) else {
            return ObjCMetadataIndex(methods: [:], fieldMaps: [:])
        }
        let textRange = UInt64(text.address) ..< UInt64(text.address + text.size)
        var methods: [UInt64: [ObjCMethodBinding]] = [:]

        func implementationAddress(_ imp: UInt64) -> UInt64? {
            guard imp > 0 else { return nil }
            // MachOObjCSection normalizes file-backed method IMPs to offsets.
            // Keep the raw-address candidate as a backstop for formats where an
            // already-slid pointer is surfaced instead.
            var candidates = [imp]
            if let offset = Int(exactly: imp), let address = machO.imageAddress(ofOffset: offset) {
                candidates.insert(address, at: 0)
            }
            return candidates.first(where: textRange.contains)
        }

        func insert(_ method: ObjCMethodInfo, className: String, categoryName: String? = nil) {
            guard !method.name.isEmpty,
                  let address = implementationAddress(method.imp)
            else { return }
            let binding = ObjCMethodBinding(
                className: className,
                categoryName: categoryName,
                selector: method.name,
                typeEncoding: method.typeEncoding,
                isClassMethod: method.isClassMethod,
                signature: method.headerString
            )
            if methods[address]?.contains(binding) != true {
                methods[address, default: []].append(binding)
            }
        }

        // Classes first: if linker folding makes a category and a class method
        // share one body, the class's own declaration is the primary name.
        for cls in snapshot.classes {
            for method in cls.classMethods { insert(method, className: cls.name) }
            for method in cls.methods { insert(method, className: cls.name) }
        }
        for category in snapshot.categories {
            for method in category.classMethods {
                insert(method, className: category.className, categoryName: category.name)
            }
            for method in category.methods {
                insert(method, className: category.className, categoryName: category.name)
            }
        }

        var index = ObjCMetadataIndex(
            methods: methods,
            fieldMaps: buildFieldMaps(classes: snapshot.classes)
        )
        index.classObjectNames = snapshot.classObjects
        // One record per class: the linker refuses two classes of a name.
        index.superclasses = Dictionary(
            snapshot.classes.compactMap { cls in cls.superClassName.map { (cls.name, $0) } },
            uniquingKeysWith: { first, _ in first })
        index.directBranches = DirectBranchTargets(machO)
        return index
    }

    /// Build ivar maps with inherited fields when the superclass is present in
    /// the image. Offsets in `ivar_t` are already absolute within the instance,
    /// so an external superclass merely means its names are unavailable; it
    /// does not invalidate the subclass's own offsets.
    private static func buildFieldMaps(classes: [ObjCClassInfo]) -> [String: FieldMap] {
        let classesByName = Dictionary(classes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
        var ivarCache: [String: [ObjCIvarInfo]] = [:]

        func ivars(of className: String, visiting: Set<String> = []) -> [ObjCIvarInfo] {
            if let cached = ivarCache[className] { return cached }
            guard !visiting.contains(className), let cls = classesByName[className] else { return [] }
            var visiting = visiting
            visiting.insert(className)
            var result = cls.superClassName.map { ivars(of: $0, visiting: visiting) } ?? []
            result.append(contentsOf: cls.ivars.filter { $0.offset != ObjCMetadataSnapshot.runtimeIvarOffset })
            // An offset two ivars claim names neither: bitfields in one byte
            // all report that byte, and only the bit the code reads tells them
            // apart. A corrupt image reaches the same answer.
            let normalized = Dictionary(grouping: result, by: \.offset).values
                .compactMap { $0.count == 1 ? $0[0] : nil }
                .sorted { $0.offset < $1.offset }
            ivarCache[className] = normalized
            return normalized
        }

        var maps: [String: FieldMap] = [:]
        for cls in classes where cls.instanceSize > 0 {
            let fields = ivars(of: cls.name).compactMap { ivar -> (Int, Int, String, String)? in
                guard let layout = ObjCTypeLayoutDecoder.layout(of: ivar.typeEncoding) else { return nil }
                return (ivar.offset, layout.size, ivar.name, ivar.typeEncoding)
            }
            guard !fields.isEmpty else { continue }
            maps[cls.name] = FieldMap(
                typeName: cls.name,
                instanceSize: cls.instanceSize,
                fields: fields
            )
        }
        return maps
    }
}

/// Storage size/alignment for an Objective-C type encoding on 64-bit Apple
/// targets. Method/header decoding is delegated to ObjCDump; this deliberately
/// small ABI decoder exists only so an ivar access can be bounds-checked before
/// attaching a field name to it.
struct ObjCTypeLayout: Sendable, Equatable {
    let size: Int
    let alignment: Int
}

enum ObjCTypeLayoutDecoder {
    /// The deepest nesting of pointers, arrays, aggregates and complex types
    /// decoded before declining. Each level is a recursive call, and a debug
    /// build overflowed the 512 KB cooperative-thread stack at 236 levels of
    /// `^` (2.2 KB a frame) on a corrupt ivar type. The deepest of 197,428
    /// `__objc_methtype` strings in 889 binaries (400 under /Applications,
    /// 489 in Xcode) nests 11 levels, a wxWidgets C++ `basic_string`.
    static let maximumNestingDepth = 32

    static func layout(of encoding: String, pointerSize: Int = 8) -> ObjCTypeLayout? {
        guard !encoding.isEmpty else { return nil }
        var parser = Parser(encoding, pointerSize: pointerSize)
        let layout = parser.parseType()
        // A size that overflows or a nesting past the bound stops the parse
        // mid-string, so nothing it decoded is trusted, not even an enclosing
        // pointer's size.
        return parser.declined ? nil : layout
    }

    private struct Parser {
        let characters: [Character]
        let pointerSize: Int
        var index = 0
        var depth = 0
        /// Set by an overflowing size or count, or by nesting past
        /// `maximumNestingDepth`. The whole encoding then has no layout.
        private(set) var declined = false

        init(_ text: String, pointerSize: Int) {
            self.characters = Array(text)
            self.pointerSize = pointerSize
        }

        var current: Character? { index < characters.count ? characters[index] : nil }

        mutating func advance() { index += 1 }

        mutating func parseType() -> ObjCTypeLayout? {
            guard depth < ObjCTypeLayoutDecoder.maximumNestingDepth else { return decline() }
            depth += 1
            defer { depth -= 1 }
            // const/in/out/bycopy/byref/oneway/atomic qualifiers do not change
            // storage layout.
            while let c = current, "rnNoORVA".contains(c) { advance() }
            guard let code = current else { return nil }
            advance()

            switch code {
            case "c", "C", "B": return .init(size: 1, alignment: 1)
            case "s", "S": return .init(size: 2, alignment: 2)
            // `l` and `L` are 32 bits on 64-bit platforms, as the runtime's
            // NSGetSizeAndAlignment measures them; LP64's `long` encodes as `q`.
            case "i", "I", "f", "l", "L": return .init(size: 4, alignment: 4)
            case "q", "Q", "d", "D": return .init(size: 8, alignment: 8)
            case "t", "T": return .init(size: 16, alignment: 16)
            case "@":
                if current == "?" { advance() } // block
                else { skipQuotedName() }        // @"Class<Protocol>"
                return pointer()
            case "#", ":", "*", "%":
                return pointer()
            case "^":
                // Consume the pointee so nested encodings advance correctly;
                // its own layout cannot change the pointer's storage.
                _ = parseType()
                return pointer()
            case "[": return parseArray()
            case "{": return parseAggregate(end: "}", isUnion: false)
            case "(": return parseAggregate(end: ")", isUnion: true)
            case "b":
                guard let width = parseNumber(), width > 0,
                      let rounded = sum(width, 7) else { return nil }
                return .init(size: rounded / 8, alignment: 1)
            case "j":
                guard let element = parseType(),
                      let size = product(element.size, 2) else { return nil }
                return .init(size: size, alignment: element.alignment)
            case "v", "?": return nil
            default: return nil
            }
        }

        mutating func parseArray() -> ObjCTypeLayout? {
            guard let count = parseNumber(), let element = parseType(), current == "]",
                  let size = product(element.size, count) else { return nil }
            advance()
            return .init(size: size, alignment: element.alignment)
        }

        mutating func parseAggregate(end: Character, isUnion: Bool) -> ObjCTypeLayout? {
            // Skip the aggregate's tag up to '=' (definition) or the closer
            // (opaque forward declaration).
            while let c = current, c != "=", c != end { advance() }
            guard current == "=" else {
                if current == end { advance() }
                return nil
            }
            advance()

            var size = 0
            var alignment = 1
            var sawField = false
            while let c = current, c != end {
                skipQuotedName() // optional quoted struct field name
                guard current != end, let field = parseType() else { return nil }
                sawField = true
                alignment = max(alignment, field.alignment)
                if isUnion {
                    size = max(size, field.size)
                } else {
                    guard let start = align(size, to: field.alignment),
                          let next = sum(start, field.size) else { return nil }
                    size = next
                }
            }
            // An empty definition (`{Opaque=}`, a pointee) has no layout, but
            // its closer is still consumed: left in place, it closed the
            // enclosing aggregate, and `{S=^{Opaque=}q}` measured 8 bytes.
            guard current == end else { return nil }
            advance()
            guard sawField, let padded = align(size, to: alignment) else { return nil }
            return .init(size: padded, alignment: alignment)
        }

        mutating func skipQuotedName() {
            guard current == "\"" else { return }
            advance()
            while let c = current {
                advance()
                if c == "\"" { break }
            }
        }

        /// A decimal count or width; nil when there are no digits, or when
        /// the digits overflow `Int` (and the parse declines).
        mutating func parseNumber() -> Int? {
            var value = 0
            var found = false
            while let c = current, let digit = c.wholeNumberValue {
                found = true
                guard let shifted = product(value, 10), let next = sum(shifted, digit) else { return nil }
                value = next
                advance()
            }
            return found ? value : nil
        }

        func pointer() -> ObjCTypeLayout {
            .init(size: pointerSize, alignment: pointerSize)
        }

        mutating func align(_ value: Int, to alignment: Int) -> Int? {
            guard alignment > 1 else { return value }
            guard let raised = sum(value, alignment - 1) else { return nil }
            return raised & ~(alignment - 1)
        }

        mutating func decline() -> ObjCTypeLayout? {
            declined = true
            return nil
        }

        /// `a + b`, or nil when it overflows, which declines the parse.
        mutating func sum(_ a: Int, _ b: Int) -> Int? {
            let (value, overflow) = a.addingReportingOverflow(b)
            if overflow { declined = true; return nil }
            return value
        }

        /// `a * b`, or nil when it overflows, which declines the parse.
        mutating func product(_ a: Int, _ b: Int) -> Int? {
            let (value, overflow) = a.multipliedReportingOverflow(by: b)
            if overflow { declined = true; return nil }
            return value
        }
    }
}
