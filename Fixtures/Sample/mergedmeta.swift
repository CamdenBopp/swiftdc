// Two functions LLVM merges into one body that takes the constant they
// differ in as an extra argument, and that constant is type metadata.
//
// sink(String) and sinkC(Character) each box their two-word argument as
// `Any` and print it. The only difference is the metadata stored in the
// box, so -O keeps one body (`…sinkyySSFTm`) and each original becomes
// `adrp x2; ldr x2, [x2, …]; b merged`: x0 and x1 are the argument, x2
// is `type metadata for Swift.String` or `for Swift.Character`. The call
// has three arguments.
@inline(never)
public func sink(_ s: String) { print(s) }

@inline(never)
public func sinkC(_ c: Character) { print(c) }
