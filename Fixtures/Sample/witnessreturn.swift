// Value witnesses whose runtime signature returns a value
// (include/swift/ABI/ValueWitness.def): `getEnumTagSinglePayload` returns
// an unsigned tag, `initializeWithCopy` and friends the destination. The
// mangled name prints no signature, so a return in one read as void.
// True behaviour of `getEnumTagSinglePayload value witness for Tagged`
// at -O: `cbz w1` and an all-zero extra-inhabitant byte return 0
// (`mov w0, #0; ret`); otherwise `add w0, w8, #1; ret`, a tag.
public struct Tagged {
    public var n: Int
    public var name: String
    public var flag: Bool
    public init(n: Int, name: String, flag: Bool) { self.n = n; self.name = name; self.flag = flag }
}
@inline(never) public func wrap(_ t: Tagged) -> Tagged? { t.n > 0 ? t : nil }
