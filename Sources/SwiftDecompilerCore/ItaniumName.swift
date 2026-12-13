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
