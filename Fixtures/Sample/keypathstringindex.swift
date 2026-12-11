// A key path whose subscript index is a String. Its index equality
// operator (`$sSSTH`) compares the two strings' words and, when they
// differ, ends in a tail call whose Bool is the result:
//
//   cmp x0, x2; ccmp x1, x3, #0, eq; b.eq equal
//   mov w4, #0
//   b   _stringCompareWithSmolCheck      <- its result is the operator's
// equal:
//   mov w0, #1; ret
//
// True behaviour: returns true when the two indices are equal strings.
public struct StringIndexed {
    public subscript(key: String) -> Int {
        get { key.count }
        set { }
    }
}

public func stringIndexPath(_ key: String) -> WritableKeyPath<StringIndexed, Int> {
    \StringIndexed.[key]
}
