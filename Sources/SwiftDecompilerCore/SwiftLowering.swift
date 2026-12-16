/// How a Swift value of a demangled type travels: in no register, one
/// integer register, one floating-point register, several registers, or
/// not provably in registers at all.
///
/// One classification for every consumer that asks the question. Entry
/// seeding, call layout, the register a result is read from and whether a
/// callee returns through x8 each kept their own type list, and the lists
/// disagreed: the x8 check took any type spelling ` -> ` as a closure in
/// registers, so a tuple of three closures (six words) and
/// `Dictionary<Int, Int>.Iterator` (40 bytes) read as direct results
/// while the result-register check declined both. Facts here follow
/// swift/docs/ABI/TypeLayout.rst and the calling convention's rule that a
/// value of at most four words is returned in registers
/// (docs/ABI/CallingConvention.rst, "Physical Conventions").
enum SwiftLowering: Equatable, Sendable {
    /// No value: `()`, `Never`, a one-case enum.
    case zeroSized
    /// One integer register: an integer, Bool, pointer, reference, `any
    /// Error`, a one-pointer collection, a no-payload enum of two or more
    /// cases, an Optional of a pointer or reference.
    case oneInteger
    /// One floating-point register.
    case oneFloat
    /// One whole vector register holding several lanes: `SIMD2<Float>` is
    /// one `<2 x float>` in d0, not two scalar floats (GenType.cpp's vector
    /// lowering). It takes one floating-point register, but no lane is the
    /// value: nothing reads it as a scalar.
    case oneVector
    /// In registers, more than one or of a layout not modelled further: a
    /// String's two words, an Optional scalar's payload and tag, a closure's
    /// function and context, a buffer pointer, a metatype.
    case direct
    /// Not proven to travel in registers: a struct, payload enum, tuple,
    /// generic parameter, existential or anything unlisted.
    case unknown

    /// Whether the value travels in registers, so a result never uses x8.
    var isDirect: Bool { self != .unknown }

    static func of(
        _ type: String, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> SwiftLowering {
        let type = type.trimmingCharacters(in: .whitespaces)
        // A resilient enum is passed by address, whatever its cases.
        if enumCaseIndex.isResilient(type) { return .unknown }
        if ["()", "Swift.Void", "Swift.Never"].contains(type) || enumCaseIndex.isSingleCaseEnum(type) {
            return .zeroSized
        }
        if floats.contains(type) { return .oneFloat }
        if vectors.contains(type) { return .oneVector }
        if let payload = Disassembler.optionalPayload(type) {
            // A pointer or reference optional is nil as 0 in one register; any
            // other payload adds a tag or uses an extra inhabitant, which this
            // does not model, so it is direct only when the payload is.
            if Disassembler.isSingleRegisterPointer(payload) || classTypeIndex.isClass(payload)
                || payload == "Swift.AnyObject" {
                return .oneInteger
            }
            return of(payload, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex).isDirect
                ? .direct : .unknown
        }
        // A variadic parameter (`Any...`) is passed as its Array.
        if type.hasSuffix("..."), type.count > 3 { return .oneInteger }
        if integers.contains(type) || Disassembler.isSingleRegisterPointer(type)
            || onePointerGenerics.contains(where: { isWhole(type, generic: $0) })
            || enumCaseIndex.isNoPayloadEnum(type) || classTypeIndex.isClass(type) {
            return .oneInteger
        }
        // An `Any` existential metatype is its metadata pointer alone: `Any`
        // has no protocol, so no witness table follows it (`_typeName(_:
        // qualified:)`). Any other `.Type` may be thin (no register) or carry
        // witness tables.
        if type == "Any.Type" || type == "Swift.Any.Type" { return .oneInteger }
        // `AnyObject` is a layout constraint, not a protocol with witnesses:
        // its existential metatype is the class's metadata pointer alone
        // (measured: `pick(_:_:_:)` selects between x1 and x2, `pass(_:_:)`
        // takes its Int in x1).
        if type == "AnyObject.Type" || type == "Swift.AnyObject.Type" { return .oneInteger }
        if multiWord.contains(type) || multiWordGenerics.contains(where: { isWhole(type, generic: $0) })
            || type.hasSuffix(".Protocol") || isFunctionType(type) {
            return .direct
        }
        // Any other metatype is a metadata pointer (or nothing, when thin)
        // and, when existential, one witness table for each protocol that
        // has one. Five words leave the registers.
        if type.hasSuffix(".Type") {
            return metatypeWordBound(type) <= maxDirectResultWords ? .direct : .unknown
        }
        return .unknown
    }

    /// Whether `type` is a tuple returned whole in registers: two to four
    /// elements, each one integer or one floating-point register. Four
    /// words is the most a result takes before it goes through x8, and
    /// each bank has that many result registers. A tuple with any other
    /// element (a String, a struct, a nested tuple) is not claimed.
    static func isRegisterTuple(
        _ type: String, enumCaseIndex: EnumCaseIndex = EnumCaseIndex(),
        classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> Bool {
        guard let elements = Disassembler.tupleElements(ofParameter: type),
              elements.count <= maxDirectResultWords else { return false }
        return elements.allSatisfy { element in
            let lowering = of(element.type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
            return lowering == .oneInteger || lowering == .oneFloat
        }
    }

    /// The standard library's frozen fixed-width integers and `Bool`: one
    /// general register each, passed by value wherever they are `self`.
    static let fixedWidthIntegers: Set<String> = [
        "Swift.Bool", "Swift.Int", "Swift.UInt", "Swift.Int8", "Swift.UInt8", "Swift.Int16", "Swift.UInt16",
        "Swift.Int32", "Swift.UInt32", "Swift.Int64", "Swift.UInt64",
        // One frozen `UInt32`, passed the same way.
        "Swift.Unicode.Scalar",
    ]

    /// A result of more words than this is returned through x8.
    private static let maxDirectResultWords = 4
    /// Composition members that are never a protocol with a witness table:
    /// the `AnyObject` layout constraint and the `Sendable` marker.
    private static let witnesslessMembers: Set<String> = ["Swift.AnyObject", "Swift.Sendable"]

    /// The most words the metatype spelled `type` (`….Type`) can take: its
    /// metadata pointer and one witness table for each member of the
    /// composition it names (IRGen's `convertExistentialMetatypeType`).
    ///
    /// An existential metatype prints as its members joined by ` & ` with
    /// the suffix on the last one (`M.P & M.Q.Type`, `any M.P & M.Q<…>.Type`),
    /// and the name does not say which members are protocols with witness
    /// tables: a superclass, an `@objc` protocol and a marker protocol of
    /// another module take none and are counted as one each. A concrete
    /// metatype (`M.S.Type`, `M.G<M.P & M.Q>.Type`) has one member and is
    /// one word or none.
    private static func metatypeWordBound(_ type: String) -> Int {
        var members: [Substring] = []
        var depth = 0
        var start = type.startIndex
        var index = type.startIndex
        while index < type.endIndex {
            let character = type[index]
            if depth == 0, type[index...].hasPrefix(" & ") {
                members.append(type[start..<index])
                index = type.index(index, offsetBy: 3)
                start = index
                continue
            }
            switch character {
            case "(", "<", "[": depth += 1
            // The `>` of an arrow closes nothing.
            case ">" where index > type.startIndex && type[type.index(before: index)] == "-": break
            case ")", ">", "]": depth -= 1
            default: break
            }
            index = type.index(after: index)
        }
        members.append(type[start...])
        // The suffix belongs to the whole composition, and a metatype of a
        // metatype (`M.P & M.Q.Type.Type`) has the same words.
        var last = members.removeLast()
        while last.hasSuffix(".Type") { last = last.dropLast(".Type".count) }
        members.append(last)
        return 1 + members.filter { !witnesslessMembers.contains(String($0)) }.count
    }

    /// Frozen SIMD types that travel in one vector register at every
    /// optimization level (measured: `afterFloat(_: SIMD2<Float>, _: Float)`
    /// reads the vector in v0 and the Float in s1). IRGen's signatures
    /// give each one 64- or 128-bit vector: SIMD3<Float> is `<4 x float>`,
    /// its padding lane no source lane. SIMD8<Float> and SIMD3<Double> are
    /// two (`<4 x float>, <4 x float>`), and are not listed.
    private static let vectors: Set<String> = [
        "Swift.SIMD2<Swift.Float>", "Swift.SIMD3<Swift.Float>", "Swift.SIMD4<Swift.Float>",
        "Swift.SIMD2<Swift.Double>", "Swift.SIMD4<Swift.Int32>",
    ]
    private static let floats: Set<String> = [
        "Swift.Double", "Swift.Float", "Swift.Float16", "Swift.Float32", "Swift.Float64",
        "Swift.CGFloat", "CoreGraphics.CGFloat",
    ]
    private static let integers: Set<String> = [
        "Swift.Bool", "Swift.Int", "Swift.UInt", "Swift.Int8", "Swift.UInt8", "Swift.Int16", "Swift.UInt16",
        "Swift.Int32", "Swift.UInt32", "Swift.Int64", "Swift.UInt64", "Swift.AnyObject",
        // `any Error` is one pointer to its box (SwiftError).
        "Swift.Error",
        // `_rawBits: UInt64` (stdlib/public/core/StringIndex.swift).
        "Swift.String.Index",
        // `case equal, less` (StringComparison.swift).
        "Swift._StringComparisonResult",
        // `@frozen struct Scalar { var _value: UInt32 }`
        // (stdlib/public/core/UnicodeScalar.swift): one 32-bit integer, not
        // the words of a String, which is what `Character` is.
        "Swift.Unicode.Scalar",
        // The compiler's own scalars (`_stdlib_isOSVersionAtLeast…` returns
        // `Builtin.Int1`).
        "Builtin.Int1", "Builtin.Int8", "Builtin.Int16", "Builtin.Int32", "Builtin.Int64", "Builtin.Word",
        "Builtin.RawPointer", "Builtin.NativeObject", "Builtin.BridgeObject", "Builtin.UnknownObject",
    ]
    /// One storage (or bridge) pointer: Array's, ContiguousArray's,
    /// Dictionary's and Set's native value, and the array buffers'.
    private static let onePointerGenerics = [
        "Swift.Array", "Swift.ContiguousArray", "Swift.Dictionary", "Swift.Set",
        "Swift._ArrayBuffer", "Swift._ContiguousArrayBuffer",
        // `@frozen struct Unmanaged { unowned(unsafe) var _value: Instance }`
        // (stdlib/public/core/Unmanaged.swift): the reference's one word,
        // with no retain or release of its own.
        "Swift.Unmanaged",
    ]
    /// Two to four words.
    private static let multiWord: Set<String> = [
        "Swift.String", "Swift._StringGuts", "Swift.Substring", "Swift.Character", "Swift.StaticString",
        "Swift.AnyKeyPath",
    ]
    private static let multiWordGenerics = [
        "Swift.UnsafeBufferPointer", "Swift.UnsafeMutableBufferPointer",
    ]

    /// Whether `type` is `generic<…>` itself, not a type nested in it:
    /// `Swift.Dictionary<Swift.Int, Swift.Int>.Iterator` is 40 bytes, and a
    /// prefix test read it as the dictionary's one pointer.
    static func isWhole(_ type: String, generic: String) -> Bool {
        guard type.hasPrefix(generic + "<"), type.hasSuffix(">") else { return false }
        var depth = 0
        var previous: Character?
        for (offset, character) in type.dropFirst(generic.count).enumerated() {
            defer { previous = character }
            if character == "<" { depth += 1 }
            // A function-valued element still belongs to the collection:
            // `Array<(Int) -> Int>` is one pointer. The arrow's `>` closes
            // neither this generic nor one nested inside it.
            if character == ">", previous != "-" {
                depth -= 1
                if depth == 0 { return offset == type.count - generic.count - 1 }
            }
        }
        return false
    }

    /// Whether `type` is a thick function value: a function and its
    /// context, two words in two integer registers wherever it is passed.
    /// A `@convention(c)`, `(block)` or `(thin)` function is one word, and
    /// a `@differentiable` one is several pairs.
    static func isThickFunctionValue(_ type: String) -> Bool {
        let type = type.trimmingCharacters(in: .whitespaces)
        return !type.contains("@convention(") && isFunctionType(type)
    }

    /// Whether `type` is a C function pointer as a whole: `@convention(c)
    /// (…) -> …`, one pointer in one integer register with no context word
    /// (the demangler prints the convention first: `@convention(c)
    /// @Sendable (…) -> …`). A block is one word too, but its invoke takes
    /// the block object first, and a thin Swift function is not a foreign
    /// one: neither is claimed here. An Optional of one does not start with
    /// the attribute and is not claimed either.
    static func isCFunctionPointer(_ type: String) -> Bool {
        return type.hasPrefix("@convention(c) ") && isFunctionType(type)
    }

    /// Whether `type` is a block as a whole: `@convention(block) (…) ->
    /// …`, one object pointer in one integer register, with no context
    /// word. An Optional of one does not start with the attribute and is
    /// not claimed. This is the formal's footprint only: calling a block
    /// passes the block itself in x0 ahead of the source arguments.
    static func isBlockObject(_ type: String) -> Bool {
        type.hasPrefix("@convention(block) ") && isFunctionType(type)
    }

    /// Whether `type` is a function type as a whole, `(…) -> …` with
    /// attributes, not a tuple or generic that contains one: `((Int) -> Int,
    /// (Int) -> Int, (Int) -> Int)` is six words.
    private static func isFunctionType(_ type: String) -> Bool {
        var rest = Substring(type)
        while rest.hasPrefix("@") {
            guard let space = rest.firstIndex(of: " ") else { return false }
            // A differentiable function value is the original function and
            // its derivative functions, each a pair of words: more than the
            // two an ordinary function value is, and past what registers
            // return. Not proven to travel in registers.
            if rest[..<space].hasPrefix("@differentiable") { return false }
            rest = rest[rest.index(after: space)...]
        }
        guard rest.first == "(" else { return false }
        var depth = 0
        for index in rest.indices {
            // The `>` of an arrow closes nothing.
            if rest[index] == ">", index > rest.startIndex, rest[rest.index(before: index)] == "-" { continue }
            switch rest[index] {
            case "(", "<", "[": depth += 1
            case ")", ">", "]":
                depth -= 1
                if depth == 0 {
                    let tail = rest[rest.index(after: index)...]
                    return tail.hasPrefix(" -> ") || tail.hasPrefix(" throws") || tail.hasPrefix(" async")
                }
            default: break
            }
        }
        return false
    }
}

extension SwiftLowering {
    /// The registers a struct this image lays out in full takes as a direct
    /// argument: how many x and how many v registers, or one x register (its
    /// address) when it is passed indirectly. Nil when any field's
    /// representation is not proven.
    ///
    /// Measured against `swiftc -O -emit-ir` (docs/ABI-INVARIANTS.md, the
    /// struct-lowering oracle): IRGen explodes the struct into its scalar
    /// fields at their byte offsets, nested structs flattened and empty
    /// ones dropped, and the Swift calling convention then merges integer
    /// scalars that are neighbours in offset order and share an 8-byte chunk
    /// into one register (`{Int32, Int32}` is one i64, `{Bool, Bool}` one
    /// i16) while every float or double keeps its own (`{Float, Float}` is
    /// two floats, `{Float, Int32}` a float and an i32). A float between two
    /// integers of one chunk keeps them apart: `{Int16, Float16, Int16}` is
    /// i16, half, i16, three registers, where `{Int16, Int16, Float16}` is
    /// i32, half (clang `SwiftAggLowering::finish` merges `Entries[i - 1]`
    /// with `Entries[i]` only, and never a floating-point entry). More than
    /// four registers in all go indirect (`{Int ×5}`, `{Float ×4, Int}`).
    static func aggregateRegisters(
        of type: String, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> (integers: Int, floats: Int)? {
        guard let footprint = aggregateRegisterFootprint(
            of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
        else { return nil }
        if footprint.integers + footprint.floats > 4 { return (1, 0) }
        return footprint
    }

    /// A complete direct value, never the pointer used to transport an
    /// indirect formal. The latter does not prove an ordinary value receiver.
    static func directAggregateRegisters(
        of type: String, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> (integers: Int, floats: Int)? {
        guard let footprint = aggregateRegisterFootprint(
            of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex),
              footprint.integers + footprint.floats <= 4
        else { return nil }
        return footprint
    }

    private static func aggregateRegisterFootprint(
        of type: String, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex
    ) -> (integers: Int, floats: Int)? {
        // An explicit Void parameter is still a source argument, but the
        // empty tuple has no payload in either register bank. Keep its opaque
        // slot while placing later arguments; dropping the slot would change
        // their source indices. This does not classify tuples containing Void.
        if type == "()" || type == "Swift.Void" { return (0, 0) }
        // An empty struct is laid out, complete, in zero bytes: no register.
        if !classTypeIndex.isClass(type), let map = fieldMaps[type], map.instanceSize == 0,
           map.trustLimitReason == nil, map.fields.isEmpty {
            return (0, 0)
        }
        guard let registers = directValueRegisters(
            of: type, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
        else { return nil }
        let floats = registers.count(where: \.isFloat)
        return (registers.count - floats, floats)
    }

    /// One register of a struct passed directly: the bytes of the value it
    /// carries (integers that share a chunk are merged into one) and its
    /// bank.
    struct ValueRegister: Equatable {
        let begin: Int
        var end: Int
        let isFloat: Bool
    }

    /// The registers a struct's scalars lower to, in the order they are
    /// assigned, each bank counting on its own. Not capped at four: the
    /// caller decides what a longer list means.
    static func directValueRegisters(
        of type: String, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex = EnumCaseIndex(), classTypeIndex: ClassTypeIndex = ClassTypeIndex()
    ) -> [ValueRegister]? {
        var pieces: [ScalarPiece] = []
        guard collectScalars(of: type, at: 0, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex,
                             classTypeIndex: classTypeIndex, depth: 0, pieces: &pieces)
        else { return nil }
        var registers: [ValueRegister] = []
        var previous: ScalarPiece?
        for piece in pieces.sorted(by: { $0.begin < $1.begin }) {
            // Two scalars at the same bytes are not one struct's fields: the
            // layout contradicts itself, and neither reading is counted.
            if let previous, piece.begin < previous.end { return nil }
            // An integer joins the register of the piece just before it when
            // that piece is an integer ending in the chunk this one starts in.
            let joinsPrevious = previous.map { !$0.isFloat && ($0.end - 1) / 8 == piece.begin / 8 } ?? false
            if !piece.isFloat, joinsPrevious {
                registers[registers.count - 1].end = piece.end
            } else {
                registers.append(ValueRegister(begin: piece.begin, end: piece.end, isFloat: piece.isFloat))
            }
            previous = piece
        }
        return registers
    }

    /// The registers a struct receiver passed directly arrives in, in
    /// order, each with the field it is: `{ a: Int16, b: Float16, c: Int16 }`
    /// is a, b, c in an integer, a float and an integer register, the float
    /// keeping the two integers of one chunk apart. A register is a field
    /// only when it holds exactly one scalar field: integers merged into
    /// one register, and a nested struct's scalar, take their place and
    /// name nothing (offset nil). Nil when the layout is not proven or the
    /// value takes more than four registers and goes by address.
    ///
    /// The indexes are the image's own, not defaults: without the class
    /// index a class-typed field read as a struct with nothing in it, took
    /// no register, and the field after it was named in its place
    /// (`PtrRef.r.getter` returned `self.f`).
    ///
    /// `namingTupleElements` also gives a register that is exactly one
    /// element of a tuple field its offset (`tupleElementLeaf`). Only a
    /// caller that renders such an offset as the element may ask: a
    /// receiver's register at the start of `pair` would read `self.pair`.
    static func directReceiverRegisters(
        of map: FieldMap, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex,
        namingTupleElements: Bool = false
    ) -> [(offset: Int?, isFloat: Bool)]? {
        // A generic struct's methods take its metadata too, where a field
        // would be. A class has no value layout, so it yields no registers.
        guard map.isGeneric == false,
              let registers = directValueRegisters(
                of: map.typeName, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex),
              (1...4).contains(registers.count)
        else { return nil }
        return registers.map { register in
            let path = scalarFieldPath(
                in: map, offset: register.begin, bytes: register.end - register.begin, fieldMaps: fieldMaps,
                enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex)
                ?? (namingTupleElements
                    ? tupleElementLeaf(in: map, offset: register.begin, bytes: register.end - register.begin)?.path
                    : nil)
            return (path != nil ? register.begin : nil, register.isFloat)
        }
    }

    /// The names from `map` down to the one scalar at exactly these bytes:
    /// `["n"]` for a field that is itself one register, `["i", "n"]` where
    /// the field is a struct whose whole value is one such field (`struct
    /// Outer { var i: Inner }`, `struct Inner { var n: UInt64 }`), and so
    /// on down. IRGen adds each represented field at its own offset
    /// (GenStruct), so a wrapper's one field is at the wrapper's bytes.
    ///
    /// Only that shape: a field that covers the bytes exactly at each
    /// level. A generic inner layout and two fields sharing the register
    /// give nil. A class-typed field is one register and ends the path:
    /// its map is its instance's and is never descended into.
    static func scalarFieldPath(
        in map: FieldMap, offset: Int, bytes: Int, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex, depth: Int = 0
    ) -> [String]? {
        scalarFieldLeaf(in: map, offset: offset, bytes: bytes, fieldMaps: fieldMaps,
                        enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex, depth: depth)?.path
    }

    /// `scalarFieldPath` with the printed type of the scalar it ends at.
    static func scalarFieldLeaf(
        in map: FieldMap, offset: Int, bytes: Int, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex, depth: Int = 0
    ) -> (path: [String], type: String)? {
        guard depth < maximumFieldPathDepth,
              let field = map.fields.first(where: { $0.offset == offset && $0.bytes == bytes }),
              let type = map.fieldTypeNames[field.name]
        else { return nil }
        switch of(type, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
        case .oneInteger, .oneFloat: return ([field.name], type)
        default: break
        }
        guard let inner = fieldMaps[type], inner.isGeneric == false,
              let rest = scalarFieldLeaf(
                in: inner, offset: 0, bytes: bytes, fieldMaps: fieldMaps, enumCaseIndex: enumCaseIndex,
                classTypeIndex: classTypeIndex, depth: depth + 1)
        else { return nil }
        return ([field.name] + rest.path, rest.type)
    }

    /// The element of a tuple field of `map` that starts at `offset`, and is
    /// exactly `bytes` long when a length is given: `(["pair", "0"],
    /// "Swift.Int")` at offset 0 of `T { pair: (Int, Double) }`. Nil when
    /// the bytes are in no tuple field, the tuple's storage is not proven
    /// (`tupleStorage`, checked against the field's own size and offset as
    /// `collectScalars` checks it), or no element starts there: padding,
    /// or the middle of an element.
    static func tupleElementLeaf(
        in map: FieldMap, offset: Int, bytes: Int? = nil
    ) -> (path: [String], type: String)? {
        guard let field = map.fields.first(where: { $0.offset <= offset && offset < $0.offset + $0.bytes }),
              let type = map.fieldTypeNames[field.name],
              let tuple = tupleStorage(of: type),
              tuple.size == field.bytes, field.offset % tuple.alignment == 0,
              let leaf = tuple.leaves.first(where: { $0.offset == offset - field.offset }),
              bytes == nil || bytes == leaf.bytes
        else { return nil }
        return ([field.name] + leaf.path, leaf.type)
    }

    /// How far a field path is followed: a recursive layout ends here.
    static let maximumFieldPathDepth = 8

    /// One scalar of a tuple: its bytes from the start of the tuple, its
    /// bank, the names from the tuple down to it (a label, or a position)
    /// and its printed type.
    struct TupleLeaf: Equatable {
        let offset: Int
        let bytes: Int
        let isFloat: Bool
        let path: [String]
        let type: String
    }

    /// A tuple's storage: its size (the end of its last element, with no
    /// tail padding), its alignment and its scalars in order.
    struct TupleStorage: Equatable {
        let size: Int
        let alignment: Int
        let leaves: [TupleLeaf]
    }

    /// The scalars a tuple element may be: frozen standard-library types of
    /// one fixed size, aligned to that size. Anything else (a String, an
    /// Optional, a reference, a struct, a generic parameter, `()`) has a
    /// size or an alignment this table does not state.
    private static let tupleScalarStorage: [String: (bytes: Int, isFloat: Bool)] = [
        "Swift.Int": (8, false), "Swift.UInt": (8, false), "Swift.Int64": (8, false), "Swift.UInt64": (8, false),
        "Swift.Int32": (4, false), "Swift.UInt32": (4, false), "Swift.Int16": (2, false), "Swift.UInt16": (2, false),
        "Swift.Int8": (1, false), "Swift.UInt8": (1, false), "Swift.Bool": (1, false),
        "Swift.Double": (8, true), "Swift.Float": (4, true), "Swift.Float16": (2, true),
    ]

    /// How the tuple printed as `type` is stored: each element at the next
    /// offset that is a multiple of its alignment, in order, a nested tuple
    /// laid out the same way at its own alignment (docs/ABI/TypeLayout.rst,
    /// "Fragile Struct and Tuple Layout"; GenTuple.cpp). `(Int8, Int64)` is
    /// bytes 0 and 8 to 15, 16 in all; `((Int64, Int8), Int8)` is 0 to 7, 8
    /// and 9: the outer Int8 follows the inner tuple's size, not its stride.
    ///
    /// Nil unless every element is a scalar of `tupleScalarStorage` or a
    /// tuple of them: a label that does not parse leaves its text in the
    /// type, which then names no scalar.
    static func tupleStorage(of type: String, depth: Int = 0) -> TupleStorage? {
        guard depth < maximumFieldPathDepth, let elements = Disassembler.tupleElements(ofParameter: type)
        else { return nil }
        var offset = 0
        var alignment = 1
        var leaves: [TupleLeaf] = []
        for element in elements {
            if let scalar = tupleScalarStorage[element.type] {
                offset = (offset + scalar.bytes - 1) / scalar.bytes * scalar.bytes
                leaves.append(TupleLeaf(offset: offset, bytes: scalar.bytes, isFloat: scalar.isFloat,
                                        path: [element.label], type: element.type))
                offset += scalar.bytes
                alignment = max(alignment, scalar.bytes)
            } else if let inner = tupleStorage(of: element.type, depth: depth + 1) {
                offset = (offset + inner.alignment - 1) / inner.alignment * inner.alignment
                leaves += inner.leaves.map {
                    TupleLeaf(offset: offset + $0.offset, bytes: $0.bytes, isFloat: $0.isFloat,
                              path: [element.label] + $0.path, type: $0.type)
                }
                offset += inner.size
                alignment = max(alignment, inner.alignment)
            } else {
                return nil
            }
        }
        return TupleStorage(size: offset, alignment: alignment, leaves: leaves)
    }

    /// One scalar a struct lowers to, at its bytes `begin ..< end` from the
    /// start of the outermost value. An integer piece lies within one 8-byte
    /// chunk; padding is no piece.
    private struct ScalarPiece {
        let begin: Int
        let end: Int
        let isFloat: Bool
    }

    private static func collectScalars(
        of type: String, at base: Int, fieldMaps: [String: FieldMap],
        enumCaseIndex: EnumCaseIndex, classTypeIndex: ClassTypeIndex, depth: Int,
        pieces: inout [ScalarPiece]
    ) -> Bool {
        guard depth < 8,
              let map = Disassembler.completeValueLayout(of: type, fieldMaps: fieldMaps, classTypeIndex: classTypeIndex),
              // A possibly resilient type is passed by address, whatever its
              // fields; its layout in memory is still the map's.
              !map.mayBeResilient
        else { return false }
        for field in map.fields {
            let offset = base + field.offset
            guard let fieldType = map.fieldTypeNames[field.name] else { return false }
            switch of(fieldType, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) {
            case .oneInteger:
                // An integer field never straddles a chunk: it is aligned to
                // its size.
                guard field.bytes <= 8, offset % 8 + field.bytes <= 8 else { return false }
                pieces.append(ScalarPiece(begin: offset, end: offset + field.bytes, isFloat: false))
            case .oneFloat:
                pieces.append(ScalarPiece(begin: offset, end: offset + field.bytes, isFloat: true))
            case .zeroSized:
                continue
            default:
                if Disassembler.twoWordStringTypes.contains(fieldType), field.bytes == 16 {
                    // Two whole words, each its own chunk.
                    guard offset % 8 == 0 else { return false }
                    pieces.append(ScalarPiece(begin: offset, end: offset + 8, isFloat: false))
                    pieces.append(ScalarPiece(begin: offset + 8, end: offset + 16, isFloat: false))
                } else if let payload = Disassembler.optionalScalarPayload(ofParameterType: fieldType) {
                    // Its payload's bytes, a Double's included, then a tag
                    // byte: integer data both, so a payload narrower than a
                    // word shares its register with the tag.
                    guard offset % 8 + payload.bytes <= 8 else { return false }
                    let tag = offset + payload.bytes
                    pieces.append(ScalarPiece(begin: offset, end: tag, isFloat: false))
                    pieces.append(ScalarPiece(begin: tag, end: tag + 1, isFloat: false))
                } else if let tuple = tupleStorage(of: fieldType) {
                    // A tuple field is stored as its elements, each at its
                    // own offset from the field's (GenTuple.cpp, GenStruct.cpp):
                    // `T { pair: (Int, Double) }` is an i64 and a double, as
                    // `{ a: Int, b: Double }` is. The image's own layout of
                    // the field must agree with the one derived from the
                    // printed type, in size and in alignment.
                    guard tuple.size == field.bytes, offset % tuple.alignment == 0 else { return false }
                    for leaf in tuple.leaves {
                        pieces.append(ScalarPiece(begin: offset + leaf.offset, end: offset + leaf.offset + leaf.bytes,
                                                  isFloat: leaf.isFloat))
                    }
                } else if !collectScalars(of: fieldType, at: offset, fieldMaps: fieldMaps,
                                          enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex,
                                          depth: depth + 1, pieces: &pieces) {
                    return false
                }
            }
        }
        return true
    }
}
