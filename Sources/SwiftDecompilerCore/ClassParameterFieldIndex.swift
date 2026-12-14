import Foundation
import MachOKit

/// The classes whose stored fields a free function may name through a
/// parameter: `h.v` in `func read(_ h: Holder)`, where `h` is one pointer
/// register and `v` sits at a constant offset from it.
///
/// An entry is a claim that the demangled name in a signature IS this class,
/// and that its `FieldMap` offsets are what the code uses. So it is keyed by
/// the exact qualified name (never a last-component match, which would hand
/// `Other.Holder` this module's `Holder`). That key is what makes a shared
/// simple name harmless: `A.Shared` and `B.Shared` are different keys, whatever
/// `FieldMapBuilder` did with the simple one, and a private class has no
/// qualified key at all. A class goes in unless its layout is in doubt:
///
/// - a class published with a class metadata base offset (`…CMo`, what library
///   evolution emits, and any class over a resilient base) is out: its offsets
///   are the runtime's to give, through `Wvd` globals.
///
/// A generic class has no entry to find: a bound parameter prints with its
/// arguments (`F.Box<Swift.Int>`), which no key has.
///
/// Field-level declines stay with `FieldMap`: an ObjC or cross-module ancestor
/// leaves no trusted prefix, and an inherited field is not in the map.
struct ClassParameterFieldIndex: Sendable {
    private let maps: [String: FieldMap]
    private let classTypeIndex: ClassTypeIndex
    private let runtimeLaidOut: Set<String>

    init(
        fieldMaps: [String: FieldMap] = [:], classTypeIndex: ClassTypeIndex = ClassTypeIndex(),
        runtimeLaidOut: Set<String> = []
    ) {
        var maps: [String: FieldMap] = [:]
        for (name, map) in fieldMaps where name.contains(".") {
            guard classTypeIndex.isClass(name), !classTypeIndex.isValueType(name),
                  !runtimeLaidOut.contains(name)
            else { continue }
            maps[name] = map
        }
        self.maps = maps
        self.classTypeIndex = classTypeIndex
        self.runtimeLaidOut = runtimeLaidOut
    }

    /// Whether a parameter whose whole type is `typeName` is a class of
    /// this image, by the same test a field map's entry passes, whether or
    /// not the class has a field map: a class with no stored property has
    /// none, and its vtable still names a call through the parameter.
    func isClassParameter(_ typeName: String) -> Bool {
        typeName.contains(".") && classTypeIndex.isClass(typeName) && !runtimeLaidOut.contains(typeName)
    }

    /// The field map of a parameter whose whole type is `typeName`, as the
    /// signature prints it. Anything but a bare class name (`inout F.Holder`,
    /// `Swift.Optional<F.Holder>`, `F.Holder.Type`, `F.Box<Swift.Int>`) is a
    /// different value and has no entry.
    func fieldMap(ofParameterType typeName: String) -> FieldMap? {
        maps[typeName] ?? Self.nativeArrayStorageMap(ofParameterType: typeName, isValueElement: isValueElement)
            ?? Self.nativeDictionaryStorageMap(ofParameterType: typeName, isValueElement: isValueElement)
            ?? Self.nativeSetStorageMap(ofParameterType: typeName, isValueElement: isValueElement)
    }

    /// Whether a collection element printed as `typeName` can never be a
    /// class or an Objective-C existential: a listed standard value type,
    /// or a struct or enum by the image's evidence. A name the image also
    /// proves a class is neither.
    func isValueElement(_ typeName: String) -> Bool {
        Self.nativeArrayElements.contains(typeName)
            || (classTypeIndex.isValueType(typeName) && !classTypeIndex.hasConflictingKind(typeName))
    }

    /// Element types that are never a class or an Objective-C existential,
    /// by name: an `Array` of one always has native storage
    /// (`_ArrayBuffer._isNative`, stdlib/public/core/ArrayBuffer.swift),
    /// so its one word is the storage object and no bridged `NSArray`.
    static let nativeArrayElements: Set<String> = [
        "Swift.Int", "Swift.Int8", "Swift.Int16", "Swift.Int32", "Swift.Int64",
        "Swift.UInt", "Swift.UInt8", "Swift.UInt16", "Swift.UInt32", "Swift.UInt64",
        "Swift.Double", "Swift.Float", "Swift.Bool", "Swift.String", "Swift.Character",
    ]
    /// Native array storage is a heap object header and then
    /// `_SwiftArrayBodyStorage { count; _capacityAndFlags }`
    /// (SwiftShims/GlobalObjects.h, frozen ABI). Only the count is a
    /// field: the next word is the capacity shifted with a flag, and no
    /// property of the array.
    static let arrayStorageCountOffset = 16, arrayStorageWordBytes = 8

    /// The storage layout of a parameter whose whole type is
    /// `Swift.Array<E>` for an `E` of `nativeArrayElements`: its `count`.
    /// Any other array (a class, existential, generic or image-defined
    /// element) has no entry.
    static func nativeArrayStorageMap(
        ofParameterType typeName: String, isValueElement: (String) -> Bool = nativeArrayElements.contains
    ) -> FieldMap? {
        let prefix = "Swift.Array<"
        guard typeName.hasPrefix(prefix), typeName.hasSuffix(">"),
              isValueElement(String(typeName.dropFirst(prefix.count).dropLast()))
        else { return nil }
        return FieldMap(
            typeName: typeName, instanceSize: arrayStorageCountOffset + arrayStorageWordBytes,
            fields: [(offset: arrayStorageCountOffset, bytes: arrayStorageWordBytes, name: "count", typeEncoding: "q")])
    }

    /// Native dictionary storage is `__RawDictionaryStorage`: a heap object
    /// header, then `_count`, `_capacity`, `_scale`…
    /// (stdlib/public/core/DictionaryStorage.swift, laid out for the
    /// runtime's static empty singleton). Its own rule, not the array's:
    /// the count, and the capacity `Dictionary.capacity` returns as it is
    /// (`_NativeDictionary.capacity`), unlike an array's shifted word.
    static let dictionaryStorageCountOffset = 16, dictionaryStorageWordBytes = 8
    static let dictionaryStorageCapacityOffset = 24

    /// The storage layout of a parameter whose whole type is
    /// `Swift.Dictionary<K, V>` when `K` or `V` is of
    /// `nativeArrayElements`: a dictionary whose key or value can never be
    /// a class is always native (`Dictionary._Variant.guaranteedNative`,
    /// DictionaryVariant.swift), so its one word is the storage object and
    /// no bridged `NSDictionary`. Any other dictionary has no entry.
    static func nativeDictionaryStorageMap(
        ofParameterType typeName: String, isValueElement: (String) -> Bool = nativeArrayElements.contains
    ) -> FieldMap? {
        let prefix = "Swift.Dictionary<"
        guard typeName.hasPrefix(prefix), typeName.hasSuffix(">") else { return nil }
        let arguments = DisassembledFunction.splitTopLevelArguments(typeName.dropFirst(prefix.count).dropLast())
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard arguments.count == 2, arguments.contains(where: isValueElement) else { return nil }
        return FieldMap(
            typeName: typeName, instanceSize: dictionaryStorageCapacityOffset + dictionaryStorageWordBytes,
            fields: [
                (offset: dictionaryStorageCountOffset, bytes: dictionaryStorageWordBytes, name: "count", typeEncoding: "q"),
                (offset: dictionaryStorageCapacityOffset, bytes: dictionaryStorageWordBytes, name: "capacity", typeEncoding: "q"),
            ])
    }

    /// Native set storage is `__RawSetStorage`: a heap object header, then
    /// `_count`, `_capacity`, `_scale`… (stdlib/public/core/SetStorage.swift).
    /// Its own rule, not the dictionary's: the count, and the capacity
    /// `Set.capacity` returns as it is (`_NativeSet.capacity`).
    static let setStorageCountOffset = 16, setStorageWordBytes = 8
    static let setStorageCapacityOffset = 24

    /// The storage layout of a parameter whose whole type is
    /// `Swift.Set<E>` for an `E` of `nativeArrayElements`: a set whose
    /// element can never be a class is always native
    /// (`Set._Variant.guaranteedNative`, SetVariant.swift), so its one
    /// word is the storage object and no bridged `NSSet`. Any other set
    /// has no entry.
    static func nativeSetStorageMap(
        ofParameterType typeName: String, isValueElement: (String) -> Bool = nativeArrayElements.contains
    ) -> FieldMap? {
        let prefix = "Swift.Set<"
        guard typeName.hasPrefix(prefix), typeName.hasSuffix(">"),
              isValueElement(String(typeName.dropFirst(prefix.count).dropLast()))
        else { return nil }
        return FieldMap(
            typeName: typeName, instanceSize: setStorageCapacityOffset + setStorageWordBytes,
            fields: [
                (offset: setStorageCountOffset, bytes: setStorageWordBytes, name: "count", typeEncoding: "q"),
                (offset: setStorageCapacityOffset, bytes: setStorageWordBytes, name: "capacity", typeEncoding: "q"),
            ])
    }

    static func build(
        in machO: MachOFile, fieldMaps: [String: FieldMap], classTypeIndex: ClassTypeIndex,
        demangle: (String) -> String?
    ) -> ClassParameterFieldIndex {
        var runtimeLaidOut: Set<String> = []
        let basePrefix = "class metadata base offset for "
        for symbol in machO.symbols where symbol.name.hasSuffix("CMo") {
            guard let printed = demangle(symbol.name), printed.hasPrefix(basePrefix) else { continue }
            runtimeLaidOut.insert(String(printed.dropFirst(basePrefix.count)))
        }
        return ClassParameterFieldIndex(fieldMaps: fieldMaps, classTypeIndex: classTypeIndex,
                                        runtimeLaidOut: runtimeLaidOut)
    }
}

extension Disassembler {
    /// The field maps of a free function's class parameters, by argument
    /// index. `scalarArguments` is the register each parameter arrived in, so
    /// only a parameter whose one register is proven gets a map.
    ///
    /// Free functions only: a method's or closure's name has no one reading
    /// here, and neither do specializations, which may have changed what is
    /// passed. An async function's parameters do not stay in registers past
    /// its first suspension.
    static func classArgumentFieldMaps(
        of function: DisassembledFunction, scalarArguments: [String: Int], index: ClassParameterFieldIndex
    ) -> [Int: FieldMap] {
        classArguments(of: function, scalarArguments: scalarArguments, index: index).compactMapValues(\.map)
    }

    /// Each class parameter's exact qualified type, as the signature prints
    /// it, with its field map when the class has one: the parameters with a
    /// map are those `classArgumentFieldMaps` gives.
    static func classArguments(
        of function: DisassembledFunction, scalarArguments: [String: Int], index: ClassParameterFieldIndex
    ) -> [Int: (type: String, map: FieldMap?)] {
        guard let printed = function.analysisName else { return [:] }
        // A function signature specialization that keeps every parameter in
        // place (`<Return = Owned To Guaranteed>`, `<Arg[0] = Owned To
        // Guaranteed>`) takes its original's formals, so it names their
        // fields as its original does. Its own name has spaces and was not
        // read: `getNext(_ a: Node) -> Node? { a.next }`'s clone loaded
        // `[arg0 + 0x18]` and rendered `return ?`.
        let name = printed.hasPrefix("function signature specialization <")
            && signatureSpecializationKeepsLayout(printed) && !signatureSpecializationDropsAnArgument(printed)
            ? String(withoutSignatureSpecializationClauses(printed)) : printed
        guard let signature = DisassembledFunction.splitSignature(name),
              !signature.isAsync,
              let range = DisassembledFunction.outermostArgumentListRange(of: signature.head)
        else { return [:] }
        var head = signature.head[..<range.lowerBound].dropLast()
        if let open = head.firstIndex(of: "<") {
            guard head.hasSuffix(">") else { return [:] }
            head = head[..<open]
        }
        guard head.filter({ $0 == "." }).count == 1,
              head.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        else { return [:] }
        let parameters = DisassembledFunction.splitTopLevelArguments(signature.head[range])
        var maps: [Int: (type: String, map: FieldMap?)] = [:]
        for argument in scalarArguments.values where parameters.indices.contains(argument) {
            let type = parameterType(parameters[argument])
            if let map = index.fieldMap(ofParameterType: type) {
                maps[argument] = (type, map)
            } else if index.isClassParameter(type) {
                maps[argument] = (type, nil)
            }
        }
        return maps
    }

    /// The field `arg<n>.field` when a store of `write.bytes` at `offset`
    /// from the write's base is exactly one field of a class argument, with
    /// the argument's field map, which holds the field's type. The base must
    /// be that argument at this store: a parameter reassigned in the body is
    /// not `.argument` any more, so its stores keep their raw address.
    static func classArgumentField(of write: MemoryWrite, offset: Int64, maps: [Int: FieldMap])
        -> (argument: Int, name: String, map: FieldMap)? {
        guard !maps.isEmpty, write.kind == "address", write.bytes <= 8,
              write.indexRegister == nil, !write.indexed
        else { return nil }
        let argument: Int, delta: Int64
        switch write.base {
        case .argument(let index):
            (argument, delta) = (index, 0)
        case .binary(.add, .argument(let index), .immediate(let constant)) where constant < 1 << 32:
            (argument, delta) = (index, Int64(constant))
        default:
            return nil
        }
        guard let map = maps[argument], case .success(.whole(let name, _)) =
            map.lookup(offset: Int(delta + offset), bytes: write.bytes)
        else { return nil }
        return (argument, name, map)
    }

    /// Per field, the width a load must have to read that field and nothing
    /// else: offset to bytes, for each field one register can hold.
    static func wholeWordFieldWidths(of map: FieldMap) -> [Int: Int] {
        var widths: [Int: Int] = [:]
        for field in map.fields where field.bytes <= 8 {
            if case .success(.whole) = map.lookup(offset: field.offset, bytes: field.bytes) {
                widths[field.offset] = field.bytes
            }
        }
        return widths
    }
}
