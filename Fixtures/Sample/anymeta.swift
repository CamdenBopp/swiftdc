// A cast from Any names its source type by address arithmetic: the full
// metadata symbol `$sypN` comes from the GOT and the cast is handed its
// address point, `ldr x8, [GOT]; add x2, x8, #8`. That operand is a value,
// `(type metadata for Any + 8)`, not an argument list.
//   asCol(Col(r: 1, g: 2)) == 2, asCol(7) == -3
//   asInt(5) == 5, asInt("x") == -1
// At -O the cast to a struct of this module stays a `swift_dynamicCast`
// call with five operands: destination, source, source type, target type,
// flags.

public struct Col { public var r = 1, g = 2; public init() {} }
@inline(never) public func asCol(_ a: Any) -> Int { (a as? Col)?.g ?? -3 }
@inline(never) public func asInt(_ a: Any) -> Int { (a as? Int) ?? -1 }
