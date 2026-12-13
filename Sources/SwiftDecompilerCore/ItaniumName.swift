import Foundation

/// A C++ symbol's declaration, by the C++ runtime's own demangler
/// (`__cxa_demangle` in libc++abi, which every Swift process has loaded).
/// Presentation only: the analysis keeps the symbol, and reads a callee's
/// arity from it (`isItaniumFreeFunctionTakingNothing`).
enum ItaniumName {
    private typealias Demangle = @convention(c) (
        UnsafePointer<CChar>?, UnsafeMutablePointer<CChar>?, UnsafeMutablePointer<Int>?, UnsafeMutablePointer<Int32>?
    ) -> UnsafeMutablePointer<CChar>?

    private static let demangle: Demangle? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "__cxa_demangle") else { return nil }
        return unsafeBitCast(symbol, to: Demangle.self)
    }()

    /// `Counter::plus(long) const` for `_ZNK7Counter4plusEl`. Nil for a
    /// name that is not Itanium-mangled or that the demangler rejects.
    static func declaration(of symbol: String) -> String? {
        guard symbol.hasPrefix("_Z"), let demangle else { return nil }
        // Null for a name it rejects.
        guard let text = demangle(symbol, nil, nil, nil) else { return nil }
        defer { free(text) }
        return String(cString: text)
    }

    /// What a call of the symbol is called: its qualified name without the
    /// parameter list, `Counter::plus`. The mangling does not say whether
    /// a nested name is a static member, so no receiver is implied: the
    /// arguments stay positional, `this` first where there is one.
    ///
    /// Nil, leaving the symbol, where the declaration is not a plain
    /// function name followed by its parameters: a special name (`vtable
    /// for X`, `non-virtual thunk to X::f()`), a variable, and a template
    /// function, whose demangling leads with its return type.
    static func callName(of symbol: String) -> String? {
        guard let declaration = declaration(of: symbol) else { return nil }
        return callName(ofDeclaration: declaration)
    }

    static func callName(ofDeclaration declaration: String) -> String? {
        var text = Substring(declaration)
        // A member function's qualifiers follow its parameters.
        var stripped = true
        while stripped {
            stripped = false
            for qualifier in [" const", " volatile", " &&", " &"] where text.hasSuffix(qualifier) {
                text = text.dropLast(qualifier.count)
                stripped = true
            }
        }
        guard text.last == ")" else { return nil }
        // The parameter list is the last parenthesised group.
        var depth = 0
        var open: Substring.Index?
        var index = text.endIndex
        while index > text.startIndex {
            index = text.index(before: index)
            if text[index] == ")" { depth += 1 }
            else if text[index] == "(" {
                depth -= 1
                if depth == 0 { open = index; break }
            }
        }
        guard let open else { return nil }
        let name = text[..<open]
        guard !name.isEmpty, isPlainName(name) else { return nil }
        return String(name)
    }

    /// How many integer registers a call of the symbol passes, x0 up,
    /// where its declaration proves every one: each parameter is an
    /// integer, a pointer or a reference by its spelling, and whether
    /// there is a `this` ahead of them is known. Nil for anything else.
    ///
    /// `this` is known for a free function (none), for a member the
    /// declaration qualifies (`const`, `&`: one), and for a complete
    /// constructor or destructor (`C1`, `D1`, `D0`: one). A base-object
    /// one (`C2`, `D2`) can take a hidden VTT pointer, and an unqualified
    /// nested name is a static member, a namespace's function or an
    /// instance method, which the mangling does not tell apart.
    static func integerArity(of symbol: String) -> Int? {
        guard let declaration = declaration(of: symbol) else { return nil }
        return integerArity(ofDeclaration: declaration, symbol: symbol)
    }

    static func integerArity(ofDeclaration declaration: String, symbol: String) -> Int? {
        guard let name = callName(ofDeclaration: declaration) else { return nil }
        // The qualifiers a member function carries after its parameters.
        var text = Substring(declaration)
        var qualified = false
        var stripped = true
        while stripped {
            stripped = false
            for qualifier in [" const", " volatile", " &&", " &"] where text.hasSuffix(qualifier) {
                text = text.dropLast(qualifier.count)
                qualified = true
                stripped = true
            }
        }
        // The parameter list is the last parenthesised group, and the
        // name is all that stands before it: a template function's
        // declaration leads with its result type, which is not handled.
        let list = text.dropFirst(name.count)
        let parameters = topLevelParts(list.dropFirst().dropLast())
        guard parameters.allSatisfy(isOneIntegerRegister) else { return nil }
        let components = topLevelComponents(name)
        let receiver: Int
        if components.count == 1 {
            guard !qualified else { return nil }
            receiver = 0
        } else if qualified {
            receiver = 1
        } else if isConstructorOrDestructor(components) {
            let complete = ["C1E", "D1E", "D0E"].contains { symbol.contains($0) }
            let baseObject = ["C2E", "D2E"].contains { symbol.contains($0) }
            guard complete, !baseObject else { return nil }
            receiver = 1
        } else {
            return nil
        }
        let arity = receiver + parameters.count
        return arity <= 8 ? arity : nil
    }

    private static let integerTypes: Set<String> = [
        "bool", "char", "signed char", "unsigned char", "short", "unsigned short", "int", "unsigned int",
        "long", "unsigned long", "long long", "unsigned long long", "wchar_t", "char16_t", "char32_t", "char8_t",
    ]

    /// The class a free function's first parameter points at
    /// (`callSecond(BaseB const*)`: `BaseB`), when that class has a plain
    /// name. Nil for a member function, whose first register is `this`
    /// only when it is not static, which the name does not say; for a
    /// reference, a pointer to a pointer, and a nested or template class.
    static func firstParameterClass(ofFreeFunction symbol: String) -> String? {
        guard let declaration = declaration(of: symbol), declaration.hasSuffix(")"),
              let name = callName(ofDeclaration: declaration), topLevelComponents(name).count == 1,
              let first = topLevelParts(Substring(declaration).dropFirst(name.count).dropFirst().dropLast()).first,
              first.hasSuffix("*")
        else { return nil }
        var pointee = first.dropLast()
        if pointee.hasSuffix(" const") { pointee = pointee.dropLast(6) }
        guard let head = pointee.first, head.isLetter || head == "_",
              pointee.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
              !integerTypes.contains(String(pointee)), !["void", "float", "double"].contains(pointee)
        else { return nil }
        return String(pointee)
    }

    /// Whether `symbol` is a complete-object constructor (`C1`): the one
    /// a caller constructing a whole object calls, with the object's
    /// address first.
    static func isCompleteConstructor(_ symbol: String) -> Bool {
        guard symbol.contains("C1E"), let declaration = declaration(of: symbol),
              let open = declaration.firstIndex(of: "(") else { return false }
        let components = topLevelComponents(String(declaration[..<open]))
        return isConstructorOrDestructor(components) && components.last?.hasPrefix("~") == false
    }

    private static func isOneIntegerRegister(_ type: Substring) -> Bool {
        integerTypes.contains(String(type)) || type.hasSuffix("*") || type.hasSuffix("&")
    }

    /// `Owned::Owned`, `Owned::~Owned`, `Box<int>::Box`.
    private static func isConstructorOrDestructor(_ components: [Substring]) -> Bool {
        guard let last = components.last, components.count >= 2 else { return false }
        let owner = components[components.count - 2]
        let plainOwner = owner.firstIndex(of: "<").map { owner[..<$0] } ?? owner
        return last == plainOwner || last == "~" + plainOwner
    }

    /// The parameters of a list, split at the commas outside brackets.
    private static func topLevelParts(_ list: Substring) -> [Substring] {
        guard !list.isEmpty else { return [] }
        var parts: [Substring] = []
        var depth = 0
        var start = list.startIndex
        for index in list.indices {
            let character = list[index]
            if "<([".contains(character) { depth += 1 }
            else if ">)]".contains(character) { depth -= 1 }
            else if character == ",", depth == 0 {
                parts.append(list[start..<index])
                start = list.index(after: index)
            }
        }
        parts.append(list[start...])
        return parts.map { $0.drop { $0 == " " } }
    }

    /// A qualified name's components, split at the `::` outside brackets.
    private static func topLevelComponents(_ name: String) -> [Substring] {
        var parts: [Substring] = []
        var depth = 0
        var start = name.startIndex
        var index = name.startIndex
        while index < name.endIndex {
            let character = name[index]
            if "<([".contains(character) { depth += 1 }
            else if ">)]".contains(character) { depth -= 1 }
            else if character == ":", depth == 0, name[index...].hasPrefix("::") {
                parts.append(name[start..<index])
                index = name.index(index, offsetBy: 2)
                start = index
                continue
            }
            index = name.index(after: index)
        }
        parts.append(name[start...])
        return parts
    }

    /// No space outside brackets, except the one an operator's name has
    /// (`operator new`, `Foo::operator bool`): a leading return type and a
    /// special name's words are both set off by one.
    /// Brackets must balance, so `operator<` and `operator->` keep their
    /// symbols: a bracket that is an operator is not told from one that
    /// opens template arguments.
    private static func isPlainName(_ name: Substring) -> Bool {
        var depth = 0
        var afterOperator = false
        var index = name.startIndex
        while index < name.endIndex {
            let character = name[index]
            if "<([".contains(character) { depth += 1 }
            else if ">)]".contains(character) { depth -= 1 }
            else if character == " ", depth == 0 {
                guard afterOperator || name[..<index].hasSuffix("operator") else { return false }
                afterOperator = true
            }
            index = name.index(after: index)
        }
        return depth == 0
    }
}
