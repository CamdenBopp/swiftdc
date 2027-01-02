import Foundation
import Demangling
import Synchronization

/// What a Swift symbol's mangled name says about the entity it names and
/// how that entity is declared: its kind, its context, its formals, its
/// result and its effects, each read from the demangler's node tree.
///
/// The printed name says the same things, but reading them back out of the
/// text has to guess where a type ends. A `throws` after the parameter list
/// hid the list from `stripSignature`; a subscript setter's printed type
/// `(Int) -> Int` read as its signature; a closure's result was taken from
/// its enclosing function's last ` -> `; a constrained extension's `< where
/// …>` clause failed an identifier test. The tree has none of those
/// ambiguities: each fact is a node.
///
/// Every value is a pure function of the mangled name. Types are printed
/// with the default options, the same printer that makes the names the rest
/// of the analysis holds, so a type here reads as it does there.
struct SwiftEntitySignature: Sendable, Equatable {
    /// What the entity is.
    enum Kind: String, Sendable {
        case function
        case getter, setter, modify, read
        case subscriptGetter, subscriptSetter, subscriptModify, subscriptRead
        /// A property's `init` accessor.
        case initAccessor
        /// Any other accessor (`willSet`, `didSet`, an addressor).
        case otherAccessor
        case allocator, constructor
        case destructor, deallocator
        case explicitClosure, implicitClosure
        case variableInitializer
        case other
    }

    /// Markers around the entity that change what the symbol's code is,
    /// though not what the entity declares.
    struct Wrappers: OptionSet, Sendable, Hashable {
        let rawValue: UInt16
        /// A generic, function signature or partial specialization: the
        /// body may take fewer or other parameters than the entity declares.
        static let specialization = Wrappers(rawValue: 1 << 0)
        /// `merged …`: one body for several identical functions.
        static let merged = Wrappers(rawValue: 1 << 1)
        static let partialApplyForwarder = Wrappers(rawValue: 1 << 2)
        static let dispatchThunk = Wrappers(rawValue: 1 << 3)
        /// `protocol witness for <requirement> in conformance …`: the entity
        /// is the requirement.
        static let protocolWitness = Wrappers(rawValue: 1 << 4)
        static let objCThunk = Wrappers(rawValue: 1 << 5)
        /// `async function pointer to …`: data, not code.
        static let asyncFunctionPointer = Wrappers(rawValue: 1 << 6)
        /// An async function's resume or suspend partial function.
        static let resumePartialFunction = Wrappers(rawValue: 1 << 7)
        /// A `.cold.1`, `.resume.0` or other suffix: another piece of code.
        static let suffix = Wrappers(rawValue: 1 << 8)
        /// Any other function attribute the demangler prints before the
        /// entity (outlined, distributed, back deployment, dynamic
        /// replacement, …).
        static let otherAttribute = Wrappers(rawValue: 1 << 9)
        /// A function signature specialization that rewrites the result
        /// (`Return = …`): the declared result is not what the body returns.
        static let resultSpecialized = Wrappers(rawValue: 1 << 10)
        /// A function signature specialization: it may drop a dead
        /// parameter, `self` among them, or explode one. A generic
        /// specialization alone substitutes types and keeps every
        /// parameter.
        static let signatureSpecialized = Wrappers(rawValue: 1 << 11)
    }

    let kind: Kind
    let wrappers: Wrappers
    let isStatic: Bool
    /// The nominal type the entity is a member of, one component per
    /// level from its module (`["M", "Outer", "C"]`, `["Swift", "Task"]`):
    /// an extension's extended type, without the extension's module or its
    /// clause. A private type's component prints as the name does, `(C in
    /// _HASH)`. Nil for a free function, a closure, or a member of a type
    /// declared inside a function, whose context has no such path.
    let contextComponents: [String]?
    /// Whether the entity is declared at the top level of its module: a
    /// free function or a global variable's accessor.
    let contextIsModule: Bool
    /// That module's name, for such an entity.
    let contextModule: String?

    /// `contextComponents` joined, as the name prints the type (`M.C`).
    var contextType: String? { contextComponents?.joined(separator: ".") }
    /// The declared formals in source order, each printed as the name
    /// prints it (`Swift.Int`, `inout Swift.Int`, `Swift.Int...`), without
    /// labels. A setter's new value comes first, then a subscript's
    /// indices, the order the setter takes them in. A getter has none but a
    /// subscript getter's indices. Nil when the entity declares no function
    /// type the tree shows.
    let formals: [String]?
    /// The declared result, printed (`()` for Void), without a `sending`
    /// marker. A getter's is its property's type, a subscript getter's its
    /// element. Nil for a setter's, a coroutine's and anything else that
    /// declares none.
    let result: String?
    /// Whether `result` is itself a function type (two words, not the one
    /// value its last arrow names).
    let resultIsFunctionType: Bool
    let isAsync: Bool
    let isThrowing: Bool
    /// A typed `throws(E)`'s E, printed.
    let thrownType: String?
    /// The entity's own generic signature, or its constrained extension's.
    let hasGenericSignature: Bool
    /// Declared in an extension with a `where` clause.
    let isConstrainedExtension: Bool
    /// Declared in an extension of a protocol.
    let extendsProtocol: Bool

    /// Whether the entity declares a function type of its own, whose
    /// formals and result a call has: a function, an initializer, a
    /// closure that prints its type, a subscript's getter or setter.
    var declaresCallSignature: Bool {
        switch kind {
        case .function, .allocator, .constructor, .explicitClosure, .implicitClosure, .subscriptGetter,
             .subscriptSetter:
            return formals != nil && result != nil
        default:
            return false
        }
    }

    /// Whether x20 holds an instance of `contextType` at entry, by the
    /// entity alone: a non-static method, accessor or destructor of a
    /// nominal type, reached as itself. A specialization may drop or
    /// explode `self`, a thunk or witness binds it its own way, and an
    /// initializer's x20 depends on its kind, so none of them is one.
    var isInstanceMember: Bool {
        // A merged function is one body for several functions, perhaps of
        // several types: its x20 is an instance of whichever called it.
        guard wrappers.isDisjoint(with: [
            .specialization, .merged, .partialApplyForwarder, .dispatchThunk, .protocolWitness, .objCThunk,
            .asyncFunctionPointer, .resumePartialFunction, .suffix, .otherAttribute,
        ]) else { return false }
        return declaresInstanceMember
    }

    /// Whether the entity's `self` is of the generic type Self: a member
    /// of a protocol extension with no `where` clause. Such a `self` is
    /// passed as one pointer in the context register, x20, and never
    /// among the argument registers (lib/IRGen/GenCall.cpp,
    /// `hasSelfContextParameter`: every indirect convention, and a
    /// class-bounded generic type). A `where` clause can make Self a
    /// concrete value type (`where Self == Int`), whose words follow the
    /// formals, so a constrained extension proves nothing here.
    var takesSelfAsProtocolSelf: Bool { extendsProtocol && !isConstrainedExtension }

    /// Whether the entity is a non-static method, accessor or destructor
    /// of a nominal type, whatever wraps it. This says what the source
    /// declares, not what the symbol's code takes.
    var declaresInstanceMember: Bool {
        guard !isStatic, contextComponents != nil else { return false }
        switch kind {
        case .function, .getter, .setter, .modify, .read, .subscriptGetter, .subscriptSetter,
             .subscriptModify, .subscriptRead, .initAccessor, .destructor, .deallocator:
            return true
        case .otherAccessor, .allocator, .constructor, .explicitClosure, .implicitClosure, .variableInitializer,
             .other:
            return false
        }
    }
}

extension SwiftEntitySignature {
    /// The signature a mangled name states, or nil when it names no entity
    /// this reads (metadata, descriptors, witness tables, thunks between
    /// conventions) or does not demangle. `mangled` may carry the leading
    /// `_` of a symbol table name.
    static func of(mangled symbol: String) -> SwiftEntitySignature? {
        var mangled = Substring(symbol)
        if mangled.hasPrefix("_$s") { mangled = mangled.dropFirst() }
        guard mangled.hasPrefix("$s") else { return nil }
        return EntitySignatureCache.shared.value(for: String(mangled)) { key in
            guard let global = try? demangleAsNodeTransient(key), global.kind == .global else { return nil }
            return read(global: global)
        }
    }

    /// The signature of a printed name, through the mangled name it was
    /// printed from. Nil when no mangled name printing exactly this text
    /// has been demangled by `Disassembler.demangle`, or when two that
    /// print it state different signatures: then the caller reads the text.
    static func of(printed name: String) -> SwiftEntitySignature? {
        PrintedNameBridge.shared.signature(printing: name)
    }

    /// Reads a `.global` node.
    static func read(global: Node) -> SwiftEntitySignature? {
        read(sequence: Array(global.children), wrappers: [])
    }

    /// Attributes, then exactly one entity, then perhaps a suffix: the
    /// children of a `.global`, and of a partial-apply forwarder or a
    /// dispatch thunk, which hold theirs the same way.
    private static func read(sequence children: [Node], wrappers outer: Wrappers) -> SwiftEntitySignature? {
        var wrappers = outer
        var entity: Node?
        for child in children {
            switch child.kind {
            case .functionSignatureSpecialization, .genericSpecialization, .genericSpecializationPrespecialized,
                 .genericSpecializationNotReAbstracted, .genericPartialSpecialization,
                 .genericPartialSpecializationNotReAbstracted, .genericSpecializationInResilienceDomain,
                 .inlinedGenericFunction:
                wrappers.insert(.specialization)
                if child.kind == .functionSignatureSpecialization { wrappers.insert(.signatureSpecialized) }
                if child.kind == .functionSignatureSpecialization,
                   child.children.contains(where: { $0.kind == .functionSignatureSpecializationReturn }) {
                    wrappers.insert(.resultSpecialized)
                }
            case .mergedFunction:
                wrappers.insert(.merged)
            case .objCAttribute:
                wrappers.insert(.objCThunk)
            case .asyncFunctionPointer:
                wrappers.insert(.asyncFunctionPointer)
            case .asyncAwaitResumePartialFunction, .asyncSuspendResumePartialFunction:
                wrappers.insert(.resumePartialFunction)
            case .partialApplyForwarder where child.children.isEmpty:
                wrappers.insert(.partialApplyForwarder)
            case .partialApplyForwarder, .dispatchThunk, .protocolWitness:
                // These hold their entity as a child, below.
                guard entity == nil else { return nil }
                entity = child
            case .suffix:
                wrappers.insert(.suffix)
            case .outlinedVariable, .outlinedReadOnlyObject, .accessibleFunctionRecord, .hasSymbolQuery,
                 .coroFunctionPointer, .dynamicallyReplaceableFunctionKey, .dynamicallyReplaceableFunctionVar:
                // Data named after the entity, not its code.
                return nil
            default:
                if child.kind.isFunctionAttr {
                    wrappers.insert(.otherAttribute)
                } else {
                    // Exactly one entity follows the attributes.
                    guard entity == nil else { return nil }
                    entity = child
                }
            }
        }
        guard let node = entity else { return nil }
        switch node.kind {
        case .partialApplyForwarder:
            return read(sequence: Array(node.children), wrappers: wrappers.union(.partialApplyForwarder))
        case .dispatchThunk:
            return read(sequence: Array(node.children), wrappers: wrappers.union(.dispatchThunk))
        case .protocolWitness:
            // [conformance, requirement]
            guard node.children.count == 2, let requirement = node.children.last else { return nil }
            return read(sequence: [requirement], wrappers: wrappers.union(.protocolWitness))
        default:
            return read(entity: node, wrappers: wrappers)
        }
    }

    private static func read(entity outer: Node, wrappers: Wrappers) -> SwiftEntitySignature? {
        var entity = outer
        var isStatic = false
        if entity.kind == .static {
            guard entity.children.count == 1, let inner = entity.children.first else { return nil }
            isStatic = true
            entity = inner
        }
        var builder = Builder(wrappers: wrappers, isStatic: isStatic)
        switch entity.kind {
        case .function:
            builder.kind = .function
            guard builder.readContext(entity.children.first),
                  builder.readDeclaredType(entity.children.last(where: { $0.kind == .type }))
            else { return nil }
        case .allocator, .constructor:
            builder.kind = entity.kind == .allocator ? .allocator : .constructor
            guard builder.readContext(entity.children.first),
                  builder.readDeclaredType(entity.children.last(where: { $0.kind == .type }))
            else { return nil }
        case .destructor, .deallocator, .isolatedDeallocator:
            builder.kind = entity.kind == .destructor ? .destructor : .deallocator
            guard builder.readContext(entity.children.first) else { return nil }
        case .explicitClosure, .implicitClosure:
            builder.kind = entity.kind == .explicitClosure ? .explicitClosure : .implicitClosure
            // `closure #N (type) in <context>`: the context is a whole
            // entity, never a nominal type, and the type is the closure's.
            if let type = entity.children.last, type.kind == .type {
                guard builder.readDeclaredType(type) else { return nil }
            }
        case .initializer:
            builder.kind = .variableInitializer
        case .keyPathGetterThunkHelper, .keyPathSetterThunkHelper:
            // `key path setter for X.subscript(I) -> E : Root` prints the
            // subscript's type, not its own: it takes the value or new
            // value's address, the base's address, the index packet and
            // its size, and returns nothing. Read as the subscript, a
            // setter took `self: arg0.y` for the base and ended `return ?`
            // (sprint #200 agent, kp2.swift).
            builder.kind = .other
        case .getter, .setter, .modifyAccessor, .readAccessor, .yieldingMutateAccessor,
             .yieldingBorrowAccessor, .willSet, .didSet, .initAccessor, .unsafeAddressor,
             .unsafeMutableAddressor, .owningAddressor, .nativeOwningAddressor, .borrowAccessor,
             .mutateAccessor, .globalGetter, .materializeForSet:
            guard entity.children.count == 1, let storage = entity.children.first else { return nil }
            guard builder.readAccessor(entity.kind, of: storage) else { return nil }
        case .valueWitness, .typeMetadataAccessFunction, .typeMetadataCompletionFunction,
             .typeMetadataInstantiationFunction, .lazyProtocolWitnessTableAccessor, .baseWitnessTableAccessor,
             .associatedTypeWitnessTableAccessor, .methodLookupFunction, .globalVariableOnceFunction,
             .outlinedCopy, .outlinedConsume, .outlinedDestroy, .outlinedInitializeWithTake,
             .outlinedInitializeWithCopy:
            // Code the compiler makes for a type or a variable. It has no function type
            // of its own, and for a type declared inside a function its
            // name prints that function's: `getEnumTagSinglePayload value
            // witness for Badge #1 in M.badgeHash(_: Swift.Int, local:
            // Swift.Bool) -> Swift.AnyHashable`. With no tree the text
            // was read, and the witness took `local` for its second
            // argument, the empty-case count: `cbz w1` lost its 32-bit mask.
            builder.kind = .other
        default:
            return nil
        }
        return builder.signature
    }

    private struct Builder {
        let wrappers: Wrappers
        let isStatic: Bool
        var kind: Kind = .other
        var contextComponents: [String]?
        var contextIsModule = false
        var contextModule: String?
        var formals: [String]?
        var result: String?
        var resultIsFunctionType = false
        var isAsync = false
        var isThrowing = false
        var thrownType: String?
        var hasGenericSignature = false
        var isConstrainedExtension = false
        var extendsProtocol = false

        init(wrappers: Wrappers, isStatic: Bool) {
            self.wrappers = wrappers
            self.isStatic = isStatic
        }

        var signature: SwiftEntitySignature {
            SwiftEntitySignature(
                kind: kind, wrappers: wrappers, isStatic: isStatic, contextComponents: contextComponents,
                contextIsModule: contextIsModule, contextModule: contextModule, formals: formals,
                result: result, resultIsFunctionType: resultIsFunctionType, isAsync: isAsync,
                isThrowing: isThrowing, thrownType: thrownType, hasGenericSignature: hasGenericSignature,
                isConstrainedExtension: isConstrainedExtension, extendsProtocol: extendsProtocol)
        }

        /// The context node of a member: a nominal type, an extension of
        /// one, or a module (a free function). Anything else (a function
        /// for a local entity) has no nominal context.
        mutating func readContext(_ node: Node?) -> Bool {
            guard let node else { return false }
            contextComponents = nil
            contextIsModule = false
            contextModule = nil
            switch node.kind {
            case .module:
                contextIsModule = true
                contextModule = node.text
            case .class, .structure, .enum, .protocol, .typeAlias, .otherNominalType:
                contextComponents = SwiftEntitySignature.components(of: node)
            case .extension:
                // [module, extended type, generic signature?]
                guard node.children.count >= 2 else { return false }
                contextComponents = SwiftEntitySignature.components(of: node.children[1])
                extendsProtocol = node.children[1].kind == .protocol
                if node.children.count >= 3, node.children[2].kind == .dependentGenericSignature {
                    isConstrainedExtension = true
                    hasGenericSignature = true
                }
            default:
                break
            }
            return true
        }

        /// A function entity's last child, its `.type`.
        mutating func readDeclaredType(_ node: Node?) -> Bool {
            guard let node, node.kind == .type, var type = node.children.first else { return false }
            if type.kind == .dependentGenericType {
                hasGenericSignature = true
                guard let inner = type.children.last, inner.kind == .type, let function = inner.children.first
                else { return false }
                type = function
            }
            guard let parts = SwiftEntitySignature.functionParts(type) else {
                // A function declared with a type the tree does not spell
                // as a function: nothing is read from it.
                return true
            }
            formals = parts.formals
            result = parts.result
            resultIsFunctionType = parts.resultIsFunctionType
            isAsync = parts.isAsync
            isThrowing = parts.isThrowing
            thrownType = parts.thrownType
            return true
        }

        /// An accessor of a variable or a subscript.
        mutating func readAccessor(_ accessor: Node.Kind, of storage: Node) -> Bool {
            switch storage.kind {
            case .variable:
                // [context, name, type]
                guard storage.children.count >= 3, readContext(storage.children.first),
                      let typeNode = storage.children.last, typeNode.kind == .type
                else { return false }
                let type = SwiftEntitySignature.printed(typeNode)
                switch accessor {
                case .getter, .globalGetter:
                    kind = .getter
                    formals = []
                    result = type
                    resultIsFunctionType = SwiftEntitySignature.isFunctionType(typeNode)
                case .setter:
                    kind = .setter
                    formals = [type]
                    result = "()"
                case .modifyAccessor, .yieldingMutateAccessor:
                    kind = .modify
                case .readAccessor, .yieldingBorrowAccessor:
                    kind = .read
                case .initAccessor:
                    kind = .initAccessor
                default:
                    kind = .otherAccessor
                }
            case .subscript:
                // [context, labels?, type, private name?]
                guard readContext(storage.children.first),
                      let typeNode = storage.children.first(where: { $0.kind == .type })
                else { return false }
                var type = typeNode.children.first
                if type?.kind == .dependentGenericType {
                    hasGenericSignature = true
                    type = type?.children.last?.children.first
                }
                guard let type, let parts = SwiftEntitySignature.functionParts(type) else { return false }
                isAsync = parts.isAsync
                isThrowing = parts.isThrowing
                thrownType = parts.thrownType
                switch accessor {
                case .getter:
                    kind = .subscriptGetter
                    formals = parts.formals
                    result = parts.result
                    resultIsFunctionType = parts.resultIsFunctionType
                case .setter:
                    kind = .subscriptSetter
                    formals = parts.formals.map { [parts.result] + $0 }
                    result = "()"
                case .modifyAccessor, .yieldingMutateAccessor:
                    kind = .subscriptModify
                    formals = parts.formals
                case .readAccessor, .yieldingBorrowAccessor:
                    kind = .subscriptRead
                    formals = parts.formals
                default:
                    kind = .otherAccessor
                }
            default:
                return false
            }
            return true
        }
    }

    /// A nominal type's path from its module, one component per level,
    /// or nil when it is declared inside a function or its name is not one
    /// this spells as the printed name does.
    private static func components(of nominal: Node) -> [String]? {
        switch nominal.kind {
        case .class, .structure, .enum, .protocol, .typeAlias, .otherNominalType:
            break
        default:
            return nil
        }
        guard nominal.children.count == 2 else { return nil }
        let parent = nominal.children[0], name = nominal.children[1]
        let component: String
        switch name.kind {
        case .identifier:
            guard let text = name.text, !text.isEmpty else { return nil }
            component = text
        case .privateDeclName:
            component = printed(name)
        default:
            return nil
        }
        switch parent.kind {
        case .module:
            guard let module = parent.text, !module.isEmpty else { return nil }
            return [module, component]
        case .extension:
            guard parent.children.count >= 2, let outer = components(of: parent.children[1]) else { return nil }
            return outer + [component]
        default:
            guard let outer = components(of: parent) else { return nil }
            return outer + [component]
        }
    }

    private struct FunctionParts {
        var formals: [String]?
        var result: String
        var resultIsFunctionType: Bool
        var isAsync = false
        var isThrowing = false
        var thrownType: String?
    }

    /// The parts of a `.functionType` node, read as the printer does
    /// (`printFunctionType`): optional attributes, then the effects, then
    /// the argument tuple and the return type as the last two children.
    private static func functionParts(_ type: Node) -> FunctionParts? {
        guard type.kind == .functionType || type.kind == .noEscapeFunctionType else { return nil }
        let children = Array(type.children)
        guard children.count >= 2 else { return nil }
        let arguments = children[children.count - 2], returnType = children[children.count - 1]
        guard arguments.kind == .argumentTuple, returnType.kind == .returnType,
              let resultType = returnType.children.first
        else { return nil }
        var parts = FunctionParts(
            formals: formals(of: arguments), result: printed(resultType),
            resultIsFunctionType: isFunctionType(resultType))
        for child in children.dropLast(2) {
            switch child.kind {
            case .asyncAnnotation:
                parts.isAsync = true
            case .throwsAnnotation:
                parts.isThrowing = true
            case .typedThrowsAnnotation:
                parts.isThrowing = true
                parts.thrownType = child.children.first.map(printed)
            default:
                break
            }
        }
        return parts
    }

    /// Each parameter of an argument tuple, printed without its label, as
    /// `printFunctionParameters` lists them: a tuple's elements, or the one
    /// type that is not a tuple.
    private static func formals(of arguments: Node) -> [String]? {
        guard let type = arguments.children.first, type.kind == .type, let parameters = type.children.first
        else { return nil }
        guard parameters.kind == .tuple else { return [printed(parameters)] }
        return parameters.children.map { element in
            guard element.kind == .tupleElement else { return printed(element) }
            // The element prints its own name (`label: `), which a function's
            // parameters carry in the label list instead.
            let unnamed = element.children.filter { $0.kind != .tupleElementName }
            if unnamed.count == element.children.count { return printed(element) }
            return printed(Node.create(kind: .tupleElement, children: unnamed))
        }
    }

    private static func isFunctionType(_ node: Node) -> Bool {
        var node = node
        while node.kind == .type, let inner = node.children.first { node = inner }
        switch node.kind {
        case .functionType, .noEscapeFunctionType, .autoClosureType, .escapingAutoClosureType, .thinFunctionType,
             .cFunctionPointer, .objCBlock, .escapingObjCBlock, .uncurriedFunctionType:
            return true
        default:
            return false
        }
    }

    /// A node printed as the analysis's names print it. A `sending` result
    /// marker is the result's ownership, not its type.
    static func printed(_ node: Node) -> String {
        let text = node.print(using: .default)
        return text.hasPrefix("sending ") ? String(text.dropFirst("sending ".count)) : text
    }
}

// MARK: - The text parse beside the tree

extension SwiftEntitySignature {
    /// Where the printed-name parse (`DisassembledFunction.splitSignature`)
    /// and this signature disagree, by class: the facts a caller would
    /// receive differently if it read the tree. Empty when they agree or
    /// when neither has a signature.
    func textDisagreements(printed name: String) -> [String] {
        let text = DisassembledFunction.textSignature(name)
        // The parse declines every storage accessor but a subscript getter's
        // and setter's, and the tree has no function type for these.
        let treeHasSignature: Bool
        switch kind {
        case .function, .allocator, .constructor, .subscriptGetter, .subscriptSetter:
            treeHasSignature = formals != nil
        case .explicitClosure, .implicitClosure:
            treeHasSignature = formals != nil
        default:
            treeHasSignature = false
        }
        guard let text else { return treeHasSignature ? ["text-nil:\(kind.rawValue)"] : [] }
        guard treeHasSignature else { return ["tree-nil:\(kind.rawValue)"] }
        var classes: [String] = []
        if let result, text.result != result { classes.append("result:\(kind.rawValue)") }
        if text.isAsync != isAsync { classes.append("async") }
        if text.isThrowing != isThrowing { classes.append("throws") }
        if text.thrownType != thrownType { classes.append("thrownType") }
        if let formals {
            let listed = DisassembledFunction.outermostArgumentListRange(of: text.head).map {
                DisassembledFunction.splitTopLevelArguments(text.head[$0]).map(Self.droppingLabel)
            }
            if listed != formals.map(Self.droppingLabel) { classes.append("formals:\(kind.rawValue)") }
        }
        return classes
    }

    /// `label: T` without its label; `T` as it is. A raw label is
    /// everything between its backticks, its spaces spelled U+00A0
    /// (`` `a\u{a0}b`: Swift.Int ``), which is no letter.
    static func droppingLabel(_ parameter: String) -> String {
        let trimmed = parameter.trimmingCharacters(in: .whitespaces)
        guard let colon = DisassembledFunction.topLevelRange(of: ": ", in: trimmed) else { return trimmed }
        let label = trimmed[..<colon.lowerBound]
        let isRaw = label.first == "`" && label.last == "`"
        guard !label.isEmpty, isRaw || label.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "`" })
        else { return trimmed }
        return String(trimmed[colon.upperBound...])
    }
}

// MARK: - Registry and bridge

/// Signatures by mangled name. The read is a pure function of the name, so
/// a cached answer is the answer in any order and on any thread; a shard
/// that grows past its bound is emptied, which costs a re-read only.
///
/// A signature is kept behind one reference: inline, its strings and arrays
/// made every dictionary slot about 170 bytes, read or not.
private final class EntitySignatureCache: @unchecked Sendable {
    static let shared = EntitySignatureCache()

    private final class Box {
        let value: SwiftEntitySignature
        init(_ value: SwiftEntitySignature) { self.value = value }
    }

    private final class Shard {
        let lock = NSLock()
        /// Nil for a name that states no signature.
        var entries: [String: Box?] = [:]
    }

    private static let shardCount = 64
    private static let shardBound = 8192
    private let shards = (0..<EntitySignatureCache.shardCount).map { _ in Shard() }

    func value(for mangled: String, read: (String) -> SwiftEntitySignature?) -> SwiftEntitySignature? {
        var hasher = Hasher()
        hasher.combine(mangled)
        let shard = shards[Int(UInt(bitPattern: hasher.finalize()) % UInt(Self.shardCount))]
        shard.lock.lock()
        if let entry = shard.entries[mangled] {
            shard.lock.unlock()
            return entry?.value
        }
        shard.lock.unlock()
        let value = read(mangled)
        shard.lock.lock()
        if shard.entries.count >= Self.shardBound { shard.entries.removeAll(keepingCapacity: true) }
        shard.entries.updateValue(value.map(Box.init), forKey: mangled)
        shard.lock.unlock()
        return value
    }
}

/// Which mangled names print as a given name, for the names the analysis
/// holds: it keeps printed names, and a printed name alone cannot be read
/// back into a tree. Filled by `Disassembler.demangle`, which names every
/// symbol, stub and bind before the analysis starts; only ever added to,
/// never emptied, so a name's answer can change only from absent to
/// present. Each printed name keeps every mangled name seen for it, and a
/// reader that finds two with different signatures declines both
/// (`SwiftEntitySignature.of(printed:)`).
///
/// It holds every name an image demangles, so a slot is kept to the two
/// strings: nearly every printed name has one mangled name, stored inline,
/// and the signature itself lives once, in `EntitySignatureCache`.
final class PrintedNameBridge: Sendable {
    static let shared = PrintedNameBridge()

    /// The mangled names of one printed name, sorted when there are several.
    private enum Entry {
        case one(String)
        case several([String])

        var names: [String] {
            switch self {
            case .one(let name): [name]
            case .several(let names): names
            }
        }
    }

    private final class Shard: Sendable {
        let entries = Mutex<[String: Entry]>([:])
    }

    private static let shardCount = 64
    private let shards = (0..<PrintedNameBridge.shardCount).map { _ in Shard() }

    private func shard(_ printed: String) -> Shard {
        var hasher = Hasher()
        hasher.combine(printed)
        return shards[Int(UInt(bitPattern: hasher.finalize()) % UInt(Self.shardCount))]
    }

    /// Records that `mangled` (normalized, `$s…`) prints as `printed` with
    /// the default options.
    func register(mangled: String, printed: String) {
        shard(printed).entries.withLock { entries in
            switch entries[printed] {
            case nil:
                entries[printed] = .one(mangled)
            case .one(let known)?:
                if known != mangled { entries[printed] = .several([known, mangled].sorted()) }
            case .several(let known)?:
                if !known.contains(mangled) { entries[printed] = .several((known + [mangled]).sorted()) }
            }
        }
    }

    /// The mangled names recorded for `printed`, sorted, or nil.
    func mangledNames(printing printed: String) -> [String]? {
        shard(printed).entries.withLock { $0[printed]?.names }
    }

    /// The signature every mangled name recorded for `printed` states: nil
    /// when none is recorded, when one names no entity, or when two
    /// disagree.
    func signature(printing printed: String) -> SwiftEntitySignature? {
        guard let entry = shard(printed).entries.withLock({ $0[printed] }) else { return nil }
        switch entry {
        case .one(let mangled):
            return SwiftEntitySignature.of(mangled: mangled)
        case .several(let names):
            var found: SwiftEntitySignature?
            for mangled in names {
                guard let signature = SwiftEntitySignature.of(mangled: mangled), found == nil || found == signature
                else { return nil }
                found = signature
            }
            return found
        }
    }
}
