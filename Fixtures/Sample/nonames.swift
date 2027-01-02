// Reflection names off (-Xfrontend -disable-reflection-names, Xcode's
// Reflection Metadata Level "Without Names"): every field record keeps its
// type and loses its name. GenReflection.cpp addField writes a zero where the
// relative address of the name goes, and a reader gets the empty string.
// Nothing in this image says what a field or a case is called, so no render
// may print `self.` or `NoNames.Color.` with nothing after the dot.
//
// True behaviour:
//   pick(k)      returns tag 2 (blue) when k > 3, else tag 1 (green):
//                `cmp x0, #3; mov w8, #1; cinc w0, w8, gt`.
//   isBlue(c)    true iff c's tag is 2.
//   shapeOther() the second empty case of a payload enum.
//   P.sum()      Double(a) + b + Double(c): three different fields, a at +0,
//                b at +8, c at +16.
//   Pair.total() x + y, two different fields.
//   last(p)      p.c, the Int32 at +16 of the argument, in w1.
//   Box.first()  the Int8 at +0x10. Its record's type is Int8, not the
//                `Color` of the last record, which is what a table of types
//                keyed by the (empty) name holds for every field.
//   Box.paint()  stores tag 2 (blue) to the one-byte field at +0x20.
public enum Color { case red, green, blue }
public enum Shape { case none; case some(Int); case other }
public struct P { public var a: Int32; public var b: Double; public var c: Int32 }
public struct Pair { public var x: Double; public var y: Double }
public final class Box {
    public var a: Int8 = 1
    public var p: Int = 2
    public var tint: Color = .red
    public init() {}
}
@inline(never) public func pick(_ k: Int) -> Color { k > 3 ? .blue : .green }
@inline(never) public func isBlue(_ c: Color) -> Bool { c == .blue }
@inline(never) public func shapeOther() -> Shape { .other }
@inline(never) public func last(_ p: P) -> Int32 { p.c }
extension P { @inline(never) public func sum() -> Double { Double(a) + b + Double(c) } }
extension Pair { @inline(never) public func total() -> Double { x + y } }
extension Box {
    @inline(never) public func first() -> Int8 { a }
    @inline(never) public func paint() { tint = .blue }
}
