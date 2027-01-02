import Foundation

/// Post-pass peephole folders that turn recovered call sequences back into the
/// Swift idioms they were lowered from. Each fold is *faithful*: it only rewrites
/// a run of statements when the run unambiguously reconstructs to source, and
/// bails (leaving the raw statements) the moment a piece is missing. Nothing is
/// invented — a value we cannot name stays as the frame slot the tracer recovered.
extension DisassembledFunction {
    /// Run every idiom folder over a function's rendered statements, in order.
    static func foldSwiftIdioms(_ rawStatements: [String]) -> [String] {
        let statements = rawStatements.map { strippingNestedPlumbing($0) }
        var out: [String] = []
        var index = 0
        while index < statements.count {
            if let (literal, consumed) = matchStringInterpolation(statements, at: index) {
                // A copy of an operand made inside the run is still a
                // statement: it goes ahead of the string it fed.
                out.append(contentsOf: statements[index ..< index + consumed].filter {
                    isStoreHelper($0) || isFrameStoreStatement($0)
                })
                out.append(literal)
                index += consumed
                continue
            }
            if let literal = standaloneStringLiteral(statements[index]) {
                out.append(literal)
                index += 1
                continue
            }
            // A String returned straight from its literal initializer.
            if statements[index].hasPrefix("return "),
               let literal = standaloneStringLiteral(String(statements[index].dropFirst("return ".count))) {
                out.append("return \(literal)")
                index += 1
                continue
            }
            out.append(statements[index])
            index += 1
        }
        return out
    }

    // MARK: - String interpolation

    /// Match a run of `DefaultStringInterpolation.appendLiteral` /
    /// `appendInterpolation` statements (as the compiler lowers `"a\(x)b"`) and
    /// rebuild the interpolated literal. Returns the rebuilt literal and the
    /// number of statements consumed, or nil if `at` does not begin such a run or
    /// a literal segment can't be recovered.
    static func matchStringInterpolation(_ statements: [String], at start: Int) -> (String, Int)? {
        var components = ""
        var index = start
        var sawInterpolation = false
        // The builder's own `DefaultStringInterpolation.init(capacity, count)`.
        // The appends mutate it in place (`self` in x20 is its address), so the
        // tracer rightly does not carry the init's value to the final
        // `String(stringInterpolation:)`; seeing the init here is what ties the
        // closing `String.init(…)` to this run instead.
        var sawBuilderInit = false
        if isBuilderInit(statements[index]) {
            sawBuilderInit = true
            index += 1
        } else if let before = statements[..<start].last(where: { !(isStoreHelper($0) || isFrameStoreStatement($0)) }),
                  isInterpolationStep(before) {
            // (Looking back past a statement kept inside the run: a store
            // between the unparsed piece and the next append is no start.)
            // A run folds only from its start. Retried from a later append
            // after a piece that did not parse, the tail folded alone and took
            // the closing `String(stringInterpolation:)` with it: -Onone
            // `"\u{7}ring \(x) done"`, whose first piece is no printable C
            // string, rendered `"\(local_40) done"` as the whole string.
            return nil
        }
        while index < statements.count {
            let statement = statements[index]
            if statement.contains("DefaultStringInterpolation.appendLiteral") {
                guard let inner = firstFormalArgument(of: statement),
                      let literal = stringLiteralValue(ofInit: inner)
                else { return nil }
                components += literal
                index += 1
            } else if statement.contains("DefaultStringInterpolation.appendInterpolation") {
                let value = firstFormalArgument(of: statement) ?? "?"
                components += "\\(\(value))"
                sawInterpolation = true
                index += 1
            } else if let next = statements[index...].firstIndex(where: {
                !(isStoreHelper($0) || isFrameStoreStatement($0))
            }), next > index, isInterpolationStep(statements[next]) {
                // So does the store of an operand passed by address
                // (`mem64[local_40] = arg0` before
                // `appendInterpolation(local_40)`).
                // -Onone copies an interpolated operand to a temporary
                // between two appends (`outlined init with copy of
                // Swift.String`). It does not end the run: ended there, the
                // appends after it folded alone and the string lost its
                // head (`"Circle(\(a)) r=\(b)"` read `"\(a)) r=\(b)"`).
                // Several such statements may sit together.
                index = next
            } else {
                break
            }
        }
        // A String return of that closing `String(stringInterpolation:)` is
        // the interpolation returned: `return "q\(x)"`, not the literal and
        // then `return Swift.String.init(?)`.
        if sawInterpolation, sawBuilderInit, index < statements.count,
           ["return Swift.String.init(?)", "return Swift.String.init(stringInterpolation:)(?)"].contains(statements[index]) {
            return ("return \"\(components)\"", index + 1 - start)
        }
        // The `let s = "…"` that consumes the builder into a String — part of the
        // same lowering, so fold it away if it trails the run.
        if index < statements.count,
           statements[index].contains("String.init"),
           statements[index].contains("DefaultStringInterpolation.init")
            || (sawBuilderInit && ["Swift.String.init()", "Swift.String.init(?)",
                                   "Swift.String.init(stringInterpolation:)(?)"].contains(statements[index])) {
            index += 1
        }
        // A run with no interpolation is just a literal; leave that to the
        // standalone folder so this only claims genuine interpolations.
        guard sawInterpolation, index > start else { return nil }
        return ("\"\(components)\"", index - start)
    }

    /// A statement that is only stores to the function's own frame:
    /// `mem64[local_40] = arg0`, or several joined by `; `.
    static func isFrameStoreStatement(_ statement: String) -> Bool {
        statement.components(separatedBy: "; ").allSatisfy { part in
            guard part.hasPrefix("mem") else { return false }
            let width = part.dropFirst(3).prefix { $0.isNumber }
            return !width.isEmpty && part.dropFirst(3 + width.count).hasPrefix("[local_") && part.contains("] = ")
        }
    }

    /// The builder's own `DefaultStringInterpolation.init(capacity, count)`,
    /// which starts a run.
    private static func isBuilderInit(_ statement: String) -> Bool {
        statement.contains("DefaultStringInterpolation.init(") && !statement.contains("String.init(")
    }

    /// A statement of an interpolation run: its builder's init or an append.
    private static func isInterpolationStep(_ statement: String) -> Bool {
        isBuilderInit(statement)
            || statement.contains("DefaultStringInterpolation.appendLiteral")
            || statement.contains("DefaultStringInterpolation.appendInterpolation")
    }

    /// A bare Swift string-literal construction — `String.init("hi", 2, 1)`,
    /// the `(contents, utf8Count, isASCII)` literal initializer — rendered as the
    /// literal itself. Returns nil for any other `String.init`.
    static func standaloneStringLiteral(_ statement: String) -> String? {
        guard statement.hasPrefix("Swift.String.init(") || statement.hasPrefix("String.init("),
              let literal = stringLiteralValue(ofInit: statement)
        else { return nil }
        return "\"\(literal)\""
    }

    /// The literal text of a `String.init(contents, count, isASCII)` expression,
    /// escaped as the contents rendered it: the quoted contents when present, or `""` when the count operand is `0`
    /// (an empty segment, common as an interpolation's trailing piece). Nil when
    /// the contents are only a pointer we could not decode, so a fold that needs
    /// this can bail rather than print a wrong literal.
    static func stringLiteralValue(ofInit expression: String) -> String? {
        guard expression.contains("String.init"),
              let arguments = outermostArgumentList(of: expression)
        else { return nil }
        let parts = splitTopLevelArguments(arguments)
        guard parts.count == 3 else { return nil }
        if parts[0].hasPrefix("\""), parts[0].hasSuffix("\""), parts[0].count >= 2 {
            return String(parts[0].dropFirst().dropLast())
        }
        if parts[1] == "0" { return "" }
        return nil
    }

    // MARK: - Expression parsing

    /// The first top-level argument of a rendered call expression, or nil when it
    /// takes none. Handles a callee that itself contains parentheses (e.g.
    /// `(extension in Swift):…`) by taking the *last* top-level `(...)` group.
    /// The first argument after the receiver, when the call spells one
    /// (`appendLiteral(self: ?, "a")`): the builder is no piece of the string.
    static func firstFormalArgument(of expression: String) -> String? {
        guard let arguments = outermostArgumentList(of: expression) else { return nil }
        return splitTopLevelArguments(arguments).map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.hasPrefix("self: ") }
    }

    static func firstArgument(of expression: String) -> String? {
        guard let arguments = outermostArgumentList(of: expression) else { return nil }
        return splitTopLevelArguments(arguments).first
    }

    /// The contents of the call's argument list: the last parenthesized group at
    /// bracket depth zero, skipping any parentheses inside string literals.
    static func outermostArgumentList(of expression: String) -> Substring? {
        outermostArgumentListRange(of: expression).map { expression[$0] }
    }

    /// The index range of the argument list's *contents* (between, not including,
    /// the outermost `(` and `)`), so callers can rebuild `prefix(newArgs)suffix`.
    static func outermostArgumentListRange(of expression: String) -> Range<String.Index>? {
        var depth = 0
        var literal = LiteralScan()
        var groupStart: String.Index?
        var lastGroup: Range<String.Index>?
        var index = expression.startIndex
        while index < expression.endIndex {
            let character = expression[index]
            if !literal.step(character) {
                if character == "(" {
                    if depth == 0 { groupStart = expression.index(after: index) }
                    depth += 1
                } else if character == ")" {
                    depth -= 1
                    if depth == 0, let groupStart { lastGroup = groupStart..<index }
                }
            }
            index = expression.index(after: index)
        }
        return lastGroup
    }

    /// A logical tuple is not the whole value of one machine result register.
    /// Require an enclosing tuple, so a function returning a closure whose
    /// signature contains commas is not mistaken for a tuple return.
    static func hasTupleResult(_ callee: String) -> Bool {
        guard callee.contains(" -> (") || callee.contains(".getter : (") else { return false }
        var result: String
        if let getter = callee.range(of: ".getter : ") {
            result = String(callee[getter.upperBound...])
            if let context = topLevelRange(of: " in ", in: result) { result = String(result[..<context.lowerBound]) }
        } else if let signature = splitSignature(callee) {
            result = signature.result
        } else { return false }
        result = result.trimmingCharacters(in: .whitespaces)
        while result.first == "(", result.last == ")",
              let range = outermostArgumentListRange(of: result),
              range.lowerBound == result.index(after: result.startIndex),
              range.upperBound == result.index(before: result.endIndex) {
            if splitTopLevelArguments(result[range]).count > 1 { return true }
            result = String(result[range]).trimmingCharacters(in: .whitespaces)
        }
        return false
    }

    /// A demangled function name split into its declaration head and its result
    /// type, or nil when the name carries no ` -> ` signature.
    ///
    /// Two shapes used to fool the naive split (last ` -> `, then last `(...)`):
    ///
    /// - A **typed-throws clause** prints as a paren group after the parameter
    ///   list: `f(Swift.Double, Swift.Int) throws(M.E) -> Swift.Double`. The
    ///   last group is `(M.E)`, so the function read as taking one `M.E`, which
    ///   seeded `x0` as `arg0` (the real `x0` is the second parameter) and named
    ///   an integer literal as an `M.E` case. The `head` here has its trailing
    ///   effects (`async`, `throws`, `throws(E)`) removed, so its last group is
    ///   the parameter list.
    /// - A **function returning a closure** has two arrows:
    ///   `f(Swift.Int) -> (Swift.Double) -> Swift.Int`. The *first* depth-0
    ///   arrow ends the declaration. A closure's own name continues after its
    ///   result with ` in <context>`; that tail is not part of the result type.
    /// Whether a demangled name is a closure or a local function: `closure
    /// #1 (Swift.Int) -> Swift.Int in M.f()`, `implicit closure #2 @Sendable
    /// () -> …`, `mix #1 (Swift.Int) -> Swift.Int in M.f()`, `$defer #1 ()
    /// -> () in M.f()`, `helper #3 <A>(A) -> ()`. Each is declared inside
    /// another function and takes what it captures as arguments after its
    /// formals (swift/lib/SIL/IR/SILFunctionType.cpp,
    /// `lowerCaptureContextParameters`), so its printed parameter list is
    /// not its register list.
    ///
    /// The entity itself must lead the name. A thunk or a merged function
    /// that names one (`partial apply forwarder for closure #1 …`, `merged
    /// closure #3 …`) has a convention of its own and is not one.
    static func isLocalFunctionName(_ name: String) -> Bool {
        guard let open = name.firstIndex(where: { $0 == "(" || $0 == "<" }) else { return false }
        var words = name[..<open].split(separator: " ").map(String.init)
        // Attributes follow the discriminator: `closure #1 @Sendable (…)`.
        while let last = words.last, last.hasPrefix("@") { words.removeLast() }
        guard words.count >= 2, let number = words.last, number.count > 1, number.first == "#",
              number.dropFirst().allSatisfy(\.isNumber)
        else { return false }
        let label = words.dropLast()
        if Array(label) == ["implicit", "closure"] { return true }
        guard label.count == 1, let identifier = label.first, let first = identifier.first else { return false }
        return (first == "$" || first == "_" || first.isLetter)
            && identifier.allSatisfy { $0 == "$" || $0 == "_" || $0.isLetter || $0.isNumber }
    }

    /// Whether a demangled name is a storage entity (`name.accessor :
    /// Type`), not a function: a top-level ` : ` that no top-level ` -> `
    /// precedes. The demangler prints an accessor, a variable initializer
    /// and a property wrapper initializer this way, and an arrow after the
    /// colon is part of the storage's type. A closure inside an accessor
    /// (`closure #1 (Swift.Int) -> Swift.Int in M.C.h.getter : …`) has its
    /// own arrow first and is a function.
    static func isStorageEntityName(_ name: String) -> Bool {
        guard let colon = topLevelRange(of: " : ", in: name) else { return false }
        guard let arrow = topLevelRange(of: " -> ", in: name) else { return true }
        return colon.lowerBound < arrow.lowerBound
    }

    /// Whether a storage entity is a subscript's accessor: the declaration
    /// before its ` : ` ends in `.subscript.<accessor>`.
    static func isSubscriptAccessorName(_ name: String) -> Bool {
        guard let colon = topLevelRange(of: " : ", in: name) else { return false }
        let declaration = name[..<colon.lowerBound]
        guard let accessor = declaration.lastIndex(of: ".") else { return false }
        return declaration[..<accessor].hasSuffix(".subscript")
    }

    /// The accessor of a subscript accessor's name (`getter`, `setter`,
    /// `modify`, …), or nil for any other name.
    static func subscriptAccessorKind(_ name: String) -> String? {
        guard isSubscriptAccessorName(name), let colon = topLevelRange(of: " : ", in: name),
              let dot = name[..<colon.lowerBound].lastIndex(of: ".")
        else { return nil }
        return String(name[name.index(after: dot)..<colon.lowerBound])
    }

    /// The signature of a subscript accessor other than its getter. Its
    /// printed type is the subscript's, indices to element, and is not the
    /// accessor's convention. A setter is `(newValue, indices…) -> ()`, self
    /// in x20 (swift/lib/SIL/IR/SILFunctionType.cpp, the setter's lowered
    /// type puts the value first): read as `(indices) -> Element`, `Grid.
    /// subscript.setter` named its new value as the index and returned it,
    /// `self.x = arg0; return self.x` after `str x0, [x20, #8]; ret`. A
    /// modify or read coroutine takes its frame buffer in x0 before the
    /// indices and returns a continuation; it has no signature here, as a
    /// property's coroutine has none.
    private static func subscriptSetterSignature(
        _ name: String, arrow: Range<String.Index>, accessor: String
    ) -> SplitSignature? {
        guard accessor == "setter" else { return nil }
        let head = String(name[..<arrow.lowerBound]).trimmingCharacters(in: .whitespaces)
        let element = String(name[arrow.upperBound...]).trimmingCharacters(in: .whitespaces)
        guard !element.isEmpty, strippingEffects(head) == head,
              let indices = outermostArgumentListRange(of: head)
        else { return nil }
        let rest = head[indices].trimmingCharacters(in: .whitespaces)
        let parameters = rest.isEmpty ? element : element + ", " + rest
        return (head[..<indices.lowerBound] + parameters + head[indices.upperBound...], "()", false, false, nil)
    }

    /// A printed signature's parts. Parsed once for each distinct name: a
    /// callee's name is asked for its parts at every call to it and by a
    /// dozen passes, and the scan for its top-level arrow was 11% of a
    /// whole-image render (libSwiftSyntax, 2026-11-27).
    typealias SplitSignature = (head: String, result: String, isAsync: Bool, isThrowing: Bool, thrownType: String?)

    ///
    /// The head is the printed text's. The result and the effects are the
    /// mangled name's when the name came from `Disassembler.demangle`
    /// (`SwiftEntitySignature.of(printed:)`), and the text's otherwise.
    static func splitSignature(_ name: String) -> SplitSignature? {
        guard let text = textSignature(name) else { return nil }
        // A suffixed piece (`.cold.1`), an async function pointer and an
        // attribute the tree does not read are not the entity's own code.
        guard let tree = SwiftEntitySignature.of(printed: name),
              tree.wrappers.isDisjoint(with: [.suffix, .asyncFunctionPointer, .otherAttribute])
        else { return text }
        // An entity with no function type of its own has no signature,
        // whatever arrow its name prints: a local class's deallocator,
        // `__deallocating_deinit in Local #1 in M.f() -> Swift.AnyObject`,
        // read its enclosing function's result as its own.
        guard tree.declaresCallSignature, let result = tree.result else { return nil }
        return (text.head, result, tree.isAsync, tree.isThrowing, tree.thrownType)
    }

    /// The printed name's parts as the text alone gives them.
    static func textSignature(_ name: String) -> SplitSignature? {
        SplitSignatureCache.shared.value(for: name) { parseSignature(name) }
    }

    private static func parseSignature(
        _ name: String
    ) -> (head: String, result: String, isAsync: Bool, isThrowing: Bool, thrownType: String?)? {
        // A storage entity's arrow belongs to the storage's type. Read as
        // a signature, `M.Box.transform.getter : (Int, Int) -> Int` was a
        // function of two Ints returning an Int: the getter, which takes
        // nothing, printed an `arg0`, and the setter named the two words of
        // its new closure value `arg0` and `arg1`.
        // A subscript's accessor is the exception: its printed type is its
        // signature, indices to element (`Grid.subscript.getter : (Swift.Int)
        // -> Swift.Int`).
        guard let arrow = topLevelRange(of: " -> ", in: name) else {
            // The demangler prints a closure-propagated specialization with
            // an unclosed `[` (`<Arg[0] = [Closure Propagated : …, Argument
            // Types : [Swift.Int]> of M.apply(…) -> Swift.Int`), which hides
            // every arrow after it. The clause comes first and ends at `> of
            // `; the signature is the function's after it.
            let core = Disassembler.withoutSpecializationClauses(name)
            guard core.count < name.count, let inner = splitSignature(core) else { return nil }
            return (String(name.dropLast(core.count)) + inner.head, inner.result, inner.isAsync,
                    inner.isThrowing, inner.thrownType)
        }
        // Storage has a top-level ` : ` before its first arrow. Nearly no
        // function name has those three bytes before the arrow at all, so
        // look for them before paying for the nesting-aware search: this
        // runs for every name, at every call site.
        let colon: [UInt8] = [0x20, 0x3a, 0x20]
        if name[..<arrow.lowerBound].utf8.indices.contains(where: { name.utf8[$0...].starts(with: colon) }),
           isStorageEntityName(name) {
            guard isSubscriptAccessorName(name) else { return nil }
            if let accessor = subscriptAccessorKind(name), accessor != "getter" {
                return subscriptSetterSignature(name, arrow: arrow, accessor: accessor)
            }
        }
        var result = String(name[arrow.upperBound...])
        if let context = topLevelRange(of: " in ", in: result) {
            result = String(result[..<context.lowerBound])
        }
        let declared = String(name[..<arrow.lowerBound]).trimmingCharacters(in: .whitespaces)
        let head = strippingEffects(declared)
        let effects = String(declared.dropFirst(head.count))
        var thrownType: String?
        if let open = effects.range(of: "throws("), effects.hasSuffix(")") {
            thrownType = String(effects[open.upperBound..<effects.index(before: effects.endIndex)])
        }
        return (head, result.trimmingCharacters(in: .whitespaces),
                effects.contains("async"), effects.contains("throws"), thrownType)
    }

    /// A signature head without its trailing effects specifiers. The demangler
    /// prints `async`, `throws`, and a concrete typed error as `throws(E)`
    /// (`rethrows` and `throws(any Error)` both print as plain `throws`).
    static func strippingEffects(_ head: String) -> String {
        var head = head.trimmingCharacters(in: .whitespaces)
        while true {
            if head.hasSuffix(" async") {
                head.removeLast(" async".count)
            } else if head.hasSuffix(" throws") {
                head.removeLast(" throws".count)
            } else if head.hasSuffix(")"), let group = outermostArgumentListRange(of: head),
                      head[..<head.index(before: group.lowerBound)].hasSuffix(" throws") {
                head = String(head[..<head.index(before: group.lowerBound)].dropLast(" throws".count))
            } else {
                return head
            }
        }
    }

    /// The first occurrence of `needle` outside any `()`/`[]`/`<>` nesting. The
    /// `>` of an arrow is not a closing angle (see `splitTopLevelArguments`),
    /// and neither is an angle in an operator's name: the demangler prints
    /// one straight after its qualifier's dot, up to the space before its
    /// fixity (`Swift.Comparable.< infix(A, A) -> Swift.Bool`), where the
    /// `<` opened a nesting that never closed and hid the arrow.
    /// The name starts at any operator character, not only at an angle:
    /// the `>` of `M.V.|> infix(M.V, M.V) -> Swift.Bool` closed a nesting
    /// that never opened, the function had no signature, and its body read
    /// `return (arg0 < arg3)`, a fourth parameter of two. In `M.=>
    /// infix(Swift.Int, (Swift.Int) -> Swift.Int) -> (Swift.Int, Swift.Int)`
    /// the parameter's own arrow was then the first at depth zero.
    /// A raw identifier is one name, whatever is between its backticks:
    /// the `(` of ``init(`a(b`: Swift.Int) -> M.R`` opened a nesting that
    /// never closed, and the name had no arrow.
    static func topLevelRange(of needle: String, in text: String) -> Range<String.Index>? {
        var depth = 0
        var previous: Character = " "
        var inOperatorName = false
        var inRawIdentifier = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "`" || inRawIdentifier {
                if character == "`" { inRawIdentifier.toggle() }
                previous = "`"
                index = text.index(after: index)
                continue
            }
            if depth == 0, text[index...].hasPrefix(needle) {
                return index..<text.index(index, offsetBy: needle.count)
            }
            if character == " " {
                inOperatorName = false
            } else if previous == ".", startsOperatorName(character) {
                inOperatorName = true
            }
            if inOperatorName {
                // no nesting inside an operator's name
            } else if character == "(" || character == "[" || character == "<" {
                depth += 1
            } else if character == ">" && previous == "-" {
                // an arrow inside a nested function type
            } else if character == ")" || character == "]" || character == ">" {
                depth -= 1
            }
            previous = character
            index = text.index(after: index)
        }
        return nil
    }

    /// Whether `character`, straight after a qualifier's dot, starts an
    /// operator's name: one of the ASCII operator characters
    /// (swift/include/swift/AST/Identifier.h, `isOperatorStartCodePoint`)
    /// other than the dot itself, which also ends a variadic parameter
    /// (`Swift.Int...`). An operator that starts with a character outside
    /// ASCII is not recognised: an angle after one still nests.
    static func startsOperatorName(_ character: Character) -> Bool {
        "/=-+!*%<>&|^~?".contains(character)
    }

    /// Recursively drop trailing generic-plumbing arguments from every call group
    /// in a rendered expression, not just the outermost one — so nested builders
    /// like `Point.init(_allocateUninitializedArray(2, <mangled-name>))` lose the
    /// implicit metadata argument too. Message sends, arithmetic, and literals
    /// pass through unchanged (they have no call-argument group to prune).
    static func strippingNestedPlumbing(_ expression: String) -> String {
        guard let range = outermostArgumentListRange(of: expression) else { return expression }
        let prefix = expression[expression.startIndex..<range.lowerBound]
        let suffix = expression[range.upperBound...]
        let arguments = splitTopLevelArguments(expression[range])
            .map { strippingNestedPlumbing($0) }
        // Only a call has arguments to drop. A group nothing calls is an
        // expression or a tuple, and what it holds is a value: the source
        // metadata of a cast, `(type metadata for Any + 8)`, rendered `()`
        // in `swift_dynamicCast(local_40, local_30, (), 0x4068, 6)`.
        // A metadata accessor's arguments are its type's key arguments, not
        // plumbing after formals: stripped, `Holder<T>`'s accessor read
        // `type metadata accessor for GenExLib.Holder(0)`, the call a
        // non-generic type's makes.
        // Asked only when the strip would drop something: a substring search
        // on every call group cost 0.4% of a whole-image `--structured`.
        guard isCallGroup(after: prefix) else { return prefix + arguments.joined(separator: ", ") + suffix }
        // The callee is the name that ends just before the group, with
        // its qualification: `M.swift_like(…)` is a Swift function.
        let name = prefix.dropLast()
        let callee = name[(name.lastIndex { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.map(name.index(after:)) ?? name.startIndex)...]
        let stripped = strippingGenericPlumbing(arguments, callee: String(callee), calleeText: String(name))
        let kept = stripped.count < arguments.count && prefix.contains("type metadata accessor for ")
            ? arguments : stripped
        return prefix + kept.joined(separator: ", ") + suffix
    }

    /// Whether the `(` that ends `prefix` opens a call's arguments: it
    /// comes straight after a callee's last character (a name, or the `)`,
    /// `]` or `>` that ends one, as in `init(_:)(…)` and `f<A>(…)`). After
    /// nothing, a space or an operator it opens a parenthesised expression.
    static func isCallGroup(after prefix: Substring) -> Bool {
        // `prefix` ends with the group's own `(`.
        guard let last = prefix.dropLast().last else { return false }
        return last.isLetter || last.isNumber || "_)]>$`\"?!".contains(last)
    }

    /// Split an argument list on commas that sit at bracket/paren/angle depth zero
    /// and outside string literals, so nested calls and generic clauses stay whole.
    ///
    /// The `>` of a function-type arrow (`(String) -> Bool`) is NOT a closing
    /// angle bracket; counting it as one desynchronises the depth and merges the
    /// arguments that follow — which used to hide the trailing plumbing after a
    /// closure argument. It is recognised by its preceding `-` and skipped.
    static func splitTopLevelArguments(_ arguments: Substring) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        var literal = LiteralScan()
        var previous: Character = " "
        for character in arguments {
            if literal.step(character) {
                current.append(character)
            } else if character == "(" || character == "[" || character == "<" {
                depth += 1
                current.append(character)
            } else if character == ">" && previous == "-" {
                current.append(character) // the arrow `->`, not a closing angle
            } else if character == ")" || character == "]" || character == ">" {
                depth -= 1
                current.append(character)
            } else if character == "," && depth == 0 {
                parts.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
            previous = character
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { parts.append(tail) }
        return parts
    }

}

/// `splitSignature`'s results by name. The parse is a pure function of the
/// name, so a cached answer is the answer, in any order and from any thread:
/// functions are analysed across the cores, and each shard has its own lock.
/// A shard that grows past its bound is emptied, which costs a reparse and
/// changes nothing else.
///
/// A name that does not parse is cached as well: most names asked about
/// are not Swift signatures, and each was parsed again on every lookup
/// while the failure case was spelled `.none`, which an optional
/// dictionary slot reads as "remove the key".
final class SplitSignatureCache: @unchecked Sendable {
    static let shared = SplitSignatureCache()

    private enum Entry {
        case unparsed
        case parsed(DisassembledFunction.SplitSignature)
    }

    private final class Shard {
        let lock = NSLock()
        var entries: [String: Entry] = [:]
    }

    private static let shardCount = 64
    private static let shardBound = 8192
    private let shards = (0..<SplitSignatureCache.shardCount).map { _ in Shard() }

    func value(
        for name: String, parse: () -> DisassembledFunction.SplitSignature?
    ) -> DisassembledFunction.SplitSignature? {
        var hasher = Hasher()
        hasher.combine(name)
        let shard = shards[Int(UInt(bitPattern: hasher.finalize()) % UInt(Self.shardCount))]
        shard.lock.lock()
        if let entry = shard.entries[name] {
            shard.lock.unlock()
            if case .parsed(let value) = entry { return value }
            return nil
        }
        shard.lock.unlock()
        let value = parse()
        shard.lock.lock()
        if shard.entries.count >= Self.shardBound { shard.entries.removeAll(keepingCapacity: true) }
        let entry: Entry = value.map(Entry.parsed) ?? .unparsed
        shard.entries[name] = entry
        shard.lock.unlock()
        return value
    }
}
