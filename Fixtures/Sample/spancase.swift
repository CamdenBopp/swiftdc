// Adjacent one-byte enum fields set in one method. At -O and -Osize LLVM
// merges the two byte stores into one 16-bit store of both tags:
// `mov w8, #1; strh w8, [x20]` writes a = 1 (.e) in byte 0 and b = 0 (.n) in
// byte 1. The stored constant 1 is the value of the two bytes together; it is
// a case tag of neither field's enum as a whole, so the store must keep its
// number (`self.{a, b} = 1`) and name no case. At -Onone each field has its
// own `strb` and is named: `self.a = SpanCase.Dir.e`, `self.b = SpanCase.Dir.n`.
//
// True behaviour:
//   Two.setBoth()  a = .e (tag 1), b = .n (tag 0)
//   Two.setOne()   a = .e alone: one `strb`, named at every level
//   Two.setPair()  a = .s (tag 2), b = .e (tag 1): the merged constant is
//                  0x0102 = 258, past the last tag, and was always a number
public enum Dir { case n, e, s, w }
public struct Two {
    public var a: Dir
    public var b: Dir
    public var k: Int
    @inline(never) public mutating func setBoth() { a = .e; b = .n }
    @inline(never) public mutating func setOne() { a = .e }
    @inline(never) public mutating func setPair() { a = .s; b = .e }
}
