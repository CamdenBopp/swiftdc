/// Whether a scan of rendered text is inside a string literal, so a scanner
/// for brackets or operators skips what a literal holds.
///
/// A literal's escaped quote (`\"`) does not end it. A scanner that toggled at
/// every `"` left `"a\""` open, so it read the rest of the text as literal:
/// `((arg0 == "a\"") || (arg1 < 1))` inverted to
/// `!(arg0 == "a\"") || (arg1 < 1)`, because the `||` after the literal was
/// hidden from it.
///
/// A raw identifier (SE-0451) is skipped the same way. A printed name keeps
/// its backticks, and between them it may hold any bracket, comma or quote
/// (swift/lib/Basic/Mangler.cpp, `appendRawIdentifierForRuntime`): the
/// label of ``init(`a, b`: Swift.Int, k: Swift.Int)`` split at its comma
/// into three parameters, and the call rendered `init(_:_:k:)(?, ?, ?)`.
/// A raw identifier cannot hold a backtick, so it ends at the next one.
struct LiteralScan {
    private(set) var inLiteral = false
    private var inRawIdentifier = false
    private var escaped = false

    /// Steps over one character, and says whether it belongs to a literal
    /// or a raw identifier, the quotes or backticks that open and close it
    /// included.
    mutating func step(_ character: Character) -> Bool {
        if escaped {
            escaped = false
            return true
        }
        if inRawIdentifier {
            if character == "`" { inRawIdentifier = false }
            return true
        }
        if character == "\"" {
            inLiteral.toggle()
            return true
        }
        if inLiteral {
            if character == "\\" { escaped = true }
            return true
        }
        if character == "`" {
            inRawIdentifier = true
            return true
        }
        return false
    }
}
